using System.Diagnostics;
using Avalonia;
using Avalonia.Controls;
using Avalonia.Controls.ApplicationLifetimes;
using Avalonia.Platform;
using Avalonia.Styling;
using Avalonia.Themes.Fluent;
using Avalonia.Threading;
using Sight.Core;

namespace Sight;

static class Program
{
    static FileStream? _lock;

    [STAThread]
    static int Main(string[] args)
    {
        // One Sight at a time. Starting it again (or `sight --settings`) opens Settings;
        // the running Sight picks up the saved file.
        var settingsOnly = args.Contains("--settings") || !TakeLock();
        App.SettingsOnly = settingsOnly;
        return AppBuilder.Configure<App>()
            .UsePlatformDetect()
            .LogToTrace()
            .StartWithClassicDesktopLifetime(args, settingsOnly ? ShutdownMode.OnLastWindowClose : ShutdownMode.OnExplicitShutdown);
    }

    static bool TakeLock()
    {
        var dir = Environment.GetEnvironmentVariable("XDG_RUNTIME_DIR") is { Length: > 0 } d ? d : Path.GetTempPath();
        try
        {
            _lock = new FileStream(Path.Combine(dir, "sight.lock"), FileMode.OpenOrCreate, FileAccess.ReadWrite, FileShare.None);
            return true;
        }
        catch (IOException) { return false; }
    }
}

sealed class App : Application
{
    public static bool SettingsOnly;
    Controller? _controller;

    public override void Initialize()
    {
        Styles.Add(new FluentTheme());
        RequestedThemeVariant = ThemeVariant.Default;
    }

    public override void OnFrameworkInitializationCompleted()
    {
        if (ApplicationLifetime is IClassicDesktopStyleApplicationLifetime desktop)
        {
            if (Environment.GetEnvironmentVariable("SIGHT_RENDER") is { Length: > 0 } dir)
            {
                // Debug: draw the break screen and Settings to PNGs, then quit.
                var settings = new SettingsWindow(Store.Load(), true, (_, _) => { });
                var breakWindow = new Window { Width = 1280, Height = 720, Content = new Overlay().PreviewContent(14, 20) };
                settings.Show();
                breakWindow.Show();
                DispatcherTimer.RunOnce(() =>
                {
                    Render((Control)breakWindow.Content!, 1280, 720, Path.Combine(dir, "overlay.png"));
                    Render((Control)settings.Content!, (int)settings.Bounds.Width, (int)settings.Bounds.Height, Path.Combine(dir, "settings.png"));
                    desktop.Shutdown();
                }, TimeSpan.FromSeconds(2));
            }
            else if (SettingsOnly)
            {
                var w = new SettingsWindow(Store.Load(), Store.StartsAtLogin, (s, atLogin) => { Store.Save(s); Store.StartsAtLogin = atLogin; });
                desktop.MainWindow = w;
                w.Show();
            }
            else
            {
                _controller = new Controller(this, desktop);
            }
        }
        base.OnFrameworkInitializationCompleted();
    }

    static void Render(Control c, int width, int height, string path)
    {
        using var bmp = new Avalonia.Media.Imaging.RenderTargetBitmap(new PixelSize(width, height));
        bmp.Render(c);
#pragma warning disable CS0618   // debug only; PNG with default options
        bmp.Save(path);
#pragma warning restore CS0618
    }
}

/// <summary>The tray icon and its menu; feeds the break clock every few seconds.</summary>
sealed class Controller
{
    readonly IClassicDesktopStyleApplicationLifetime _desktop;
    readonly TrayIcon _tray;
    readonly NativeMenuItem _status = new() { IsEnabled = false };
    readonly NativeMenuItem _restart = new("Restart timer");
    readonly NativeMenuItem _pauseHour = new("Pause for 1 hour");
    readonly NativeMenuItem _pauseTomorrow = new("Pause until tomorrow");
    readonly NativeMenuItem _resume = new("Resume");
    readonly NativeMenuItem _skipNext = new("Skip next break") { ToggleType = MenuItemToggleType.CheckBox };
    readonly Overlay _overlay = new();
    readonly DispatcherTimer _timer;
    readonly FileSystemWatcher? _watcher;
    readonly bool _debug = Environment.GetEnvironmentVariable("SIGHT_DEBUG") == "1";
    BreakClock _clock;
    DateTime _lastTick = DateTime.Now;
    DateTime? _awaySince;
    string? _pauseReason;
    bool _inCall;
    SettingsWindow? _settingsWindow;

