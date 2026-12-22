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
}
