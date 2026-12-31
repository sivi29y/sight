import AppKit
import Combine
import ServiceManagement
import SightCore

/// Owns the break clock, feeds it system signals every few seconds, and drives the overlay.
@MainActor
final class AppModel: ObservableObject {
    static let shared = AppModel()

    @Published private(set) var clock: BreakClock
    @Published private(set) var inCall = false
    /// Why breaks are off right now ("Logic Pro is open", "YouTube is playing").
    @Published private(set) var pauseReason: String?
    @Published var settings: SightSettings {
        didSet {
            guard settings != oldValue else { return }
            clock.update(settings: settings)
            SettingsStore.save(settings)
        }
    }

    private let overlay = OverlayController()
    private var timer: Timer?
    private var lastTick = Date()
    private var awaySince: Date?
    private let tickInterval: TimeInterval = 5
    /// Last time "you're at the Mac" went to iCloud (at most once a minute).
    private var lastPublished = Date.distantPast
    private var cloudToken: NSObjectProtocol?

    private init() {
        let s = SettingsStore.load()
        settings = s
        clock = BreakClock(settings: s)
    }

    func start() {
        observeAwayNotifications()
        cloudToken = CloudBreakState.observe { Task { @MainActor in AppModel.shared.followCloud() } }
        followCloud()
        lastTick = Date()
        timer = Timer.scheduledTimer(withTimeInterval: tickInterval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        timer?.tolerance = 1
        RunLoop.main.add(timer!, forMode: .common)
        LaunchAtLogin.registerOnFirstRun()
    }

    /// A break taken on the iPhone or Watch restarts the Mac's count too.
    private func followCloud() {
        guard let last = CloudBreakState.read()?.lastBreak else { return }
        clock.recordBreak(at: last, now: Date())
    }

    // MARK: Tick

    private func tick() {
        let now = Date()
        let elapsed = now.timeIntervalSince(lastTick)
        lastTick = now

        var rest = SystemSignals.secondsSinceLastInput()
        if let awaySince { rest = max(rest, now.timeIntervalSince(awaySince)) }

        let keptAwake = SystemSignals.displayKeptAwake()
        let cameraOn = SystemSignals.cameraInUse()
        let micOn = SystemSignals.microphoneInUse()
        let call = cameraOn || micOn
        let fullscreenVideo = keptAwake && SystemSignals.frontmostAppIsFullscreen()
        inCall = call

        var reason: String?
        if let app = PauseDetectors.openPauseApp(settings: settings) {
            reason = "\(app) is open"
        } else if settings.pauseForCalls, let service = PauseDetectors.liveCall(cameraOn: cameraOn, micOn: micOn) {
            reason = "you're in a \(service) call"
        } else if settings.pauseForYouTube && keptAwake && !call && PauseDetectors.youTubePlaying() {
            // Not during a call: a call keeps the screen awake too, and an open
            // YouTube tab in the same browser mustn't be taken for playback.
            reason = "YouTube is playing"
        }
        if reason != pauseReason { pauseReason = reason }

        let sample = ActivitySample(
            restSeconds: rest,
            displayKeptAwake: keptAwake && awaySince == nil,
            mustWait: call || fullscreenVideo,
            withinWorkHours: settings.workHours.contains(now),
            suppressed: reason != nil,
            isAway: awaySince != nil)
        let events = clock.tick(now: now, elapsed: elapsed, sample: sample)
        if UserDefaults.standard.bool(forKey: "debugLog") {
            // Enable with: defaults write com.tripletwenty.sight.mac debugLog -bool true
            NSLog("Sight tick away=%d rest=%.0f keptAwake=%d call=%d fsVideo=%d paused=%@ active=%.0f/%.0f phase=%@ events=%@",
                  awaySince != nil, rest, keptAwake, call, fullscreenVideo, reason ?? "-", clock.activeSeconds, clock.targetSeconds,
                  String(describing: clock.phase), String(describing: events))
        }
        // Also retry a due break that isn't on screen yet (it couldn't show on an earlier tick).
        if events.contains(.breakDue) || (clock.phase == .due && !overlay.isShowing) { showBreak() }
        if events.contains(.restedNaturally) { CloudBreakState.publish(SharedBreakState(lastBreak: now)) }

        // Tell the iPhone and Watch (through iCloud) that you're here, so they stay quiet.
        let atMac = awaySince == nil && rest < Double(settings.breakSeconds)
            && [.counting, .waiting, .due, .suppressed].contains(clock.phase)
        if atMac && now.timeIntervalSince(lastPublished) >= 60 {
            lastPublished = now
            CloudBreakState.publish(SharedBreakState(macActiveAt: now))
        }
    }

    // MARK: Break

    private func showBreak() {
        guard !overlay.isShowing, awaySince == nil else { return }
        clock.startBreak(now: Date())
        overlay.show(
            seconds: settings.breakSeconds,
            onFinish: { [weak self] in
                guard let self else { return }
                self.clock.finishBreak(now: Date())
                CloudBreakState.publish(SharedBreakState(lastBreak: Date()))
                if self.settings.soundEnabled { NSSound(named: "Glass")?.play() }
            },
            onSkip: { [weak self] in
                self?.clock.skipBreak()
            },
            onRestart: { [weak self] in
                self?.clock.skipBreak()   // ends the break, so the restart applies
                self?.restartTimer()
            })
    }

    // MARK: Menu actions

    func breakNow() {
        guard !clock.isOnBreak else { return }
        if clock.isPaused { clock.resume(now: Date()) }
        showBreak()
    }

    func pause(for seconds: TimeInterval) { clock.pause(until: Date().addingTimeInterval(seconds)) }

    func pauseUntilTomorrow() {
        let cal = Calendar.current
        let tomorrow = cal.startOfDay(for: cal.date(byAdding: .day, value: 1, to: Date())!)
        clock.pause(until: tomorrow)
    }

    func resume() { clock.resume(now: Date()) }

    /// "I already looked away": start the count again from the full interval.
    func restartTimer() {
        guard !clock.isPaused, !clock.isOnBreak else { return }
        let now = Date()
        clock.restart(now: now)
        lastTick = now   // don't count the seconds before the click
        CloudBreakState.publish(SharedBreakState(lastBreak: now))
    }

    func setSkipNext(_ value: Bool) { clock.setSkipNext(value) }

    // MARK: Lock and sleep count as looking away

    private func observeAwayNotifications() {
        let ws = NSWorkspace.shared.notificationCenter
        let dnc = DistributedNotificationCenter.default()
        for name in [NSWorkspace.willSleepNotification, NSWorkspace.screensDidSleepNotification, NSWorkspace.sessionDidResignActiveNotification] {
            ws.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.wentAway() }
            }
        }
        for name in [NSWorkspace.didWakeNotification, NSWorkspace.screensDidWakeNotification, NSWorkspace.sessionDidBecomeActiveNotification] {
            ws.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.cameBack() }
            }
        }
        dnc.addObserver(forName: .init("com.apple.screenIsLocked"), object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.wentAway() }
        }
        dnc.addObserver(forName: .init("com.apple.screenIsUnlocked"), object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.cameBack() }
        }
        // Debug only: lets scripts trigger a break while debugLog is on.
        dnc.addObserver(forName: .init("com.tripletwenty.sight.debugBreakNow"), object: nil, queue: .main) { [weak self] _ in
            guard UserDefaults.standard.bool(forKey: "debugLog") else { return }
            MainActor.assumeIsolated { self?.breakNow() }
        }
    }

    private func wentAway() {
        if awaySince == nil { awaySince = Date() }
    }

    private func cameBack() {
        guard let since = awaySince else { return }
        awaySince = nil
        clock.noteAway(seconds: Date().timeIntervalSince(since), now: Date())
        lastTick = Date()   // don't count the time away as active
    }

    // MARK: Display text

    var menuBarTitle: String {
        switch clock.phase {
        case .paused, .suppressed: return "paused"
        case .offHours: return "off"
        case .onBreak, .due: return "now"
        case .waiting: return "wait"
        case .counting:
            let minutes = Int(ceil(clock.remainingSeconds / 60))
            return minutes <= 1 && clock.remainingSeconds < 60 ? "<1m" : "\(minutes)m"
        }
    }

    var statusLine: String {
        switch clock.phase {
        case .paused(let until):
            return "Paused until \(until.formatted(date: Calendar.current.isDateInToday(until) ? .omitted : .abbreviated, time: .shortened))"
        case .offHours: return "Outside work hours"
        case .suppressed: return "No breaks while \(pauseReason ?? "an editor is open")"
        case .onBreak, .due: return "Break time"
        case .waiting: return inCall ? "Break waiting for your call to end" : "Break waiting for the video to end"
        case .counting:
            let minutes = Int(ceil(clock.remainingSeconds / 60))
            return "Next break after \(minutes) min of screen time"
        }
    }

    var lastBreakLine: String? {
        guard let last = clock.lastBreak else { return nil }
        return "Last break \(last.formatted(date: .omitted, time: .shortened))"
    }
}

enum LaunchAtLogin {
    static var isEnabled: Bool { SMAppService.mainApp.status == .enabled }

    static func set(_ enabled: Bool) {
        do {
            if enabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            NSLog("Sight: launch at login change failed: \(error)")
        }
    }

    /// Turn it on the first time Sight runs from an Applications folder.
    static func registerOnFirstRun() {
        let key = "launchAtLogin.asked"
        guard !UserDefaults.standard.bool(forKey: key) else { return }
        let path = Bundle.main.bundlePath
        guard path.hasPrefix("/Applications/") || path.hasPrefix(NSHomeDirectory() + "/Applications/") else { return }
        UserDefaults.standard.set(true, forKey: key)
        set(true)
    }
}
