using Sight.Core;
using Xunit;

public class BreakClockTests
{
    static readonly DateTime T0 = new(2026, 12, 20, 10, 0, 0);
    static readonly ActivitySample Active = new(1);

    static List<ClockEvent> Run(BreakClock c, DateTime from, int seconds, ActivitySample s)
    {
        var events = new List<ClockEvent>();
        var t = from;
        for (var i = 0; i < seconds / 5; i++) { t = t.AddSeconds(5); events.AddRange(c.Tick(t, 5, s)); }
        return events;
    }

    [Fact] public void BreakDueAfterTwentyActiveMinutes()
    {
        var c = new BreakClock();
        Assert.Empty(Run(c, T0, 1195, Active));
        Assert.Equal(new[] { ClockEvent.BreakDue }, c.Tick(T0.AddSeconds(1200), 5, Active));
    }

    [Fact] public void LookingAwayResetsOnce()
    {
        var c = new BreakClock();
        Run(c, T0, 600, Active);
        Assert.Equal(new[] { ClockEvent.RestedNaturally }, Run(c, T0.AddSeconds(600), 60, new ActivitySample(300)));
        Assert.Equal(0, c.ActiveSeconds);
    }

    [Fact] public void VideoKeepsCountingWithoutInput()
    {
        var c = new BreakClock();
        Assert.Empty(Run(c, T0, 600, new ActivitySample(400, DisplayKeptAwake: true)));
        Assert.Equal(600, c.ActiveSeconds);
    }

    [Fact] public void ReadingWithoutInputStillCounts()
    {
        var c = new BreakClock();
        Assert.Empty(Run(c, T0, 240, new ActivitySample(200)));
        Assert.Equal(240, c.ActiveSeconds);
    }

    [Fact] public void ALockOfTheBreakLengthCounts()
    {
        var c = new BreakClock();
        Run(c, T0, 600, Active);
        Assert.Equal(new[] { ClockEvent.RestedNaturally }, Run(c, T0.AddSeconds(600), 30, new ActivitySample(25, IsAway: true)));
    }

    [Fact] public void NothingCountsWhileLocked()
    {
        var c = new BreakClock();
        Run(c, T0, 600, Active);
        Run(c, T0.AddSeconds(600), 15, new ActivitySample(5, IsAway: true));
        Assert.Equal(600, c.ActiveSeconds);
    }

    [Fact] public void WaitsDuringACall()
    {
        var c = new BreakClock();
        Run(c, T0, 1195, Active);
        Assert.Empty(Run(c, T0.AddSeconds(1195), 300, new ActivitySample(1, MustWait: true)));
        Assert.Equal(Phase.Waiting, c.Phase);
        Assert.Equal(new[] { ClockEvent.BreakDue }, c.Tick(T0.AddSeconds(1500), 5, Active));
    }

    [Fact] public void SuppressedStopsCountingAndStartsFresh()
    {
        var c = new BreakClock();
        Run(c, T0, 1000, Active);
        Assert.Empty(Run(c, T0.AddSeconds(1000), 3600, new ActivitySample(1, Suppressed: true)));
        c.Tick(T0.AddSeconds(4605), 5, Active);
        Assert.Equal(5, c.ActiveSeconds);
    }

    [Fact] public void SkipComesBackAfterTwoMinutes()
    {
        var c = new BreakClock();
        Run(c, T0, 1200, Active);
        c.StartBreak(T0);
        c.SkipBreak();
        Assert.Equal(new[] { ClockEvent.BreakDue }, Run(c, T0.AddSeconds(1200), 120, Active));
    }

    [Fact] public void RestartCountsTheFullIntervalAgain()
    {
        var c = new BreakClock();
        Run(c, T0, 600, Active);
        var now = T0.AddSeconds(600);
        c.Restart(now);
        Assert.Equal(1200, c.RemainingSeconds);
        Assert.Equal(now, c.LastBreak);
        Assert.Empty(Run(c, now, 1195, Active));
        Assert.Equal(new[] { ClockEvent.BreakDue }, c.Tick(now.AddSeconds(1200), 5, Active));
    }

    [Fact] public void RestartClearsASnoozeAndAWaitingBreak()
    {
        var c = new BreakClock();
        Run(c, T0, 1200, Active);
        c.StartBreak(T0);
        c.SkipBreak();
        c.Restart(T0);
        Assert.Equal(1200, c.RemainingSeconds);

        Run(c, T0, 1200, new ActivitySample(1, MustWait: true));
        Assert.Equal(Phase.Waiting, c.Phase);
        c.Restart(T0);
        Assert.Equal(Phase.Counting, c.Phase);
        Assert.Equal(1200, c.RemainingSeconds);
    }

    [Fact] public void RestartLeavesAPauseOrABreakAlone()
    {
        var c = new BreakClock();
        c.Pause(T0.AddHours(1));
        c.Restart(T0);
        Assert.True(c.IsPaused);
        c.Resume(T0);
        c.StartBreak(T0);
        c.Restart(T0);
        Assert.True(c.IsOnBreak);
    }

    [Fact] public void AlwaysOnByDefaultAndPauseAppsMatch()
    {
        var s = new SightSettings();
        Assert.False(s.WorkHours.Enabled);
        Assert.True(s.IsPauseApp("Ableton Live 12 Suite"));
        Assert.True(s.IsPauseApp("reaper"));
        Assert.False(s.IsPauseApp("chrome"));
    }

    [Fact] public void WorkHoursSundayToThursday()
    {
        var wh = new WorkHours { Enabled = true };
        Assert.True(wh.Contains(new DateTime(2026, 12, 20, 9, 0, 0)));    // Sunday
        Assert.False(wh.Contains(new DateTime(2026, 12, 25, 12, 0, 0)));  // Friday
        Assert.False(wh.Contains(new DateTime(2026, 12, 24, 18, 0, 0)));  // Thursday 18:00
    }
}
