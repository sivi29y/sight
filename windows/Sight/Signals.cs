using System.Diagnostics;
using System.Runtime.InteropServices;
using System.Text;
using Microsoft.Win32;
using Sight.Core;

namespace Sight;

/// <summary>Read-only probes of system state. None need admin rights or special permissions.</summary>
static class Signals
{
    // MARK: Input idle time

    [StructLayout(LayoutKind.Sequential)]
    struct LASTINPUTINFO { public uint cbSize; public uint dwTime; }

    [DllImport("user32.dll")] static extern bool GetLastInputInfo(ref LASTINPUTINFO info);

    /// <summary>Seconds since the last keyboard or mouse input, from any app.</summary>
    public static double SecondsSinceLastInput()
    {
        var info = new LASTINPUTINFO { cbSize = (uint)Marshal.SizeOf<LASTINPUTINFO>() };
        if (!GetLastInputInfo(ref info)) return 0;
        return unchecked((uint)Environment.TickCount - info.dwTime) / 1000.0;
    }

    // MARK: Calls

    /// <summary>
    /// True while any app is using the camera or microphone. Windows records this for the
    /// privacy indicator: an entry whose LastUsedTimeStop is 0 is in use right now.
    /// </summary>
    public static bool CameraOrMicrophoneInUse() => InUse("webcam") || InUse("microphone");

    static bool InUse(string capability)
    {
        try
        {
            using var root = Registry.CurrentUser.OpenSubKey(
                $@"Software\Microsoft\Windows\CurrentVersion\CapabilityAccessManager\ConsentStore\{capability}");
            return root != null && AnyActive(root, depth: 0);
        }
        catch { return false; }
    }

    static bool AnyActive(RegistryKey key, int depth)
    {
        foreach (var name in key.GetSubKeyNames())
        {
            using var sub = key.OpenSubKey(name);
            if (sub == null) continue;
            if (sub.GetValue("LastUsedTimeStop") is long stop && stop == 0 &&
                sub.GetValue("LastUsedTimeStart") is long start && start > 0) return true;
            if (depth < 1 && AnyActive(sub, depth + 1)) return true;   // NonPackaged\<app>
        }
        return false;
    }

    // MARK: Things that turn breaks off

    /// <summary>The first running app from the user's list, if any.</summary>
    public static string? OpenPauseApp(SightSettings settings)
    {
        foreach (var p in Process.GetProcesses())
        {
            try
            {
                // Process names, e.g. "Ableton Live 12 Suite", "FL64", "reaper", "Resolve".
                if (settings.IsPauseApp(p.ProcessName)) return p.ProcessName;
            }
            catch { }
            finally { p.Dispose(); }
        }
        return null;
    }

    static readonly HashSet<string> Browsers = new(StringComparer.OrdinalIgnoreCase)
    {
        "chrome", "msedge", "firefox", "brave", "opera", "vivaldi", "arc", "zen",
    };

    [DllImport("user32.dll")] static extern bool EnumWindows(EnumWindowsProc cb, IntPtr lParam);
    delegate bool EnumWindowsProc(IntPtr hWnd, IntPtr lParam);
    [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr hWnd);
    [DllImport("user32.dll")] static extern bool IsIconic(IntPtr hWnd);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetWindowText(IntPtr hWnd, StringBuilder text, int max);
    [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr hWnd, out uint pid);

    /// <summary>
    /// True if a browser window (not minimized) shows a YouTube tab, or the YouTube app is open.
    /// Browsers put the active tab's title in the window title, e.g. "Video - YouTube - Google Chrome".
    /// </summary>
    public static bool YouTubeShowing()
    {
        var found = false;
        var sb = new StringBuilder(512);
        EnumWindows((hWnd, _) =>
        {
            if (!IsWindowVisible(hWnd) || IsIconic(hWnd)) return true;
            sb.Clear();
            if (GetWindowText(hWnd, sb, sb.Capacity) == 0) return true;
            var title = sb.ToString();
            if (!title.Contains("YouTube", StringComparison.OrdinalIgnoreCase)) return true;
            GetWindowThreadProcessId(hWnd, out var pid);
            try
            {
                using var p = Process.GetProcessById((int)pid);
                if (Browsers.Contains(p.ProcessName) || title.Equals("YouTube", StringComparison.OrdinalIgnoreCase))
                {
                    found = true;
                    return false;
                }
            }
            catch { }
            return true;
        }, IntPtr.Zero);
        return found;
    }
}
