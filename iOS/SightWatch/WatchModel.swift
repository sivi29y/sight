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
        center.removeAllDeliveredNotifications()
        let now = Date()
        let plan = state.running
            ? ReminderPlanner.plan(settings: state.settings, anchor: state.anchor, now: now, quietUntil: state.quietUntil) : []
        nextBreak = plan.first(where: { $0.kind == .lookAway })?.date
        WatchSide.scheduleRefresh()
        guard alertsHere, state.running else {
            center.removeAllPendingNotificationRequests()
            scheduleKey = nil
            return
        }
        if !state.settings.workHours.enabled {
            await scheduleRepeatingAlert(now: now)
            return
        }

        // With work hours, alerts must skip the evenings, so each is booked on its own
        // (and, unlike the repeating alert, they can pile up).
        center.removeAllPendingNotificationRequests()
        scheduleKey = nil
        for r in plan {
            let trigger = UNCalendarNotificationTrigger(
                dateMatching: Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: r.date),
                repeats: false)
            let id = "sight.\(r.kind.rawValue).\(Int(r.cycleStart.timeIntervalSince1970))"
            try? await center.add(UNNotificationRequest(identifier: id, content: content(for: r.kind), trigger: trigger))
        }
    }

    /// The one alert that repeats every cycle; each time it fires it replaces the
    /// last one, so only the latest is ever showing.
    static let repeatingID = "sight.alert"

    /// What the repeating alert was set up for; re-added only when this changes.
    private var scheduleKey: String? {
        get { UserDefaults.standard.string(forKey: "scheduleKey") }
        set { UserDefaults.standard.set(newValue, forKey: "scheduleKey") }
    }
    private var repeatStart: Date? {
        get { UserDefaults.standard.object(forKey: "repeatStart") as? Date }
        set { UserDefaults.standard.set(newValue, forKey: "repeatStart") }
    }

    /// One "Look away" alert every interval + break, starting one cycle from now
    /// (the same as on the iPhone).
    private func scheduleRepeatingAlert(now: Date) async {
        let s = state.settings
        let cycle = TimeInterval(s.intervalSeconds + s.breakSeconds)
        let key = "\(s.intervalSeconds)|\(s.breakSeconds)|\(Int(state.anchor.timeIntervalSince1970))"
        let requests = await center.pendingNotificationRequests()
        let others = requests.map(\.identifier).filter { $0 != Self.repeatingID }
        if !others.isEmpty { center.removePendingNotificationRequests(withIdentifiers: others) }
        let have = requests.contains { $0.identifier == Self.repeatingID }
        // While you're at the Mac, restart the cycle on every check, so the first
        // alert stays a full cycle after you were last seen there.
        let quiet = state.quietUntil.map { $0 > now } ?? false
        if !have || key != scheduleKey || quiet || repeatStart == nil {
            let request = UNNotificationRequest(
                identifier: Self.repeatingID, content: content(for: .lookAway),
                trigger: UNTimeIntervalNotificationTrigger(timeInterval: cycle, repeats: true))
            do {
                try await center.add(request)
                scheduleKey = key
                repeatStart = now
            } catch { NSLog("Sight: scheduling failed: \(error)") }
        }
        let start = repeatStart ?? now
        nextBreak = ReminderPlanner.plan(settings: s, anchor: start.addingTimeInterval(TimeInterval(s.breakSeconds)), now: now)
            .first(where: { $0.kind == .lookAway })?.date
    }

    private func content(for kind: PlannedReminder.Kind) -> UNNotificationContent {
        let c = UNMutableNotificationContent()
        switch kind {
        case .lookAway:
            c.title = "Look about 6 m away"
            c.body = "For \(state.settings.breakSeconds) seconds."
        case .breakOver:
            c.title = "Break over"
            c.body = "Next one in \(state.settings.intervalSeconds / 60) minutes."
        }
        c.sound = alertSound
        c.threadIdentifier = "sight.breaks"
        c.userInfo = ["kind": kind.rawValue]
        return c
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
