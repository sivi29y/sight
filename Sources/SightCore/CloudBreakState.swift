import Foundation

/// The Mac → iPhone link through iCloud's key-value store: a few hundred bytes,
/// which Apple doesn't count against your iCloud storage. It only syncs for apps
/// signed with a developer team that has iCloud set up; otherwise reads return
/// nothing and writes stay on this device, and Sight works as before.
public enum CloudBreakState {
    static let key = "sharedBreakState.v1"

    private static var store: NSUbiquitousKeyValueStore { .default }

    /// The state from iCloud, if any.
    public static func read() -> SharedBreakState? {
        guard let data = store.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(SharedBreakState.self, from: data)
    }

    /// Merge this device's news into iCloud's copy (newer value of each field wins).
    public static func publish(_ state: SharedBreakState) {
        let merged = (read() ?? SharedBreakState()).merged(with: state)
        guard let data = try? JSONEncoder().encode(merged) else { return }
        store.set(data, forKey: key)
        store.synchronize()
    }

    /// Calls `handler` when another device changes the state. Keep the returned token.
    public static func observe(_ handler: @escaping @Sendable () -> Void) -> NSObjectProtocol {
        let token = NotificationCenter.default.addObserver(
            forName: NSUbiquitousKeyValueStore.didChangeExternallyNotification, object: store, queue: .main
        ) { _ in handler() }
        store.synchronize()
        return token
    }
}
