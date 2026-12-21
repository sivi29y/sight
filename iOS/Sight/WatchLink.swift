import Foundation
import SightCore
import WatchConnectivity

/// The direct iPhone ↔ Apple Watch link (Bluetooth or Wi-Fi). No iCloud, no server.
final class WatchLink: NSObject, WCSessionDelegate {
    static let shared = WatchLink()

    func activate() {
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    /// The latest state replaces any earlier one not yet delivered; the Watch gets
    /// it even if Sight isn't open there.
    func send(_ state: ReminderState) {
        guard WCSession.isSupported() else { return }
        let session = WCSession.default
        guard session.activationState == .activated, session.isPaired, session.isWatchAppInstalled else { return }
        do { try session.updateApplicationContext(state.message) }
        catch { NSLog("Sight: couldn't send to the Watch: \(error)") }
    }

    private func reportAvailability(_ session: WCSession) {
        let available = session.activationState == .activated && session.isPaired && session.isWatchAppInstalled
        Task { @MainActor in
            PhoneModel.shared.watchAvailabilityChanged(available)
            if available { self.send(PhoneModel.shared.state) }
        }
    }

    private func receive(_ message: [String: Any]) {
        guard let remote = ReminderState(message: message) else { return }
        Task { @MainActor in PhoneModel.shared.received(remote) }
    }

    // MARK: WCSessionDelegate

    func session(_ session: WCSession, activationDidCompleteWith state: WCSessionActivationState, error: Error?) {
        reportAvailability(session)
    }
    func sessionWatchStateDidChange(_ session: WCSession) { reportAvailability(session) }
    func sessionDidBecomeInactive(_ session: WCSession) {}
    func sessionDidDeactivate(_ session: WCSession) { session.activate() }   // switched to another watch

    func session(_ session: WCSession, didReceiveApplicationContext context: [String: Any]) { receive(context) }
    func session(_ session: WCSession, didReceiveUserInfo userInfo: [String: Any] = [:]) { receive(userInfo) }
}
