using System.Globalization;
using System.Text.Json;

namespace Sight.Core;

/// <summary>Reads the output of the Linux tools Sight asks (busctl, pactl, /proc). Kept here so it's tested anywhere.</summary>
public static class LinuxParse
{
    /// <summary>A busctl reply with one number, such as "t 12345" or "u 7". Null if it isn't one.</summary>
    public static ulong? BusNumber(string output)
    {
        var parts = output.Trim().Split(' ', 2, StringSplitOptions.RemoveEmptyEntries);
        if (parts.Length != 2 || parts[0] is not ("t" or "u" or "x" or "i" or "q" or "y")) return null;
        return ulong.TryParse(parts[1], NumberStyles.None, CultureInfo.InvariantCulture, out var v) ? v : null;
    }

    /// <summary>A busctl reply with one boolean, "b true" or "b false". Null if it isn't one.</summary>
    public static bool? BusBool(string output) => output.Trim() switch
    {
        "b true" => true,
        "b false" => false,
        _ => null,
    };

    /// <summary>One program that's recording from a microphone, from `pactl -f json list source-outputs`.</summary>
    public readonly record struct Recorder(int? Pid, string Program);

    /// <summary>Programs recording right now: skips paused (corked) streams and ones reading a speaker monitor.</summary>
    public static List<Recorder> Recorders(string pactlJson, ISet<string>? monitorSources = null)
    {
        var result = new List<Recorder>();
        try
        {
            using var doc = JsonDocument.Parse(pactlJson);
            if (doc.RootElement.ValueKind != JsonValueKind.Array) return result;
            foreach (var o in doc.RootElement.EnumerateArray())
            {
                if (o.TryGetProperty("corked", out var corked) && corked.ValueKind == JsonValueKind.True) continue;
                if (monitorSources != null && o.TryGetProperty("source", out var src)
                    && monitorSources.Contains(src.ToString())) continue;
                if (!o.TryGetProperty("properties", out var props) || props.ValueKind != JsonValueKind.Object) continue;
                string? Prop(string key) => props.TryGetProperty(key, out var v) ? v.GetString() : null;
                var program = Prop("application.process.binary") ?? Prop("application.name") ?? "";
                int? pid = int.TryParse(Prop("application.process.id"), out var p) ? p : null;
                // Desktop sound effects and level meters aren't someone talking.
                if (program.Length == 0 && pid == null) continue;
                result.Add(new Recorder(pid, program));
            }
        }
        catch (JsonException) { }
        return result;
    }

    /// <summary>Indexes of speaker-monitor sources, from `pactl -f json list sources`.</summary>
    public static HashSet<string> MonitorSources(string pactlJson)
    {
        var result = new HashSet<string>();
        try
        {
            using var doc = JsonDocument.Parse(pactlJson);
            if (doc.RootElement.ValueKind != JsonValueKind.Array) return result;
            foreach (var o in doc.RootElement.EnumerateArray())
            {
                var name = o.TryGetProperty("name", out var n) ? n.GetString() ?? "" : "";
                if (name.EndsWith(".monitor", StringComparison.Ordinal) && o.TryGetProperty("index", out var index))
                    result.Add(index.ToString());
            }
        }
        catch (JsonException) { }
        return result;
    }

    /// <summary>An ALSA capture substream's status file says it's recording.</summary>
    public static bool AlsaRunning(string status) =>
        status.Split('\n').Any(l => l.Trim().Equals("state: RUNNING", StringComparison.Ordinal));
}
