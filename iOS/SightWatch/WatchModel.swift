import Foundation
import SightCore
import UserNotifications
import WatchConnectivity
import WatchKit

/// The Watch's side: keeps the same schedule as the iPhone and, when "Apple Watch"
/// is chosen there, gives the alerts itself (a tap on the wrist; the full alert
/// shows when you raise your wrist).
@MainActor
final class WatchModel: ObservableObject {
    static let shared = WatchModel()

    @Published private(set) var state: ReminderState
    @Published private(set) var nextBreak: Date?
    /// Non-nil while the break countdown is showing.
    @Published private(set) var overlayEndsAt: Date?

    private let center = UNUserNotificationCenter.current()

    private init() {
        state = ReminderState.load() ?? ReminderState()
    }

    var alertsHere: Bool { state.alertsHere(on: .watch, watchAvailable: true) }

    // MARK: Changes

    /// The iPhone sent its copy.
    func received(_ remote: ReminderState) {
        guard remote.changedAt > state.changedAt else {
            // Same settings, but the Mac quiet time from iCloud moved.
            if remote.quietUntil != state.quietUntil {
                state.quietUntil = remote.quietUntil
                state.save()
                Task { await reschedule() }
            }
            return
        }
        state = remote
        state.save()
        Task { await reschedule() }
    }

    func start() async {
        _ = try? await center.requestAuthorization(options: [.alert, .sound])
        update { $0.running = true; $0.anchor = Date() }
    }

    func stop() {
        overlayEndsAt = nil
        update { $0.running = false }
    }

    func tookBreakNow() {
        update { $0.anchor = Date() }
    }

    func setDevice(_ device: AlertDevice) {
        if device == .watch { Task { _ = try? await center.requestAuthorization(options: [.alert, .sound]) } }
        update { $0.device = device }
    }

    private func update(_ change: (inout ReminderState) -> Void) {
        change(&state)
        state.changedAt = Date()
        state.save()
        WatchSide.shared.send(state)
        Task { await reschedule() }
    }

    // MARK: Scheduling

    func reschedule() async {
        center.removeAllPendingNotificationRequests()
        center.removeAllDeliveredNotifications()
        let now = Date()
        let plan = state.running
            ? ReminderPlanner.plan(settings: state.settings, anchor: state.anchor, now: now, quietUntil: state.quietUntil) : []
        nextBreak = plan.first(where: { $0.kind == .lookAway })?.date
        WatchSide.scheduleRefresh()
        guard alertsHere else { return }

        for r in plan {
            let c = UNMutableNotificationContent()
            switch r.kind {
            case .lookAway:
                c.title = "Look about 6 m away"
                c.body = "For \(state.settings.breakSeconds) seconds."
                c.sound = alertSound
            case .breakOver:
                c.title = "Break over"
                c.body = "Next one in \(state.settings.intervalSeconds / 60) minutes."
                c.sound = alertSound
            }
            c.threadIdentifier = "sight.breaks"
            c.userInfo = ["kind": r.kind.rawValue]
            let trigger = UNCalendarNotificationTrigger(
                dateMatching: Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: r.date),
                repeats: false)
            let id = "sight.\(r.kind.rawValue).\(Int(r.cycleStart.timeIntervalSince1970))"
            try? await center.add(UNNotificationRequest(identifier: id, content: c, trigger: trigger))
        }
    }

    /// watchOS has no custom notification sounds, so every alert keeps the default
    /// sound and tap; the Watch's Silent Mode turns it into a tap only.
    private var alertSound: UNNotificationSound { .default }

    // MARK: Countdown on the Watch

    func lookAwayArrived(at date: Date) {
        let ends = date.addingTimeInterval(TimeInterval(state.settings.breakSeconds))
        guard ends > Date() else { return }
        overlayEndsAt = ends
        WKInterfaceDevice.current().play(.notification)
    }

    func overlayFinished() {
        guard overlayEndsAt != nil else { return }
        overlayEndsAt = nil
        WKInterfaceDevice.current().play(.success)
    }

    func overlaySkipped() {
        overlayEndsAt = nil
    }
}

/// The Watch end of the direct link to the iPhone, plus background refresh.
final class WatchSide: NSObject, WCSessionDelegate {
    static let shared = WatchSide()

    func activate() {
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    func send(_ state: ReminderState) {
        let session = WCSession.default
        guard session.activationState == .activated else { return }
        try? session.updateApplicationContext(state.message)
    }

    /// Ask watchOS to wake Sight about every hour to keep 10 hours of alerts planned.
    static func scheduleRefresh() {
        WKApplication.shared().scheduleBackgroundRefresh(withPreferredDate: Date().addingTimeInterval(60 * 60), userInfo: nil) { _ in }
    }

    private func receive(_ message: [String: Any]) {
        guard let remote = ReminderState(message: message) else { return }
        Task { @MainActor in WatchModel.shared.received(remote) }
    }

    func session(_ session: WCSession, activationDidCompleteWith state: WCSessionActivationState, error: Error?) {
        receive(session.receivedApplicationContext)
    }
    func session(_ session: WCSession, didReceiveApplicationContext context: [String: Any]) { receive(context) }
    func session(_ session: WCSession, didReceiveUserInfo userInfo: [String: Any] = [:]) { receive(userInfo) }
}
