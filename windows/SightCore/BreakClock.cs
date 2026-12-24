namespace Sight.Core;

/// <summary>Settings shared by every Sight app.</summary>
public sealed record SightSettings
{
    public int IntervalSeconds { get; init; } = 20 * 60;
    public int BreakSeconds { get; init; } = 20;
    public int SnoozeSeconds { get; init; } = 2 * 60;
    public bool SoundEnabled { get; init; } = true;
    public WorkHours WorkHours { get; init; } = new();
    /// <summary>While any of these apps is open, no breaks. Matched against the start of the app's name.</summary>
    public List<string> PauseApps { get; init; } = DefaultPauseApps.ToList();
    /// <summary>No breaks while a browser shows YouTube.</summary>
    public bool PauseForYouTube { get; init; } = true;
    /// <summary>No breaks while a video call is live (the camera or microphone is on in a call app or meeting).</summary>
    public bool PauseForCalls { get; init; } = true;

    /// <summary>Audio and video editors on Windows.</summary>
    public static readonly string[] DefaultPauseApps =
    {
        "Ableton Live", "FL Studio", "FL64", "REAPER", "Cubase", "Nuendo", "Studio One",
        "Pro Tools", "ProTools", "Bitwig Studio", "Reason", "Adobe Premiere Pro", "DaVinci Resolve", "Resolve",
    };

    public bool IsPauseApp(string name) => PauseApps.Any(entry =>
    {
        var e = entry.Trim();
        return e.Length > 0 && name.StartsWith(e, StringComparison.OrdinalIgnoreCase);
    });

    public SightSettings Sanitized()
    {
        var interval = Math.Clamp(IntervalSeconds, 60, 4 * 60 * 60);
        return this with
        {
            IntervalSeconds = interval,
            BreakSeconds = Math.Clamp(BreakSeconds, 5, 5 * 60),
            SnoozeSeconds = Math.Clamp(SnoozeSeconds, 30, interval),
        };
    }
}

/// <summary>Off by default: Sight is on whenever the computer is. Days: 0 = Sunday … 6 = Saturday.</summary>
public sealed record WorkHours
{
    public bool Enabled { get; init; }
    public HashSet<DayOfWeek> Days { get; init; } = new() { DayOfWeek.Sunday, DayOfWeek.Monday, DayOfWeek.Tuesday, DayOfWeek.Wednesday, DayOfWeek.Thursday };
    public int StartMinute { get; init; } = 9 * 60;
    public int EndMinute { get; init; } = 18 * 60;

    public bool Contains(DateTime local)
    {
        if (!Enabled) return true;
        var now = local.Hour * 60 + local.Minute;
        var day = local.DayOfWeek;
        if (StartMinute == EndMinute) return Days.Contains(day);
        if (StartMinute < EndMinute) return Days.Contains(day) && now >= StartMinute && now < EndMinute;
        if (now >= StartMinute) return Days.Contains(day);
        if (now < EndMinute) return Days.Contains((DayOfWeek)(((int)day + 6) % 7));
        return false;
    }
}

public readonly record struct ActivitySample(
    double RestSeconds,
    bool MustWait = false,
    bool WithinWorkHours = true,
    bool Suppressed = false,
    bool IsAway = false,
    // Something (a video player) keeps the screen awake: no input doesn't mean you looked away.
    bool DisplayKeptAwake = false);

public enum Phase { Counting, Waiting, Due, OnBreak, Paused, OffHours, Suppressed }

public enum ClockEvent { BreakDue, RestedNaturally, SkippedByRequest, Resumed }

/// <summary>Counts active screen time and decides when a break is due.</summary>
public sealed class BreakClock
{
    public SightSettings Settings { get; private set; }
    public double ActiveSeconds { get; private set; }
    public double TargetSeconds { get; private set; }
    public DateTime? LastBreak { get; private set; }
    public Phase Phase { get; private set; } = Phase.Counting;
    public DateTime PausedUntil { get; private set; }
    public DateTime BreakEndsAt { get; private set; }
    public bool SkipNext { get; set; }
    public double MaxTickGap { get; set; } = 15;
    /// <summary>With the screen on and no input you're probably reading, not looking away:
    /// only this long counts as a break. Locked or asleep counts after the break length.</summary>
    public double IdleRestSeconds { get; set; } = 5 * 60;

    bool _restCredited;

