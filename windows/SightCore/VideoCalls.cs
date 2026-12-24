namespace Sight.Core;

/// <summary>Recognises video-call apps, meeting windows and YouTube, by program name or window title.</summary>
public static class VideoCalls
{
    /// <summary>Program names (start of the name, any case) of call apps, with the name to show.</summary>
    static readonly (string Prefix, string Name)[] Apps =
    {
        ("zoom", "Zoom"), ("ZoomWebviewHost", "Zoom"), ("teams-for-linux", "Teams"), ("ms-teams", "Teams"),
        ("teams", "Teams"), ("webex", "Webex"), ("CiscoCollabHost", "Webex"), ("slack", "Slack"),
        ("discord", "Discord"), ("skypeforlinux", "Skype"), ("skype", "Skype"), ("whatsapp", "WhatsApp"),
        ("wasistlos", "WhatsApp"), ("signal-desktop", "Signal"), ("telegram-desktop", "Telegram"),
        ("element-desktop", "Element"), ("FaceTime", "FaceTime"), ("loom", "Loom"), ("gather", "Gather"),
    };

    /// <summary>Browsers, by program name.</summary>
    static readonly string[] Browsers =
    {
        "chrome", "google-chrome", "chromium", "chromium-browser", "brave", "brave-browser", "vivaldi", "opera",
        "msedge", "microsoft-edge", "firefox", "firefox-esr", "librewolf", "zen", "waterfox", "epiphany", "falkon",
    };

    /// <summary>The call app's display name, or null.</summary>
    public static string? AppName(string program)
    {
        var p = Path.GetFileName(program.Trim());
        foreach (var (prefix, name) in Apps)
            if (p.StartsWith(prefix, StringComparison.OrdinalIgnoreCase)) return name;
        return null;
    }

    public static bool IsBrowser(string program)
    {
        var p = Path.GetFileName(program.Trim());
        return Browsers.Any(b => p.Equals(b, StringComparison.OrdinalIgnoreCase)
                              || p.StartsWith(b + "-", StringComparison.OrdinalIgnoreCase)
                              || p.StartsWith(b + "_", StringComparison.OrdinalIgnoreCase));
    }

    /// <summary>The meeting service a window title shows, or null. Browsers put the page title first.</summary>
    public static string? MeetingName(string title)
    {
        var t = title.Trim();
        if (t.Length == 0) return null;
        if (t.StartsWith("Meet - ", StringComparison.Ordinal) || t.StartsWith("Meet – ", StringComparison.Ordinal)
            || t.Contains("Google Meet", StringComparison.OrdinalIgnoreCase)) return "Google Meet";
        if (t.StartsWith("Zoom Meeting", StringComparison.OrdinalIgnoreCase)
            || t.Contains("Zoom Workplace", StringComparison.OrdinalIgnoreCase)
            || t.Contains("Zoom Webinar", StringComparison.OrdinalIgnoreCase)) return "Zoom";
        if (t.Contains("| Microsoft Teams", StringComparison.OrdinalIgnoreCase)
            || t.StartsWith("Meeting with", StringComparison.OrdinalIgnoreCase)
               && t.Contains("Teams", StringComparison.OrdinalIgnoreCase)) return "Teams";
        if (t.Contains("Jitsi Meet", StringComparison.OrdinalIgnoreCase)) return "Jitsi";
        if (t.Contains("Whereby", StringComparison.OrdinalIgnoreCase)) return "Whereby";
        if (t.Contains("Webex", StringComparison.OrdinalIgnoreCase)) return "Webex";
        if (t.Contains("Huddle", StringComparison.Ordinal) && t.Contains("Slack", StringComparison.OrdinalIgnoreCase)) return "Slack";
        return null;
    }

    /// <summary>A browser window title for a YouTube page ("Song - YouTube - Google Chrome").</summary>
    public static bool IsYouTubeTitle(string title) =>
        title.Contains(" - YouTube", StringComparison.Ordinal) || title.Contains(" – YouTube", StringComparison.Ordinal)
        || title.StartsWith("YouTube", StringComparison.Ordinal);

    /// <summary>The call going on (Linux), from which programs use the camera and microphone.
    /// <paramref name="micPrograms"/> is null when the system can't say who is recording; then
    /// <paramref name="micOn"/> says whether anyone is, and any open call app counts.</summary>
    public static string? LiveCall(IReadOnlyCollection<string> cameraPrograms, bool cameraOn,
        IReadOnlyCollection<string>? micPrograms, bool micOn,
        IEnumerable<string> running, Func<IReadOnlyCollection<string>> windowTitles)
    {
        if (!cameraOn && !micOn) return null;

        var users = cameraPrograms.Concat(micPrograms ?? running).ToList();
        foreach (var u in users)
            if (AppName(u) is { } name) return name;

        if (users.Any(IsBrowser) || micPrograms == null)
        {
            var titles = windowTitles();
            foreach (var title in titles)
                if (MeetingName(title) is { } meeting) return meeting;
            // On Wayland there are no window titles to read: a browser using the camera is taken for a call.
            if (titles.Count == 0 && cameraPrograms.Any(IsBrowser)) return "browser";
        }
        return null;
    }
}
