using Sight.Core;
using Xunit;

public class VideoCallsTests
{
    [Theory]
    [InlineData("zoom", "Zoom")]
    [InlineData("/opt/zoom/ZoomWebviewHost", "Zoom")]
    [InlineData("teams-for-linux", "Teams")]
    [InlineData("Discord", "Discord")]
    [InlineData("skypeforlinux", "Skype")]
    [InlineData("signal-desktop", "Signal")]
    public void KnowsCallApps(string program, string name) => Assert.Equal(name, VideoCalls.AppName(program));

    [Theory]
    [InlineData("gnome-terminal-server")]
    [InlineData("code")]
    [InlineData("firefox")]
    public void OtherAppsAreNotCalls(string program) => Assert.Null(VideoCalls.AppName(program));

    [Theory]
    [InlineData("firefox", true)]
    [InlineData("/usr/lib/chromium/chromium", true)]
    [InlineData("google-chrome-stable", true)]
    [InlineData("brave-browser", true)]
    [InlineData("zoom", false)]
    [InlineData("chromedriver", false)]
    public void KnowsBrowsers(string program, bool browser) => Assert.Equal(browser, VideoCalls.IsBrowser(program));

    [Theory]
    [InlineData("Meet - abc-defg-hij - Google Chrome", "Google Meet")]
    [InlineData("Weekly sync | Microsoft Teams — Mozilla Firefox", "Teams")]
    [InlineData("Zoom Meeting", "Zoom")]
    [InlineData("Jitsi Meet — Mozilla Firefox", "Jitsi")]
    public void KnowsMeetingWindows(string title, string name) => Assert.Equal(name, VideoCalls.MeetingName(title));

    [Theory]
    [InlineData("Inbox (3) - Gmail - Google Chrome")]
    [InlineData("Lofi beats - YouTube — Mozilla Firefox")]
    [InlineData("")]
    public void OtherWindowsAreNotMeetings(string title) => Assert.Null(VideoCalls.MeetingName(title));

    [Theory]
    [InlineData("Lofi beats - YouTube — Mozilla Firefox", true)]
    [InlineData("(2) How to bake bread - YouTube - Google Chrome", true)]
    [InlineData("YouTube Music - Brave", true)]
    [InlineData("Why I left YouTube: a blog post - Medium", false)]
    public void KnowsYouTubeWindows(string title, bool yt) => Assert.Equal(yt, VideoCalls.IsYouTubeTitle(title));

    [Fact]
    public void OldSettingsGetCallPauseOn()
    {
        var s = System.Text.Json.JsonSerializer.Deserialize<SightSettings>("""{"IntervalSeconds":600}""")!;
        Assert.True(s.PauseForCalls);
    }
}

public class LinuxParseTests
{
    [Theory]
    [InlineData("t 12345\n", 12345UL)]
    [InlineData("u 7", 7UL)]
    public void ReadsBusNumbers(string output, ulong value) => Assert.Equal(value, LinuxParse.BusNumber(output));

    [Theory]
    [InlineData("")]
    [InlineData("b true")]
    [InlineData("Call failed: The name is not activatable")]
    public void RejectsOtherBusReplies(string output) => Assert.Null(LinuxParse.BusNumber(output));

    [Fact]
    public void ReadsBusBools()
    {
        Assert.True(LinuxParse.BusBool("b true\n"));
        Assert.False(LinuxParse.BusBool("b false"));
        Assert.Null(LinuxParse.BusBool("Failed to get property"));
    }

    const string SourceOutputs = """
    [
      {"index":41,"source":1,"corked":false,"properties":{"application.name":"ZOOM VoiceEngine","application.process.id":"4242","application.process.binary":"zoom"}},
      {"index":42,"source":1,"corked":true,"properties":{"application.process.id":"5000","application.process.binary":"firefox"}},
      {"index":43,"source":7,"corked":false,"properties":{"application.process.id":"6000","application.process.binary":"easyeffects"}}
    ]
    """;

    [Fact]
    public void FindsWhoIsRecording()
    {
        var monitors = LinuxParse.MonitorSources("""[{"index":7,"name":"alsa_output.pci.analog-stereo.monitor"},{"index":1,"name":"alsa_input.pci.analog-stereo"}]""");
        Assert.Equal(new[] { "7" }, monitors);
        var r = LinuxParse.Recorders(SourceOutputs, monitors);
        Assert.Single(r);
        Assert.Equal(new LinuxParse.Recorder(4242, "zoom"), r[0]);
    }

    [Fact]
    public void BadJsonMeansNobody() => Assert.Empty(LinuxParse.Recorders("not json"));

    [Fact]
    public void ReadsAlsaState()
    {
        Assert.True(LinuxParse.AlsaRunning("state: RUNNING\nowner_pid   : 1234\n"));
        Assert.False(LinuxParse.AlsaRunning("closed\n"));
        Assert.False(LinuxParse.AlsaRunning("state: PREPARED\n"));
    }
}
