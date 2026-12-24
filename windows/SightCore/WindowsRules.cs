namespace Sight.Core;

/// <summary>What Windows' own records mean. Kept here so it's tested anywhere.</summary>
public static class WindowsRules
{
    static readonly HashSet<string> Browsers = new(StringComparer.OrdinalIgnoreCase)
    {
        "chrome", "msedge", "firefox", "brave", "opera", "vivaldi", "arc", "zen",
    };

    /// <summary>A camera or microphone entry (LastUsedTimeStart and LastUsedTimeStop) that's in use
    /// right now: it was started and has no stop time.</summary>
    public static bool InUse(object? start, object? stop) => stop is 0L && start is long s && s > 0;

    /// <summary>A visible window shows YouTube: a browser's front tab, or the YouTube app.
    /// <paramref name="program"/> is asked only if the title mentions YouTube.</summary>
    public static bool ShowsYouTube(string title, Func<string> program) =>
        title.Contains("YouTube", StringComparison.OrdinalIgnoreCase)
        && (Browsers.Contains(program()) || title.Equals("YouTube", StringComparison.OrdinalIgnoreCase));
}
