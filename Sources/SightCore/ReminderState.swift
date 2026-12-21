import Foundation

/// Which device gives the fixed-clock alerts: the iPhone (they also reach a
/// worn Apple Watch while the phone is locked) or the Apple Watch alone.
public enum AlertDevice: String, Codable, Sendable, CaseIterable {
    case iPhone
    case watch
}

/// What the iPhone and Apple Watch share over the Watch link, so both run
/// the same schedule and only one of them alerts.
public struct ReminderState: Codable, Equatable, Sendable {
    public var running: Bool
    /// Start of the current 20-minute cycle (Start pressed, or the last break).
    public var anchor: Date
    public var device: AlertDevice
    public var settings: SightSettings
    /// No alerts before this: you were at the Mac, which reminds you (from iCloud).
    /// Set by the iPhone; not a user change, so it doesn't move `changedAt`.
    public var quietUntil: Date?
    /// When this was last changed on either device; the newer copy wins.
    public var changedAt: Date

    public init(running: Bool = false, anchor: Date = Date(), device: AlertDevice = .iPhone,
                settings: SightSettings = .default, changedAt: Date = .distantPast) {
        self.running = running
        self.anchor = anchor
        self.device = device
        self.settings = settings
        self.changedAt = changedAt
    }

    /// True if this device should schedule the alerts.
    public func alertsHere(on device: AlertDevice, watchAvailable: Bool) -> Bool {
        guard running else { return false }
        switch device {
        case .iPhone: return self.device == .iPhone || !watchAvailable
        case .watch: return self.device == .watch
        }
    }

    /// The newer of the two copies.
    public func newest(_ other: ReminderState) -> ReminderState {
        other.changedAt > changedAt ? other : self
    }

    // MARK: Watch link messages

    public static let messageKey = "reminderState"

    public var message: [String: Any] {
        guard let data = try? JSONEncoder().encode(self) else { return [:] }
        return [Self.messageKey: data]
    }

    public init?(message: [String: Any]) {
        guard let data = message[Self.messageKey] as? Data,
              let s = try? JSONDecoder().decode(ReminderState.self, from: data) else { return nil }
        self = s
        settings = s.settings.sanitized
    }

    // MARK: Saved on this device

    static let key = "reminderState.v1"

    public static func load(from defaults: UserDefaults = .standard) -> ReminderState? {
        guard let data = defaults.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(ReminderState.self, from: data)
    }

    public func save(to defaults: UserDefaults = .standard) {
        if let data = try? JSONEncoder().encode(self) { defaults.set(data, forKey: Self.key) }
    }
}
