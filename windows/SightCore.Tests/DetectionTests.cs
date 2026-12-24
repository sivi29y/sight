using Sight.Core;
using Xunit;

public class LinuxLiveCallTests
{
    static readonly string[] None = { };
    static readonly string[] MeetWindow = { "Meet - abc-defg-hij - Google Chrome" };

    /// <param name="mic">Null: the system can't say who is recording.</param>
    static string? Call(string[] camera, string[]? mic, string[] titles, bool micOn = false, string[]? running = null) =>
        VideoCalls.LiveCall(camera, camera.Length > 0, mic, micOn || mic is { Length: > 0 }, running ?? None, () => titles);

    [Fact] public void NothingRecordingIsNoCall() => Assert.Null(Call(None, None, MeetWindow, running: new[] { "zoom" }));

    [Fact] public void ARecordingCallAppIsACall() => Assert.Equal("Zoom", Call(None, new[] { "zoom" }, None));

    [Fact] public void ARecordingBrowserNeedsAMeetingWindow()
    {
        Assert.Equal("Google Meet", Call(None, new[] { "chrome" }, MeetWindow));
        Assert.Null(Call(None, new[] { "chrome" }, new[] { "Voice search - Google Chrome" }));
    }

    [Fact] public void DictationBesideAMeetingWindowIsNoCall() => Assert.Null(Call(None, new[] { "dictation" }, MeetWindow));

    [Fact] public void WithoutTitlesOnlyABrowserOnCameraIsACall()   // Wayland
    {
        Assert.Equal("browser", Call(new[] { "firefox" }, None, None));
        Assert.Null(Call(None, new[] { "firefox" }, None));
    }

    [Fact] public void AnyOpenCallAppCountsWhenWhoRecordsIsUnknown()
    {
        Assert.Equal("Discord", Call(None, null, None, micOn: true, running: new[] { "bash", "Discord" }));
        Assert.Null(Call(None, null, None, micOn: false, running: new[] { "Discord" }));
    }
}

public class WindowsRulesTests
{
    [Fact] public void InUseMeansStartedAndNotStopped()
    {
        Assert.True(WindowsRules.InUse(133_000_000_000L, 0L));
        Assert.False(WindowsRules.InUse(133_000_000_000L, 133_000_000_500L));
        Assert.False(WindowsRules.InUse(0L, 0L));       // never used
        Assert.False(WindowsRules.InUse(null, null));   // no record
    }

    [Theory]
    [InlineData("Lofi beats - YouTube - Google Chrome", "chrome", true)]
    [InlineData("YouTube", "YouTubeApp", true)]
    [InlineData("youtube-notes.txt - Notepad", "notepad", false)]
    public void KnowsYouTubeWindows(string title, string program, bool yt) =>
        Assert.Equal(yt, WindowsRules.ShowsYouTube(title, () => program));

    [Fact] public void OtherWindowsProgramsAreNotLookedUp() =>
        Assert.False(WindowsRules.ShowsYouTube("Inbox - Google Chrome", () => throw new InvalidOperationException()));
}
