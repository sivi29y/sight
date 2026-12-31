using System.Media;
using System.Text.Json;
using Microsoft.Win32;
using Sight.Core;

namespace Sight;

static class Program
{
    [STAThread]
    static void Main()
    {
        using var single = new Mutex(true, "sivi29y.Sight", out var first);
        if (!first) return;   // already running
        ApplicationConfiguration.Initialize();
        Application.Run(new TrayApp());
    }
}

/// <summary>Settings saved in %APPDATA%\Sight\settings.json, and the start-at-login switch.</summary>
static class Store
{
    static readonly string Dir = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData), "Sight");
    static readonly string FilePath = Path.Combine(Dir, "settings.json");
    const string RunKey = @"Software\Microsoft\Windows\CurrentVersion\Run";

    public static SightSettings Load()
    {
        try { return (JsonSerializer.Deserialize<SightSettings>(File.ReadAllText(FilePath)) ?? new()).Sanitized(); }
        catch { return new SightSettings(); }
    }

    public static void Save(SightSettings s)
    {
        Directory.CreateDirectory(Dir);
        File.WriteAllText(FilePath, JsonSerializer.Serialize(s, new JsonSerializerOptions { WriteIndented = true }));
    }

    public static bool IsFirstRun => !File.Exists(FilePath);

    public static bool StartsAtLogin
    {
        get { using var k = Registry.CurrentUser.OpenSubKey(RunKey); return k?.GetValue("Sight") != null; }
        set
        {
            using var k = Registry.CurrentUser.CreateSubKey(RunKey);
            if (value) k.SetValue("Sight", $"\"{Environment.ProcessPath}\"");
            else k.DeleteValue("Sight", false);
        }
    }

    public static Icon AppIcon()
    {
        using var stream = typeof(Store).Assembly.GetManifestResourceStream("Sight.app.ico");
        return stream != null ? new Icon(stream) : SystemIcons.Application;
    }
}

/// <summary>The tray icon and its menu; feeds the break clock every few seconds.</summary>
sealed class TrayApp : ApplicationContext
{
    readonly NotifyIcon _tray;
    readonly ContextMenuStrip _menu = new();
    readonly ToolStripMenuItem _status = new() { Enabled = false };
    readonly ToolStripMenuItem _restart = new("Restart timer");
    readonly ToolStripMenuItem _pauseHour = new("Pause for 1 hour");
    readonly ToolStripMenuItem _pauseTomorrow = new("Pause until tomorrow");
    readonly ToolStripMenuItem _resume = new("Resume");
    readonly ToolStripMenuItem _skipNext = new("Skip next break") { CheckOnClick = true };
    readonly System.Windows.Forms.Timer _timer = new() { Interval = 5000 };
    readonly Overlay _overlay = new();
    BreakClock _clock;
    DateTime _lastTick = DateTime.Now;
    DateTime? _awaySince;
    string? _pauseReason;
    bool _inCall;
    SettingsForm? _settingsForm;

    public TrayApp()
    {
        var firstRun = Store.IsFirstRun;
        var settings = Store.Load();
        if (firstRun) { Store.Save(settings); Store.StartsAtLogin = true; }
        _clock = new BreakClock(settings);

        _menu.Items.Add(_status);
        _menu.Items.Add(new ToolStripSeparator());
        _menu.Items.Add("Take a break now", null, (_, _) => BreakNow());
        _restart.Click += (_, _) => RestartTimer();
        _pauseHour.Click += (_, _) => { _clock.Pause(DateTime.Now.AddHours(1)); Refresh(); };
        _pauseTomorrow.Click += (_, _) => { _clock.Pause(DateTime.Today.AddDays(1)); Refresh(); };
        _resume.Click += (_, _) => { _clock.Resume(DateTime.Now); Refresh(); };
        _skipNext.CheckedChanged += (_, _) => _clock.SkipNext = _skipNext.Checked;
        _menu.Items.AddRange(new ToolStripItem[] { _restart, _pauseHour, _pauseTomorrow, _resume, _skipNext, new ToolStripSeparator() });
        _menu.Items.Add("Settings…", null, (_, _) => OpenSettings());
        _menu.Items.Add("Quit Sight", null, (_, _) => Quit());
        _menu.Opening += (_, _) => Refresh();

        _tray = new NotifyIcon { Icon = Store.AppIcon(), ContextMenuStrip = _menu, Visible = true, Text = "Sight" };
        _tray.MouseClick += (_, e) => { if (e.Button == MouseButtons.Left) OpenSettings(); };

        // Locking the screen and sleeping count as looking away.
        SystemEvents.SessionSwitch += OnSessionSwitch;
        SystemEvents.PowerModeChanged += OnPowerModeChanged;

        _timer.Tick += (_, _) => Tick();
        _timer.Start();
        Refresh();
        if (firstRun)
            _tray.ShowBalloonTip(5000, "Sight is on",
                "Every 20 minutes of screen time, Sight reminds you to look away. It's in the tray; right-click for options.",
                ToolTipIcon.Info);
    }

    // MARK: Tick

