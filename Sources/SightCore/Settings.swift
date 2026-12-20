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
    public var workHours: WorkHours

    public init(
        intervalSeconds: Int = 20 * 60,
        breakSeconds: Int = 20,
        snoozeSeconds: Int = 2 * 60,
        soundEnabled: Bool = true,
        workHours: WorkHours = .default
    ) {
        self.intervalSeconds = intervalSeconds
        self.breakSeconds = breakSeconds
        self.snoozeSeconds = snoozeSeconds
        self.soundEnabled = soundEnabled
        self.workHours = workHours
    }

    public static let `default` = SightSettings()

    /// Clamp values to sensible ranges so a bad stored value can't break the timer.
    public var sanitized: SightSettings {
        var s = self
        s.intervalSeconds = min(max(s.intervalSeconds, 60), 4 * 60 * 60)
        s.breakSeconds = min(max(s.breakSeconds, 5), 5 * 60)
        s.snoozeSeconds = min(max(s.snoozeSeconds, 30), s.intervalSeconds)
        return s
    }
}