    public Controller(Application app, IClassicDesktopStyleApplicationLifetime desktop)
    {
        _desktop = desktop;
        var firstRun = Store.IsFirstRun;
        var settings = Store.Load();
        if (firstRun) { Store.Save(settings); Store.StartsAtLogin = true; }
        _clock = new BreakClock(settings);

        var breakNow = new NativeMenuItem("Take a break now");
        breakNow.Click += (_, _) => BreakNow();
        _restart.Click += (_, _) => RestartTimer();
        _pauseHour.Click += (_, _) => { _clock.Pause(DateTime.Now.AddHours(1)); Refresh(); };
        _pauseTomorrow.Click += (_, _) => { _clock.Pause(DateTime.Today.AddDays(1)); Refresh(); };
        _resume.Click += (_, _) => { _clock.Resume(DateTime.Now); Refresh(); };
        _skipNext.Click += (_, _) => { _clock.SkipNext = !_clock.SkipNext; Refresh(); };
        var settingsItem = new NativeMenuItem("Settings…");
        settingsItem.Click += (_, _) => OpenSettings();
        var quit = new NativeMenuItem("Quit Sight");
        quit.Click += (_, _) => Quit();

        var menu = new NativeMenu();
        foreach (var item in new NativeMenuItemBase[]
                 {
                     _status, new NativeMenuItemSeparator(), breakNow, _restart, _pauseHour, _pauseTomorrow, _resume, _skipNext,
                     new NativeMenuItemSeparator(), settingsItem, quit,
                 })
            menu.Items.Add(item);

        using var icon = AssetLoader.Open(new Uri("avares://sight/Assets/tray.png"));
        _tray = new TrayIcon { Icon = new WindowIcon(icon), ToolTipText = "Sight", Menu = menu, IsVisible = true };
        _tray.Clicked += (_, _) => OpenSettings();
        TrayIcon.SetIcons(app, new TrayIcons { _tray });

        // `sight --settings` (or a second launch) saves the file; pick it up.
        try
        {
            _watcher = new FileSystemWatcher(Path.GetDirectoryName(SettingsPath())!, "settings.json")
            {
                NotifyFilter = NotifyFilters.LastWrite | NotifyFilters.FileName, EnableRaisingEvents = true,
            };
            _watcher.Changed += (_, _) => Dispatcher.UIThread.Post(ReloadSettings);
            _watcher.Created += (_, _) => Dispatcher.UIThread.Post(ReloadSettings);
        }
        catch { }

        _timer = new DispatcherTimer(TimeSpan.FromSeconds(5), DispatcherPriority.Normal, (_, _) => Tick());
        _timer.Start();

        // Debug: SIGHT_BREAK_AFTER=n shows a break n seconds after starting.
        if (int.TryParse(Environment.GetEnvironmentVariable("SIGHT_BREAK_AFTER"), out var after))
            DispatcherTimer.RunOnce(BreakNow, TimeSpan.FromSeconds(after));

        Refresh();
        if (firstRun)
            Signals.Run("notify-send", "-a", "Sight", "-i", "sight", "Sight is on",
                "Every 20 minutes of screen time, Sight reminds you to look away. Its menu is in the system tray.");
    }

