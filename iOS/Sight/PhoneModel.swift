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
            if !applyingRemote { changed() }
            Task { await reschedule() }
        }
    }
    @Published private(set) var isRunning: Bool
    /// Where the alerts come from: this iPhone, or the Apple Watch alone.
    @Published var alertDevice: AlertDevice {
        didSet {
            guard alertDevice != oldValue else { return }
            if !applyingRemote { changed() }
            Task { await reschedule() }
        }
    }
    /// A paired Apple Watch with Sight installed.
    @Published private(set) var watchAvailable = false
    @Published private(set) var pending: [PlannedReminder] = []
    @Published private(set) var authorization: UNAuthorizationStatus = .notDetermined
    /// Non-nil while the in-app break overlay is showing.
    @Published private(set) var overlayEndsAt: Date?

    private var anchor: Date
    private var changedAt: Date
    /// True while applying the Watch's copy, so it isn't sent straight back.
    private var applyingRemote = false
    private var shared: SharedBreakState
    private let center = UNUserNotificationCenter.current()
    private let defaults = UserDefaults.standard

    private init() {
        settings = SettingsStore.load()
        isRunning = defaults.bool(forKey: "running")
        anchor = defaults.object(forKey: "anchor") as? Date ?? Date()
        let saved = ReminderState.load()
        alertDevice = saved?.device ?? .iPhone
        changedAt = saved?.changedAt ?? .distantPast
        shared = BreakStateStore.load()
    }

    // MARK: Apple Watch

    /// What this iPhone shares with the Watch.
    var state: ReminderState {
        var s = ReminderState(running: isRunning, anchor: max(anchor, shared.lastBreak ?? .distantPast),
                              device: alertDevice, settings: settings, changedAt: changedAt)
        s.quietUntil = quietUntil
        return s
    }

    /// From iCloud: you were at the Mac recently, so the Mac does the reminding until then.
    private(set) var quietUntil: Date?
    private var cloudToken: NSObjectProtocol?

    /// Follow the Mac's activity and breaks through iCloud.
    func watchCloud() {
        cloudToken = CloudBreakState.observe { Task { @MainActor in await PhoneModel.shared.reschedule() } }
    }

    /// A change made here: stamp it, save it and send it to the Watch.
    private func changed() {
        changedAt = Date()
        state.save()
        WatchLink.shared.send(state)
    }

    /// The Watch sent its copy (Start or Stop there, a break taken, a setting changed).
    func received(_ remote: ReminderState) {
        guard remote.changedAt > changedAt else { return }
        applyingRemote = true
        defer { applyingRemote = false }
        changedAt = remote.changedAt
        // Running before and after with a later start: a break taken on the Watch (not Start).
        if isRunning, remote.running, remote.anchor > max(anchor, shared.lastBreak ?? .distantPast) {
            breakTaken(at: remote.anchor)
        }
        isRunning = remote.running
        anchor = remote.anchor
        defaults.set(isRunning, forKey: "running")
        defaults.set(anchor, forKey: "anchor")
        if alertDevice != remote.device { alertDevice = remote.device }
        if settings != remote.settings { settings = remote.settings }
        state.save()
        Task { await reschedule() }
    }

    func watchAvailabilityChanged(_ available: Bool) {
        guard watchAvailable != available else { return }
        watchAvailable = available
        Task { await reschedule() }
    }

    var nextBreak: Date? { pending.first(where: { $0.kind == .lookAway })?.date }

    // MARK: Start and stop

    func start(askPermission: Bool = true) async {
        if askPermission {
            do {
                _ = try await center.requestAuthorization(options: [.alert, .sound, .badge])
            } catch {
                NSLog("Sight: notification permission request failed: \(error)")
            }
        }
        await refreshAuthorization()
        setRunning(true, anchor: Date())
        changed()
        await reschedule()
    }

    func stop() {
        setRunning(false, anchor: anchor)
        changed()
        overlayEndsAt = nil
        center.removeAllPendingNotificationRequests()
        center.removeAllDeliveredNotifications()
        scheduleKey = nil
        pending = []
    }

    /// The user says they just looked away: start a fresh 20 minutes from now.
    func tookBreakNow() async {
        let now = Date()
        breakTaken(at: now)
        setRunning(isRunning, anchor: now)
        changed()
        await reschedule()
    }

    /// Remember a break and tell the Mac through iCloud, so its count restarts too.
    private func breakTaken(at date: Date) {
        shared = shared.merged(with: SharedBreakState(lastBreak: date))
        BreakStateStore.save(shared)
        CloudBreakState.publish(SharedBreakState(lastBreak: date))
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
        #if DEBUG
        let args = ProcessInfo.processInfo.arguments
        if args.contains("-testRepeat") || args.contains("-countDelivered") { return }
        #endif
        await refreshAuthorization()
        // Old alerts are no use once they're past: clear them so they don't pile up.
        // (iOS gives a closed app no chance to do this when a new one arrives, so it
        // happens whenever Sight opens or gets background time.)
        center.removeAllDeliveredNotifications()
        guard isRunning else {
            center.removeAllPendingNotificationRequests()
            scheduleKey = nil
            pending = []
            return
        }

        let now = Date()
        if let cloud = CloudBreakState.read() {
            shared = shared.merged(with: cloud)
            BreakStateStore.save(shared)
        }
        let effectiveAnchor = max(anchor, shared.lastBreak ?? .distantPast)
        let quiet = shared.quietUntil(interval: settings.intervalSeconds, now: now)
        if quiet != quietUntil {
            quietUntil = quiet
            WatchLink.shared.send(state)   // the Watch stays quiet too
        }
        let plan = ReminderPlanner.plan(settings: settings, anchor: effectiveAnchor, now: now, quietUntil: quiet)
        pending = plan
        // With "Apple Watch" chosen, the Watch alerts and this iPhone stays quiet.
        guard state.alertsHere(on: .iPhone, watchAvailable: watchAvailable) else {
            center.removeAllPendingNotificationRequests()
            scheduleKey = nil
            return
        }
        if !settings.workHours.enabled {
            await scheduleRepeatingAlert(anchor: effectiveAnchor, quiet: quiet, now: now)
            showOverlayIfMidBreak(now: now)
            return
        }

        // With work hours, alerts must skip the evenings, so each is booked on its own
        // (and, unlike the repeating alert, they can pile up while the phone isn't opened).
        center.removeAllPendingNotificationRequests()
        scheduleKey = nil
        #if DEBUG
        await addTestAlert()
        #endif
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
        showOverlayIfMidBreak(now: now)
    }

    /// The one alert that repeats every cycle. Each time it fires it replaces the
    /// last one in Notification Center, so only the latest is ever showing.
    static let repeatingID = "sight.alert"

    /// What the repeating alert was set up for; it's re-added only when this changes,
    /// so background refreshes don't keep pushing it later.
    private var scheduleKey: String? {
        get { defaults.string(forKey: "scheduleKey") }
        set { defaults.set(newValue, forKey: "scheduleKey") }
    }
    private var repeatStart: Date? {
        get { defaults.object(forKey: "repeatStart") as? Date }
        set { defaults.set(newValue, forKey: "repeatStart") }
    }

    /// One "Look away" alert every interval + break, starting one cycle from now.
    /// iOS can't start a repeating alert later than one cycle, so the cycle restarts
    /// whenever the schedule changes (Start, a break, settings, the Mac in use).
    private func scheduleRepeatingAlert(anchor: Date, quiet: Date?, now: Date) async {
        let cycle = TimeInterval(settings.intervalSeconds + settings.breakSeconds)
        let setup = "\(settings.intervalSeconds)|\(settings.breakSeconds)|\(settings.soundEnabled)|"
        let key = setup + "\(Int(anchor.timeIntervalSince1970))"
        let requests = await center.pendingNotificationRequests()
        let others = requests.map(\.identifier).filter { $0 != Self.repeatingID && $0 != "sight.test" }
        if !others.isEmpty { center.removePendingNotificationRequests(withIdentifiers: others) }   // from older versions
        let have = requests.contains { $0.identifier == Self.repeatingID }

        // A break taken when this alert asked for it: the next one is already on time.
        if have, quiet == nil, key != scheduleKey, scheduleKey?.hasPrefix(setup) == true, let start = repeatStart,
           ReminderPlanner.repeatingAlertIsOnTime(repeatStart: start, cycle: cycle,
                                                  interval: TimeInterval(settings.intervalSeconds), anchor: anchor) {
            scheduleKey = key
        }

        // While you're at the Mac (quiet), restart the cycle on every check, so the
        // first iPhone alert stays a full cycle after you were last seen there.
        if !have || key != scheduleKey || quiet != nil || repeatStart == nil {
            let request = UNNotificationRequest(
                identifier: Self.repeatingID,
                content: content(for: PlannedReminder(kind: .lookAway, date: now, cycleStart: now)),
                trigger: UNTimeIntervalNotificationTrigger(timeInterval: cycle, repeats: true))
            do {
                try await center.add(request)
                scheduleKey = key
                repeatStart = now
            } catch { NSLog("Sight: scheduling failed: \(error)") }
        }
        #if DEBUG
        await addTestAlert()
        #endif
        // What the app shows: the same times the alert fires at.
        let start = repeatStart ?? now
        pending = ReminderPlanner.plan(settings: settings, anchor: start.addingTimeInterval(TimeInterval(settings.breakSeconds)), now: now)
    }

    static func identifier(for r: PlannedReminder) -> String {
        "sight.\(r.kind.rawValue).\(Int(r.cycleStart.timeIntervalSince1970))"
    }

    /// Sound on: sound and vibration. Sound off: a silent sound, so it still vibrates or taps.
    private var alertSound: UNNotificationSound {
        settings.soundEnabled ? .default : UNNotificationSound(named: UNNotificationSoundName("silence.caf"))
    }

    #if DEBUG
    /// -testAlert: one real "Look away" alert, with the current Sound setting, shortly after launch.
    private var testAlertAt: Date?

    func scheduleTestAlert(in seconds: TimeInterval) async {
        _ = try? await center.requestAuthorization(options: [.alert, .sound, .badge])
        testAlertAt = Date().addingTimeInterval(seconds)
        await addTestAlert()
    }

    /// Re-added on every reschedule, which clears pending alerts.
    private func addTestAlert() async {
        guard let at = testAlertAt, at.timeIntervalSinceNow > 1 else { return }
        let r = PlannedReminder(kind: .lookAway, date: at, cycleStart: at)
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: at.timeIntervalSinceNow, repeats: false)
        try? await center.add(UNNotificationRequest(identifier: "sight.test", content: content(for: r), trigger: trigger))
    }
    #endif

    private func content(for r: PlannedReminder) -> UNNotificationContent {
        let c = UNMutableNotificationContent()
        switch r.kind {
        case .lookAway:
            c.title = "Look about 6 m away"
            c.body = "For \(settings.breakSeconds) seconds. Let your eyes rest on something far off."
            c.sound = alertSound
        case .breakOver:
            c.title = "Break over"
            c.body = "Next one in \(settings.intervalSeconds / 60) minutes."
            c.sound = alertSound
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
        breakTaken(at: ends)
        changed()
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