    public BreakClock(SightSettings? settings = null)
    {
        Settings = (settings ?? new SightSettings()).Sanitized();
        TargetSeconds = Settings.IntervalSeconds;
    }

    public double RemainingSeconds => Math.Max(0, TargetSeconds - ActiveSeconds);
    public bool IsOnBreak => Phase == Phase.OnBreak;
    public bool IsPaused => Phase == Phase.Paused;

    public List<ClockEvent> Tick(DateTime now, double elapsed, ActivitySample s)
    {
        var events = new List<ClockEvent>();
        if (Phase == Phase.Paused)
        {
            if (now < PausedUntil) return events;
            Phase = Phase.Counting;
            Reset(now);
            events.Add(ClockEvent.Resumed);
        }
        if (Phase == Phase.OnBreak) return events;

        if (s.Suppressed)
        {
            Phase = Phase.Suppressed;
            return events;
        }
        if (Phase == Phase.Suppressed)
        {
            Reset(null);   // a long editing session shouldn't end in an instant break
            Phase = Phase.Counting;
        }

        if (s.IsAway ? s.RestSeconds >= Settings.BreakSeconds
                     : s.RestSeconds >= Math.Max(IdleRestSeconds, Settings.BreakSeconds) && !s.DisplayKeptAwake)
        {
            if (!_restCredited)
            {
                _restCredited = true;
                Reset(now);
                events.Add(ClockEvent.RestedNaturally);
            }
            Phase = s.WithinWorkHours ? Phase.Counting : Phase.OffHours;
            return events;
        }
        _restCredited = false;
        if (s.IsAway) return events;

        if (!s.WithinWorkHours)
        {
            Phase = Phase.OffHours;
            return events;
        }
        if (Phase == Phase.OffHours) Phase = Phase.Counting;
        if (Phase == Phase.Due) return events;

        ActiveSeconds += Math.Clamp(elapsed, 0, MaxTickGap);
        if (ActiveSeconds >= TargetSeconds)
        {
            if (s.MustWait) Phase = Phase.Waiting;
            else if (SkipNext)
            {
                SkipNext = false;
                Reset(null);
                Phase = Phase.Counting;
                events.Add(ClockEvent.SkippedByRequest);
            }
            else
            {
                Phase = Phase.Due;
                events.Add(ClockEvent.BreakDue);
            }
        }
        return events;
    }

    /// <summary>Away (locked, asleep) for <paramref name="seconds"/> with no ticks.</summary>
    public List<ClockEvent> NoteAway(double seconds, DateTime now)
    {
        if (seconds < Settings.BreakSeconds || IsOnBreak || IsPaused) return new();
        Reset(now);
        _restCredited = false;
        if (Phase != Phase.OffHours) Phase = Phase.Counting;
        return new() { ClockEvent.RestedNaturally };
    }

    public void StartBreak(DateTime now)
    {
        Phase = Phase.OnBreak;
        BreakEndsAt = now.AddSeconds(Settings.BreakSeconds);
    }

    public void FinishBreak(DateTime now)
    {
        Reset(now);
        _restCredited = true;
        Phase = Phase.Counting;
    }

    public void SkipBreak()
    {
        TargetSeconds = ActiveSeconds + Settings.SnoozeSeconds;
        Phase = Phase.Counting;
    }

    public void Pause(DateTime until)
    {
        if (IsOnBreak) return;
        Phase = Phase.Paused;
        PausedUntil = until;
    }

    public void Resume(DateTime now)
    {
        if (!IsPaused) return;
        Phase = Phase.Counting;
        Reset(now);
    }

    /// <summary>You already looked away on your own: count the full interval again from now.
    /// Does nothing while paused (Resume starts fresh anyway) or during a break.</summary>
    public void Restart(DateTime now)
    {
        if (IsPaused || IsOnBreak) return;
        Reset(now);
        if (Phase is Phase.Due or Phase.Waiting) Phase = Phase.Counting;
    }

    public void Update(SightSettings settings)
    {
        double oldInterval = Settings.IntervalSeconds;
        Settings = settings.Sanitized();
        if (TargetSeconds == oldInterval) TargetSeconds = Settings.IntervalSeconds;
    }

    void Reset(DateTime? now)
    {
        ActiveSeconds = 0;
        TargetSeconds = Settings.IntervalSeconds;
        if (now is { } t) LastBreak = t;
    }
}