    void Tick()
    {
        var now = DateTime.Now;
        var elapsed = (now - _lastTick).TotalSeconds;
        _lastTick = now;

        var rest = Signals.SecondsSinceLastInput();
        if (_awaySince is { } since) rest = Math.Max(rest, (now - since).TotalSeconds);

        _inCall = Signals.CameraOrMicrophoneInUse();
        _pauseReason = Signals.OpenPauseApp(_clock.Settings) is { } app ? $"{app} is open"
            : _clock.Settings.PauseForYouTube && Signals.YouTubeShowing() ? "YouTube is open" : null;

        var events = _clock.Tick(now, elapsed, new ActivitySample(
            RestSeconds: rest,
            MustWait: _inCall,
            WithinWorkHours: _clock.Settings.WorkHours.Contains(now),
            Suppressed: _pauseReason != null,
            IsAway: _awaySince != null));
        if (events.Contains(ClockEvent.BreakDue)) ShowBreak();
        if (events.Contains(ClockEvent.SkippedByRequest)) _skipNext.Checked = false;
        Refresh();
    }

    // MARK: Break

    void BreakNow()
    {
        if (_clock.IsOnBreak) return;
        if (_clock.IsPaused) _clock.Resume(DateTime.Now);
        ShowBreak();
    }

    /// <summary>"I already looked away": start the count again from the full interval.</summary>
    void RestartTimer()
    {
        var now = DateTime.Now;
        _clock.Restart(now);
        _lastTick = now;   // don't count the seconds before the click
        Refresh();
    }

    void ShowBreak()
    {
        if (_overlay.IsShowing || _awaySince != null) return;
        _clock.StartBreak(DateTime.Now);
        _overlay.Show(_clock.Settings.BreakSeconds,
            onFinish: () =>
            {
                _clock.FinishBreak(DateTime.Now);
                if (_clock.Settings.SoundEnabled) PlayEndSound();
                Refresh();
            },
            onSkip: () => { _clock.SkipBreak(); Refresh(); },
            onRestart: () =>
            {
                _clock.SkipBreak();   // ends the break, so the restart applies
                RestartTimer();
            });
        Refresh();
    }

    static void PlayEndSound()
    {
        var wav = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.Windows), "Media", "Windows Notify System Generic.wav");
        try
        {
            if (File.Exists(wav)) new SoundPlayer(wav).Play();
            else SystemSounds.Asterisk.Play();
        }
        catch { }
    }

    // MARK: Away

    void OnSessionSwitch(object? sender, SessionSwitchEventArgs e)
    {
        if (e.Reason is SessionSwitchReason.SessionLock or SessionSwitchReason.ConsoleDisconnect or SessionSwitchReason.RemoteDisconnect)
            _awaySince ??= DateTime.Now;
        else if (e.Reason is SessionSwitchReason.SessionUnlock or SessionSwitchReason.ConsoleConnect or SessionSwitchReason.RemoteConnect)
            CameBack();
    }

    void OnPowerModeChanged(object? sender, PowerModeChangedEventArgs e)
    {
        if (e.Mode == PowerModes.Suspend) _awaySince ??= DateTime.Now;
        else if (e.Mode == PowerModes.Resume) CameBack();
    }

    void CameBack()
    {
        if (_awaySince is not { } since) return;
        _awaySince = null;
        _clock.NoteAway((DateTime.Now - since).TotalSeconds, DateTime.Now);
        _lastTick = DateTime.Now;   // don't count the time away
        Refresh();
    }

    // MARK: Menu

    string StatusText() => _clock.Phase switch
    {
        Phase.Paused => $"Paused until {_clock.PausedUntil:t}",
        Phase.OffHours => "Outside work hours",
        Phase.Suppressed => $"No breaks while {_pauseReason ?? "an editor is open"}",
        Phase.Waiting => "Break waiting for your call to end",
        Phase.Due or Phase.OnBreak => "Break time",
        _ => $"Next break after {Math.Ceiling(_clock.RemainingSeconds / 60)} min of screen time",
    };

    void Refresh()
    {
        var text = StatusText();
        _status.Text = text;
        var tip = $"Sight – {text}";
        _tray.Text = tip.Length > 63 ? tip[..63] : tip;   // Windows limits tray tooltips to 63 characters
        _restart.Visible = _pauseHour.Visible = _pauseTomorrow.Visible = !_clock.IsPaused;
        _resume.Visible = _clock.IsPaused;
    }

    void OpenSettings()
    {
        if (_settingsForm is { IsDisposed: false }) { _settingsForm.Activate(); return; }
        _settingsForm = new SettingsForm(_clock.Settings, Store.StartsAtLogin, (s, atLogin) =>
        {
            Store.Save(s);
            Store.StartsAtLogin = atLogin;
            _clock.Update(s);
            Refresh();
        });
        _settingsForm.Show();
    }

    void Quit()
    {
        SystemEvents.SessionSwitch -= OnSessionSwitch;
        SystemEvents.PowerModeChanged -= OnPowerModeChanged;
        _tray.Visible = false;
        ExitThread();
    }
}
