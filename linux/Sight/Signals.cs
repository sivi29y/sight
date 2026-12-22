using System.Diagnostics;
using System.Runtime.InteropServices;
using Sight.Core;

namespace Sight;

/// <summary>
/// What Sight can learn about the Linux desktop. Every source is optional: a desktop
/// that doesn't offer one is skipped, and Sight falls back to the next.
/// </summary>
static class Signals
{
    static readonly bool IsWayland =
        Environment.GetEnvironmentVariable("XDG_SESSION_TYPE") == "wayland"
        || !string.IsNullOrEmpty(Environment.GetEnvironmentVariable("WAYLAND_DISPLAY"));

    /// <summary>Sources that failed once are not asked again.</summary>
    static readonly HashSet<string> Broken = new();

    // MARK: Idle

    /// <summary>Seconds since the last keyboard or mouse input.</summary>
    public static double SecondsSinceLastInput()
    {
        // On X11 the X server knows directly. (Under Wayland it only sees X apps' input, so don't ask it.)
        if (!IsWayland && X11.IdleMilliseconds() is { } x) return x / 1000.0;
        // GNOME (Wayland and X11).
        if (Bus("mutter", user: true, "call", "org.gnome.Mutter.IdleMonitor", "/org/gnome/Mutter/IdleMonitor/Core",
                "org.gnome.Mutter.IdleMonitor", "GetIdletime") is { } m && LinuxParse.BusNumber(m) is { } ms)
            return ms / 1000.0;
        // KDE Plasma and others with the freedesktop screensaver interface (milliseconds).
        if (Bus("fdo-idle", user: true, "call", "org.freedesktop.ScreenSaver", "/ScreenSaver",
                "org.freedesktop.ScreenSaver", "GetSessionIdleTime") is { } f && LinuxParse.BusNumber(f) is { } fms)
            return fms / 1000.0;
        return 0;   // unknown: count as active; locking the screen still counts as a break
    }

    // MARK: Away

    /// <summary>The screen is locked or the screensaver is on.</summary>
    public static bool ScreenLocked()
    {
        if (Bus("login1-lock", user: false, "get-property", "org.freedesktop.login1", "/org/freedesktop/login1/session/auto",
                "org.freedesktop.login1.Session", "LockedHint") is { } l && LinuxParse.BusBool(l) == true) return true;
        if (Bus("gnome-saver", user: true, "call", "org.gnome.ScreenSaver", "/org/gnome/ScreenSaver",
                "org.gnome.ScreenSaver", "GetActive") is { } g && LinuxParse.BusBool(g) == true) return true;
        if (Bus("fdo-saver", user: true, "call", "org.freedesktop.ScreenSaver", "/ScreenSaver",
                "org.freedesktop.ScreenSaver", "GetActive") is { } f && LinuxParse.BusBool(f) == true) return true;
        return false;
    }

    // MARK: Display kept awake

    /// <summary>Something (usually a video player) is keeping the screen from going idle.</summary>
    public static bool DisplayKeptAwake()
    {
        // GNOME: 8 = "inhibit the session being marked as idle".
        if (Bus("gnome-inhibit", user: true, "call", "org.gnome.SessionManager", "/org/gnome/SessionManager",
                "org.gnome.SessionManager", "IsInhibited", "u", "8") is { } g && LinuxParse.BusBool(g) is { } gi) return gi;
        // KDE and other freedesktop power managers.
        if (Bus("fdo-inhibit", user: true, "call", "org.freedesktop.PowerManagement", "/org/freedesktop/PowerManagement/Inhibit",
                "org.freedesktop.PowerManagement.Inhibit", "HasInhibit") is { } f && LinuxParse.BusBool(f) is { } fi) return fi;
        return false;
    }

    /// <summary>The focused window is fullscreen (X11 only; unknown on Wayland).</summary>
    public static bool ActiveWindowFullscreen() => !IsWayland && X11.ActiveWindowFullscreen();

    /// <summary>The focused window's title (X11 only).</summary>
    public static string? ActiveWindowTitle() => IsWayland ? null : X11.ActiveWindowTitle();

    /// <summary>All top-level window titles (X11 only).</summary>
    public static List<string> WindowTitles() => IsWayland ? new() : X11.WindowTitles();

    // MARK: Camera and microphone

    /// <summary>Processes with a camera (/dev/video*) open.</summary>
    public static List<int> CameraUsers()
    {
        var users = new List<int>();
        foreach (var pid in Pids())
        {
            try
            {
                foreach (var fd in Directory.EnumerateFileSystemEntries($"/proc/{pid}/fd"))
                {
                    var target = new FileInfo(fd).LinkTarget;
                    if (target != null && target.StartsWith("/dev/video", StringComparison.Ordinal)) { users.Add(pid); break; }
                }
            }
            catch { }   // another user's process, or it just ended
        }
        return users;
    }

