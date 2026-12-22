using System.Text.Json;
using Sight.Core;

namespace Sight;

/// <summary>Settings in ~/.config/sight/settings.json, and the start-at-login switch (an XDG autostart entry).</summary>
static class Store
{
    static string ConfigHome =>
        Environment.GetEnvironmentVariable("XDG_CONFIG_HOME") is { Length: > 0 } x
            ? x : Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.UserProfile), ".config");

    static string Dir => Path.Combine(ConfigHome, "sight");
    static string FilePath => Path.Combine(Dir, "settings.json");
    static string AutostartPath => Path.Combine(ConfigHome, "autostart", "sight.desktop");

    /// <summary>Audio and video editors on Linux (start of the program name).</summary>
    public static readonly List<string> DefaultPauseApps = new()
    {
        "ardour", "reaper", "bitwig-studio", "BitwigStudio", "resolve", "kdenlive", "shotcut", "lmms", "audacity",
        "olive-editor", "flowblade", "openshot", "renoise", "zrythm", "qtractor", "rosegarden", "musescore",
    };

    public static bool IsFirstRun => !File.Exists(FilePath);

    public static SightSettings Load()
    {
        try { return (JsonSerializer.Deserialize<SightSettings>(File.ReadAllText(FilePath)) ?? Default()).Sanitized(); }
        catch { return Default(); }
    }

    static SightSettings Default() => new SightSettings { PauseApps = DefaultPauseApps.ToList() };

    public static void Save(SightSettings s)
    {
        Directory.CreateDirectory(Dir);
        File.WriteAllText(FilePath, JsonSerializer.Serialize(s, new JsonSerializerOptions { WriteIndented = true }));
    }

    /// <summary>Where to start Sight from. Inside an AppImage the running file sits in a temporary
    /// mount that is gone after logout, so use the AppImage itself.</summary>
    static string? ProgramPath => Environment.GetEnvironmentVariable("APPIMAGE") is { Length: > 0 } image ? image : Environment.ProcessPath;

    public static bool StartsAtLogin
    {
        get => File.Exists(AutostartPath);
        set
        {
            try
            {
                if (!value) { File.Delete(AutostartPath); return; }
                Directory.CreateDirectory(Path.GetDirectoryName(AutostartPath)!);
                File.WriteAllText(AutostartPath, $"""
                    [Desktop Entry]
                    Type=Application
                    Name=Sight
                    Comment=20-20-20 eye break reminder
                    Exec="{ProgramPath}"
                    Icon=sight
                    Terminal=false
                    X-GNOME-Autostart-enabled=true
                    """ + "\n");
            }
            catch { }
        }
    }
}
