import BackgroundTasks
import SwiftUI
import UserNotifications

@main
struct SightPhoneApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @Environment(\.scenePhase) private var scenePhase
    @ObservedObject private var model = PhoneModel.shared

    var body: some Scene {
        WindowGroup {
            ContentView(model: model)
                .task { await debugLaunchActions() }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await model.reschedule() } }   // top up on every open
            if phase == .background { AppDelegate.scheduleRefresh() }
        }
    }
}

extension SightPhoneApp {
    /// Debug builds only: launch arguments for trying Sight in the simulator.
    ///   -demoStart    start reminders right away
    ///   -demoOverlay  show the break overlay now
    ///   -demoWatch    remind on the Apple Watch
    ///   -noPrompt     with -demoStart: don't ask for notification permission
    ///   -testAlert    one real break alert 90 seconds after launch
    @MainActor
    private func debugLaunchActions() async {
        #if DEBUG
        let args = ProcessInfo.processInfo.arguments
        if args.contains("-demoWatch") { model.alertDevice = .watch }
        if args.contains("-demoStart") && !model.isRunning { await model.start(askPermission: !args.contains("-noPrompt")) }
        if args.contains("-demoOverlay") { model.lookAwayArrived(at: Date()) }
        if args.contains("-testAlert") { await model.scheduleTestAlert(in: 90) }
        #endif
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    static let refreshTaskID = "com.tripletwenty.sight.ios.refresh"

    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-countDelivered") {
            let done = DispatchSemaphore(value: 0)
            UNUserNotificationCenter.current().getDeliveredNotifications { list in
                print("Sight delivered: \(list.count) \(list.map(\.request.identifier))")
                UNUserNotificationCenter.current().getPendingNotificationRequests { p in
                    print("Sight pending: \(p.map { "\($0.identifier) repeats=\($0.trigger?.repeats ?? false) next=\(String(describing: ($0.trigger as? UNTimeIntervalNotificationTrigger)?.nextTriggerDate()))" })")
                    done.signal()
                }
            }
            done.wait()
        }
        if ProcessInfo.processInfo.arguments.contains("-testRepeat") {
            Task {
                let c = UNUserNotificationCenter.current()
                _ = try? await c.requestAuthorization(options: [.provisional, .alert, .sound])
                let content = UNMutableNotificationContent()
                content.title = "Repeat test"
                try? await c.add(UNNotificationRequest(identifier: "sight.repeatTest", content: content,
                    trigger: UNTimeIntervalNotificationTrigger(timeInterval: 60, repeats: true)))
                print("Sight repeat test added")
            }
        }
        #endif
        WatchLink.shared.activate()
        MainActor.assumeIsolated { PhoneModel.shared.watchCloud() }
        BGTaskScheduler.shared.register(forTaskWithIdentifier: Self.refreshTaskID, using: nil) { task in
            Self.scheduleRefresh()
            let work = Task { @MainActor in
                await PhoneModel.shared.reschedule()
                task.setTaskCompleted(success: true)
            }
            task.expirationHandler = { work.cancel() }
        }
        return true
    }

    /// Ask iOS for background time to follow the Mac and top up the schedule. This is the
    /// earliest it may come; iOS decides when it really does.
    static func scheduleRefresh() {
        let request = BGAppRefreshTaskRequest(identifier: refreshTaskID)
        request.earliestBeginDate = Date().addingTimeInterval(15 * 60)
        try? BGTaskScheduler.shared.submit(request)
    }

    // While Sight is open, a look-away alert shows the overlay instead of a banner.
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        let info = notification.request.content.userInfo
        if info["kind"] as? String == "lookAway" {
            let date = notification.date
            await MainActor.run { PhoneModel.shared.lookAwayArrived(at: date) }
            return []
        }
        return [.sound]
    }

    // Tapping a look-away alert opens Sight with the rest of the countdown.
    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        let content = response.notification.request.content
        if content.userInfo["kind"] as? String == "lookAway" {
            let date = response.notification.date
            await MainActor.run { PhoneModel.shared.lookAwayArrived(at: date) }
        }
    }
}