    /// <summary>Programs recording from a microphone right now, or null if Sight can't tell which.</summary>
    public static List<LinuxParse.Recorder>? MicrophoneUsers()
    {
        if (!Broken.Contains("pactl"))
        {
            var outputs = Run("pactl", "-f", "json", "list", "source-outputs");
            if (outputs != null)
            {
                var monitors = LinuxParse.MonitorSources(Run("pactl", "-f", "json", "list", "sources") ?? "[]");
                return LinuxParse.Recorders(outputs, monitors);
            }
            Broken.Add("pactl");
        }
        return null;
    }

    /// <summary>Any microphone is recording. Uses PulseAudio/PipeWire if possible, else ALSA's own status.</summary>
    public static bool MicrophoneInUse(List<LinuxParse.Recorder>? users)
    {
        if (users != null) return users.Count > 0;
        try
        {
            foreach (var card in Directory.EnumerateDirectories("/proc/asound", "card*"))
            foreach (var pcm in Directory.EnumerateDirectories(card, "pcm*c"))
            foreach (var sub in Directory.EnumerateDirectories(pcm, "sub*"))
                if (LinuxParse.AlsaRunning(File.ReadAllText(Path.Combine(sub, "status")))) return true;
        }
        catch { }
        return false;
    }

    // MARK: Processes

    public static IEnumerable<int> Pids()
    {
        string[] dirs;
        try { dirs = Directory.GetDirectories("/proc"); } catch { yield break; }
        foreach (var dir in dirs)
            if (int.TryParse(Path.GetFileName(dir), out var pid)) yield return pid;
    }

    /// <summary>A process's program name: the executable's file name, else its short name.</summary>
    public static string? ProgramName(int pid)
    {
        try
        {
            var exe = new FileInfo($"/proc/{pid}/exe").LinkTarget;
            if (!string.IsNullOrEmpty(exe)) return Path.GetFileName(exe.Replace(" (deleted)", ""));
        }
        catch { }
        try { return File.ReadAllText($"/proc/{pid}/comm").Trim(); } catch { return null; }
    }

    /// <summary>Names of every running program this user can see (executable and short name).</summary>
    public static HashSet<string> RunningPrograms()
    {
        var names = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
        foreach (var pid in Pids())
        {
            try { names.Add(File.ReadAllText($"/proc/{pid}/comm").Trim()); } catch { }
            if (ProgramName(pid) is { } n) names.Add(n);
        }
        return names;
    }

    /// <summary>The first open program on the pause list, by its list entry.</summary>
    public static string? OpenPauseApp(SightSettings s, HashSet<string> running)
    {
        foreach (var entry in s.PauseApps)
        {
            var e = entry.Trim();
            if (e.Length > 0 && running.Any(n => n.StartsWith(e, StringComparison.OrdinalIgnoreCase))) return e;
        }
        return null;
    }

    // MARK: Helpers

    /// <summary>busctl (part of systemd) talks to D-Bus without a library. Null if the call failed.</summary>
    static string? Bus(string key, bool user, params string[] args)
    {
        if (Broken.Contains(key)) return null;
        var all = user ? new[] { "--user", "--timeout=1" }.Concat(args).ToArray() : new[] { "--timeout=1" }.Concat(args).ToArray();
        var output = Run("busctl", all);
        if (output == null) Broken.Add(key);   // this desktop doesn't offer it
        return output;
    }

    /// <summary>Runs a tool for its output; null if it's missing, fails or takes over 2 seconds.</summary>
    public static string? Run(string file, params string[] args)
    {
        try
        {
            var psi = new ProcessStartInfo(file) { RedirectStandardOutput = true, RedirectStandardError = true, UseShellExecute = false };
            foreach (var a in args) psi.ArgumentList.Add(a);
            using var p = Process.Start(psi);
            if (p == null) return null;
            var output = p.StandardOutput.ReadToEndAsync();
            if (!p.WaitForExit(2000)) { try { p.Kill(); } catch { } return null; }
            return p.ExitCode == 0 ? output.Result : null;
        }
        catch { return null; }
    }
}

/// <summary>Just enough Xlib to read idle time and the focused window.</summary>
static unsafe class X11
{
    const string Xlib = "libX11.so.6";
    const string Xss = "libXss.so.1";

