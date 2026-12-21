import SwiftUI
import UserNotifications
import WatchConnectivity
import WatchKit

@main
struct SightWatchApp: App {
    @WKApplicationDelegateAdaptor(WatchDelegate.self) private var delegate
    @Environment(\.scenePhase) private var scenePhase
    @ObservedObject private var model = WatchModel.shared

    var body: some Scene {
        WindowGroup {
            WatchView(model: model)
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await model.reschedule() } }
        }
        .backgroundTask(.watchConnectivity) {
            // Woken because the iPhone sent a change: wait for it to arrive.
            WatchSide.shared.activate()
            while WCSession.default.hasContentPending { try? await Task.sleep(for: .milliseconds(200)) }
        }
        .backgroundTask(.appRefresh) { _ in
            await WatchModel.shared.reschedule()
        }
    }
}

final class WatchDelegate: NSObject, WKApplicationDelegate, UNUserNotificationCenterDelegate {
    func applicationDidFinishLaunching() {
        UNUserNotificationCenter.current().delegate = self
        WatchSide.shared.activate()
    }

    // While Sight is open on the Watch, a look-away alert shows the countdown.
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        if notification.request.content.userInfo["kind"] as? String == "lookAway" {
            let date = notification.date
            await MainActor.run { WatchModel.shared.lookAwayArrived(at: date) }
            return []
        }
        return [.sound]
    }

    // Tapping a look-away alert opens Sight with the rest of the countdown.
    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        if response.notification.request.content.userInfo["kind"] as? String == "lookAway" {
            let date = response.notification.date
            await MainActor.run { WatchModel.shared.lookAwayArrived(at: date) }
        }
    }
}
