import Foundation
import SightCore
import UserNotifications

/// Runs the iPhone's fixed-clock reminders: plans them ahead as local
/// notifications (so they fire with the app closed) and shows the in-app
/// overlay when a break comes while Sight is open.
@MainActor
final class PhoneModel: ObservableObject {
    static let shared = PhoneModel()

    @Published var settings: SightSettings {
        didSet {
            guard settings != oldValue else { return }
            SettingsStore.save(settings)
            Task { await reschedule() }
        }
    }
    @Published private(set) var isRunning: Bool
    @Published private(set) var pending: [PlannedReminder] = []
    @Published private(set) var authorization: UNAuthorizationStatus = .notDetermined
    /// Non-nil while the in-app break overlay is showing.
    @Published private(set) var overlayEndsAt: Date?

    private var anchor: Date
    private var shared: SharedBreakState
    private let center = UNUserNotificationCenter.current()
    private let defaults = UserDefaults.standard

    private init() {
        settings = SettingsStore.load()
        isRunning = defaults.bool(forKey: "running")
        anchor = defaults.object(forKey: "anchor") as? Date ?? Date()
        shared = BreakStateStore.load()
    }

    var nextBreak: Date? { pending.first(where: { $0.kind == .lookAway })?.date }

    // MARK: Start and stop

    func start() async {
        do {
            _ = try await center.requestAuthorization(options: [.alert, .sound, .badge])
        } catch {
            NSLog("Sight: notification permission request failed: \(error)")
        }
        await refreshAuthorization()
        setRunning(true, anchor: Date())
        await reschedule()
    }

    func stop() {
        setRunning(false, anchor: anchor)
        overlayEndsAt = nil
        center.removeAllPendingNotificationRequests()
        center.removeAllDeliveredNotifications()
        pending = []
    }

    /// The user says they just looked away: start a fresh 20 minutes from now.
    func tookBreakNow() async {
        let now = Date()
        shared.lastBreak = now
        BreakStateStore.save(shared)
        setRunning(isRunning, anchor: now)
        await reschedule()
    }

    private func setRunning(_ running: Bool, anchor: Date) {
        isRunning = running
        self.anchor = anchor
        defaults.set(running, forKey: "running")
        defaults.set(anchor, forKey: "anchor")
    }

    // MARK: Scheduling

    /// Replan the next ~10 hours. Called on start, on settings changes, when the
    /// app opens and when iOS gives it background time.
    func reschedule() async {
        await refreshAuthorization()
        center.removeAllPendingNotificationRequests()
        // Old alerts are no use once they're past: clear them so they don't pile up.
        // (iOS gives a closed app no chance to do this when a new one arrives, so it
        // happens whenever Sight opens or gets background time.)
        center.removeAllDeliveredNotifications()
        guard isRunning else { pending = []; return }

        let now = Date()
        let effectiveAnchor = max(anchor, shared.lastBreak ?? .distantPast)
        let quietUntil = shared.macIsActive(at: now)
            ? shared.macActiveAt?.addingTimeInterval(SharedBreakState.macActiveWindow) : nil
        let plan = ReminderPlanner.plan(settings: settings, anchor: effectiveAnchor, now: now, quietUntil: quietUntil)

        for reminder in plan {
            let request = UNNotificationRequest(
                identifier: Self.identifier(for: reminder),
                content: content(for: reminder),
                trigger: UNCalendarNotificationTrigger(
                    dateMatching: Calendar.current.dateComponents(
                        [.year, .month, .day, .hour, .minute, .second], from: reminder.date),
                    repeats: false))
            do { try await center.add(request) } catch { NSLog("Sight: scheduling failed: \(error)") }
        }
        pending = plan
        showOverlayIfMidBreak(now: now)
    }

    static func identifier(for r: PlannedReminder) -> String {
        "sight.\(r.kind.rawValue).\(Int(r.cycleStart.timeIntervalSince1970))"
    }

    private func content(for r: PlannedReminder) -> UNNotificationContent {
        let c = UNMutableNotificationContent()
        switch r.kind {
        case .lookAway:
            c.title = "Look about 6 m away"
            c.body = "For \(settings.breakSeconds) seconds. Let your eyes rest on something far off."
            c.sound = .default
        case .breakOver:
            c.title = "Break over"
            c.body = "Next one in \(settings.intervalSeconds / 60) minutes."
            c.sound = settings.soundEnabled ? .default : nil
        }
        c.threadIdentifier = "sight.breaks"
        c.userInfo = ["kind": r.kind.rawValue, "date": r.date.timeIntervalSince1970]
        c.interruptionLevel = .active
        return c
    }

    private func refreshAuthorization() async {
        authorization = await center.notificationSettings().authorizationStatus
    }

    // MARK: In-app overlay

    /// A look-away alert arrived (or was tapped) while Sight is open.
    func lookAwayArrived(at date: Date) {
        let ends = date.addingTimeInterval(TimeInterval(settings.breakSeconds))
        if ends > Date() { overlayEndsAt = ends }
    }

    /// Opening the app in the middle of a break shows the rest of it.
    private func showOverlayIfMidBreak(now: Date) {
        guard overlayEndsAt == nil else { return }
        // `pending` only holds future alerts: a break-over with no look-away before it is mid-break.
        if let first = pending.first, first.kind == .breakOver {
            overlayEndsAt = first.date
        }
    }

    func overlayFinished() {
        guard let ends = overlayEndsAt else { return }
        overlayEndsAt = nil
        shared.lastBreak = ends
        BreakStateStore.save(shared)
    }

    func overlaySkipped() {
        guard let ends = overlayEndsAt else { return }
        overlayEndsAt = nil
        // Drop this cycle's "break over" alert; the schedule otherwise stays as planned.
        if let r = pending.first(where: { $0.kind == .breakOver && abs($0.date.timeIntervalSince(ends)) < 1 }) {
            center.removePendingNotificationRequests(withIdentifiers: [Self.identifier(for: r)])
        }
    }
}