    [DllImport(Xlib)] static extern IntPtr XOpenDisplay(IntPtr name);
    [DllImport(Xlib)] static extern nuint XDefaultRootWindow(IntPtr display);
    [DllImport(Xlib)] static extern nuint XInternAtom(IntPtr display, string name, bool onlyIfExists);
    [DllImport(Xlib)] static extern int XGetWindowProperty(IntPtr display, nuint window, nuint property, nint offset, nint length,
        bool delete, nuint reqType, out nuint actualType, out int actualFormat, out nuint nItems, out nuint bytesAfter, out IntPtr prop);
    [DllImport(Xlib)] static extern int XFree(IntPtr data);
    [DllImport(Xss)] static extern IntPtr XScreenSaverAllocInfo();
    [DllImport(Xss)] static extern int XScreenSaverQueryInfo(IntPtr display, nuint drawable, IntPtr info);

    static IntPtr _display;
    static bool _tried, _noXss;
    static readonly Dictionary<string, nuint> Atoms = new();

    static IntPtr Display
    {
        get
        {
            if (_tried) return _display;
            _tried = true;
            // Its own connection, used only from the UI thread. X errors (a window closing
            // while it's read) go to Avalonia's handler, which logs them and carries on.
            try { _display = XOpenDisplay(IntPtr.Zero); } catch { _display = IntPtr.Zero; }
            return _display;
        }
    }

    static nuint Atom(string name)
    {
        if (!Atoms.TryGetValue(name, out var a)) Atoms[name] = a = XInternAtom(Display, name, false);
        return a;
    }

    public static ulong? IdleMilliseconds()
    {
        if (Display == IntPtr.Zero || _noXss) return null;
        try
        {
            var info = XScreenSaverAllocInfo();
            if (info == IntPtr.Zero) { _noXss = true; return null; }
            try
            {
                if (XScreenSaverQueryInfo(Display, XDefaultRootWindow(Display), info) == 0) { _noXss = true; return null; }
                // XScreenSaverInfo: window, state, kind, til_or_since, idle, eventMask.
                return (ulong)Marshal.ReadIntPtr(info, IntPtr.Size + 8 + IntPtr.Size);
            }
            finally { XFree(info); }
        }
        catch (DllNotFoundException) { _noXss = true; return null; }
        catch (EntryPointNotFoundException) { _noXss = true; return null; }
    }

    static nuint[] Windows(nuint window, string property)
    {
        if (XGetWindowProperty(Display, window, Atom(property), 0, 4096, false, 0,
                out _, out var format, out var count, out _, out var data) != 0 || data == IntPtr.Zero) return Array.Empty<nuint>();
        try
        {
            if (format != 32) return Array.Empty<nuint>();
            var result = new nuint[(int)count];
            for (var i = 0; i < result.Length; i++) result[i] = (nuint)(ulong)Marshal.ReadIntPtr(data, i * IntPtr.Size);
            return result;
        }
        finally { XFree(data); }
    }

    static string? Title(nuint window)
    {
        foreach (var (prop, utf8) in new[] { ("_NET_WM_NAME", true), ("WM_NAME", false) })
        {
            if (XGetWindowProperty(Display, window, Atom(prop), 0, 1024, false, 0,
                    out _, out var format, out var count, out _, out var data) != 0 || data == IntPtr.Zero) continue;
            try
            {
                if (format == 8 && count > 0)
                    return utf8 ? Marshal.PtrToStringUTF8(data, (int)count) : Marshal.PtrToStringAnsi(data, (int)count);
            }
            finally { XFree(data); }
        }
        return null;
    }

    static nuint ActiveWindow()
    {
        if (Display == IntPtr.Zero) return 0;
        var w = Windows(XDefaultRootWindow(Display), "_NET_ACTIVE_WINDOW");
        return w.Length > 0 ? w[0] : 0;
    }

    public static string? ActiveWindowTitle()
    {
        try { var w = ActiveWindow(); return w == 0 ? null : Title(w); } catch { return null; }
    }

    public static bool ActiveWindowFullscreen()
    {
        try
        {
            var w = ActiveWindow();
            return w != 0 && Windows(w, "_NET_WM_STATE").Contains(Atom("_NET_WM_STATE_FULLSCREEN"));
        }
        catch { return false; }
    }

    public static List<string> WindowTitles()
    {
        var titles = new List<string>();
        try
        {
            if (Display == IntPtr.Zero) return titles;
            foreach (var w in Windows(XDefaultRootWindow(Display), "_NET_CLIENT_LIST"))
                if (Title(w) is { Length: > 0 } t) titles.Add(t);
        }
        catch { }
        return titles;
    }
}
