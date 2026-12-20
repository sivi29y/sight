import Foundation

/// Settings saved on this device. iCloud key-value sync comes in a later step;
/// it will write through the same keys.
public enum SettingsStore {
    static let key = "settings.v1"

    public static func load(from defaults: UserDefaults = .standard) -> SightSettings {
        guard let data = defaults.data(forKey: key),
              let s = try? JSONDecoder().decode(SightSettings.self, from: data) else { return .default }
        return s.sanitized
    }

    public static func save(_ s: SightSettings, to defaults: UserDefaults = .standard) {
        if let data = try? JSONEncoder().encode(s) { defaults.set(data, forKey: key) }
    }
}

/// The shared break clock as last seen on this device. iCloud (CloudKit) sync
/// comes in a later step; until then each device keeps its own copy.
public enum BreakStateStore {
    static let key = "sharedBreakState.v1"

    public static func load(from defaults: UserDefaults = .standard) -> SharedBreakState {
        guard let data = defaults.data(forKey: key),
              let s = try? JSONDecoder().decode(SharedBreakState.self, from: data) else { return SharedBreakState() }
        return s
    }

    public static func save(_ s: SharedBreakState, to defaults: UserDefaults = .standard) {
        if let data = try? JSONEncoder().encode(s) { defaults.set(data, forKey: key) }
    }
}
