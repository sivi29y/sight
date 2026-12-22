import Foundation

/// User-adjustable settings, shared by every Sight app.
public struct SightSettings: Codable, Equatable, Sendable {
    /// Active screen time before a break, in seconds. Default 20 minutes.
    public var intervalSeconds: Int
    /// Length of a break, in seconds. Also the amount of no-input time that
    /// counts as having looked away. Default 20 seconds.
    public var breakSeconds: Int
    /// How long a skipped break waits before coming back, in seconds. Default 2 minutes.
    public var snoozeSeconds: Int
    /// Play a gentle sound when a break ends.
    public var soundEnabled: Bool
    /// Off by default: Sight is on whenever the Mac is.
    public var workHours: WorkHours
    /// Mac: while any of these apps is open, no breaks. Matched against the
    /// start of the app's name, so "Cubase" also matches "Cubase 14".
    public var pauseApps: [String]
    /// Mac: no breaks while a YouTube video is playing.
    public var pauseForYouTube: Bool
    /// Mac: no breaks while a video call is live (Zoom, Google Meet, Teams, FaceTime…).
    public var pauseForCalls: Bool

    public init(
        intervalSeconds: Int = 20 * 60,
        breakSeconds: Int = 20,
        snoozeSeconds: Int = 2 * 60,
        soundEnabled: Bool = true,
        workHours: WorkHours = .defaultOff,
        pauseApps: [String] = SightSettings.defaultPauseApps,
        pauseForYouTube: Bool = true,
        pauseForCalls: Bool = true
    ) {
        self.intervalSeconds = intervalSeconds
        self.breakSeconds = breakSeconds
        self.snoozeSeconds = snoozeSeconds
        self.soundEnabled = soundEnabled
        self.workHours = workHours
        self.pauseApps = pauseApps
        self.pauseForYouTube = pauseForYouTube
        self.pauseForCalls = pauseForCalls
    }

    public static let `default` = SightSettings()

    /// Audio and video editors: breaks would interrupt recording or editing.
    public static let defaultPauseApps = [
        "Logic Pro", "Final Cut Pro", "GarageBand", "Ableton Live", "Pro Tools",
        "Cubase", "Nuendo", "Studio One", "REAPER", "Bitwig Studio", "FL Studio",
        "Reason", "Digital Performer",
    ]

    /// True if an app with this name should pause Sight.
    public func isPauseApp(named name: String) -> Bool {
        pauseApps.contains { entry in
            let e = entry.trimmingCharacters(in: .whitespaces)
            return !e.isEmpty && name.range(of: e, options: [.caseInsensitive, .anchored]) != nil
        }
    }

    /// Clamp values to sensible ranges so a bad stored value can't break the timer.
    public var sanitized: SightSettings {
        var s = self
        s.intervalSeconds = min(max(s.intervalSeconds, 60), 4 * 60 * 60)
        s.breakSeconds = min(max(s.breakSeconds, 5), 5 * 60)
        s.snoozeSeconds = min(max(s.snoozeSeconds, 30), s.intervalSeconds)
        return s
    }

    // Settings saved by older versions lack newer keys: fill in defaults.
    private enum CodingKeys: String, CodingKey {
        case intervalSeconds, breakSeconds, snoozeSeconds, soundEnabled, workHours, pauseApps, pauseForYouTube, pauseForCalls
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = SightSettings.default
        intervalSeconds = try c.decodeIfPresent(Int.self, forKey: .intervalSeconds) ?? d.intervalSeconds
        breakSeconds = try c.decodeIfPresent(Int.self, forKey: .breakSeconds) ?? d.breakSeconds
        snoozeSeconds = try c.decodeIfPresent(Int.self, forKey: .snoozeSeconds) ?? d.snoozeSeconds
        soundEnabled = try c.decodeIfPresent(Bool.self, forKey: .soundEnabled) ?? d.soundEnabled
        workHours = try c.decodeIfPresent(WorkHours.self, forKey: .workHours) ?? d.workHours
        pauseApps = try c.decodeIfPresent([String].self, forKey: .pauseApps) ?? d.pauseApps
        pauseForYouTube = try c.decodeIfPresent(Bool.self, forKey: .pauseForYouTube) ?? d.pauseForYouTube
        pauseForCalls = try c.decodeIfPresent(Bool.self, forKey: .pauseForCalls) ?? d.pauseForCalls
    }
}