    static string SettingsPath()
    {
        var config = Environment.GetEnvironmentVariable("XDG_CONFIG_HOME") is { Length: > 0 } x
            ? x : Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.UserProfile), ".config");
        return Path.Combine(config, "sight", "settings.json");
    }

    void ReloadSettings()
    {
        var s = Store.Load();
        if (s == _clock.Settings) return;
        _clock.Update(s);
        Refresh();
    }

    // MARK: Tick

    void Tick()
    {
        var now = DateTime.Now;
        var elapsed = (now - _lastTick).TotalSeconds;
        _lastTick = now;

        // A long gap between ticks means the computer was asleep.
        if (elapsed > 60) { _clock.NoteAway(elapsed, now); elapsed = 0; }

        if (Signals.ScreenLocked()) _awaySince ??= now;
        else if (_awaySince != null) CameBack(now);

        var rest = Signals.SecondsSinceLastInput();
        if (_awaySince is { } since) rest = Math.Max(rest, (now - since).TotalSeconds);

        var keptAwake = Signals.DisplayKeptAwake();
        var cameraUsers = Signals.CameraUsers();
        var micUsers = Signals.MicrophoneUsers();
        var cameraOn = cameraUsers.Count > 0;
        var micOn = Signals.MicrophoneInUse(micUsers);
        _inCall = cameraOn || micOn;
        var fullscreenVideo = keptAwake && Signals.ActiveWindowFullscreen();

        var s = _clock.Settings;
        var running = Signals.RunningPrograms();
        string? reason = null;
        if (Signals.OpenPauseApp(s, running) is { } app) reason = $"{app} is open";
        else if (s.PauseForCalls && LiveCall(cameraUsers, micUsers, running) is { } service) reason = $"you're in a {service} call";
        else if (s.PauseForYouTube && keptAwake && !_inCall && Signals.ActiveWindowTitle() is { } title && VideoCalls.IsYouTubeTitle(title))
            reason = "YouTube is playing";
        _pauseReason = reason;

        var events = _clock.Tick(now, elapsed, new ActivitySample(
            RestSeconds: rest,
            MustWait: _inCall || fullscreenVideo,
            WithinWorkHours: s.WorkHours.Contains(now),
            Suppressed: reason != null,
            IsAway: _awaySince != null,
            DisplayKeptAwake: keptAwake && _awaySince == null));
        if (_debug)
            Console.Error.WriteLine($"Sight tick away={_awaySince != null} rest={rest:0} keptAwake={keptAwake} camera={cameraOn} mic={micOn} "
                                    + $"fsVideo={fullscreenVideo} paused={reason ?? "-"} active={_clock.ActiveSeconds:0}/{_clock.TargetSeconds:0} "
                                    + $"phase={_clock.Phase} events={string.Join(",", events)} "
                                    + $"front=\"{Signals.ActiveWindowTitle()}\" meeting={Signals.WindowTitles().Select(VideoCalls.MeetingName).FirstOrDefault(m => m != null) ?? "-"} "
                                    + $"youtubeFront={(Signals.ActiveWindowTitle() is { } t && VideoCalls.IsYouTubeTitle(t))}");
        // Also retry a due break that isn't on screen yet.
        if (events.Contains(ClockEvent.BreakDue) || (_clock.Phase == Phase.Due && !_overlay.IsShowing)) ShowBreak();
        Refresh();
    }

    /// <summary>The call service while the camera or microphone is on in a call app or meeting window.</summary>
    static string? LiveCall(List<int> cameraUsers, List<LinuxParse.Recorder>? micUsers, HashSet<string> running)
    {
        if (cameraUsers.Count == 0 && (micUsers == null ? !Signals.MicrophoneInUse(null) : micUsers.Count == 0)) return null;

        var users = cameraUsers.Select(Signals.ProgramName).OfType<string>().ToList();
        if (micUsers != null)
            users.AddRange(micUsers.Select(r => r.Pid is { } p ? Signals.ProgramName(p) ?? r.Program : r.Program));
        else
            users.AddRange(running);   // can't tell who's recording: any open call app counts

        foreach (var u in users)
            if (VideoCalls.AppName(u) is { } name) return name;

        var browser = users.Any(VideoCalls.IsBrowser);
        if (browser || micUsers == null)
        {
            foreach (var title in Signals.WindowTitles())
                if (VideoCalls.MeetingName(title) is { } meeting) return meeting;
            // On Wayland there are no window titles to read: a browser using the camera is taken for a call.
            if (cameraUsers.Select(Signals.ProgramName).OfType<string>().Any(VideoCalls.IsBrowser)
                && Signals.WindowTitles().Count == 0) return "browser";
        }
        return null;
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
            onSkip: () => { _clock.SkipBreak(); Refresh(); });
        Refresh();
    }

    static void PlayEndSound()
    {
        const string sound = "/usr/share/sounds/freedesktop/stereo/complete.oga";
        foreach (var (file, args) in new[] { ("paplay", new[] { sound }), ("pw-play", new[] { sound }), ("canberra-gtk-play", new[] { "-i", "complete" }) })
        {
            try
            {
                var psi = new ProcessStartInfo(file) { UseShellExecute = false, RedirectStandardError = true, RedirectStandardOutput = true };
                foreach (var a in args) psi.ArgumentList.Add(a);
                if (Process.Start(psi) != null) return;
            }
            catch { }
        }
    }

    void CameBack(DateTime now)
    {
        if (_awaySince is not { } since) return;
        _awaySince = null;
        _clock.NoteAway((now - since).TotalSeconds, now);
        _lastTick = now;   // don't count the time away
    }

    // MARK: Menu

    string StatusText() => _clock.Phase switch
    {
        Phase.Paused => $"Paused until {_clock.PausedUntil:t}",
        Phase.OffHours => "Outside work hours",
        Phase.Suppressed => $"No breaks while {_pauseReason ?? "an editor is open"}",
        Phase.Waiting => _inCall ? "Break waiting for your call to end" : "Break waiting for the video to end",
        Phase.Due or Phase.OnBreak => "Break time",
        _ => $"Next break after {Math.Ceiling(_clock.RemainingSeconds / 60)} min of screen time",
    };

    void Refresh()
    {
        var text = StatusText();
        _status.Header = text;
        _tray.ToolTipText = $"Sight – {text}";
        _restart.IsVisible = _pauseHour.IsVisible = _pauseTomorrow.IsVisible = !_clock.IsPaused;
        _resume.IsVisible = _clock.IsPaused;
        _skipNext.IsChecked = _clock.SkipNext;
    }

    void OpenSettings()
    {
        if (_settingsWindow != null) { _settingsWindow.Activate(); return; }
        _settingsWindow = new SettingsWindow(_clock.Settings, Store.StartsAtLogin, (s, atLogin) =>
        {
            Store.Save(s);
            Store.StartsAtLogin = atLogin;
            _clock.Update(s);
            Refresh();
        });
        _settingsWindow.Closed += (_, _) => _settingsWindow = null;
        _settingsWindow.Show();
    }

    void Quit()
    {
        _timer.Stop();
        _tray.IsVisible = false;
        _desktop.Shutdown();
    }
}
