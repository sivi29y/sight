import AppKit
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        MainActor.assumeIsolated { AppModel.shared.start() }
    }
}

@main
struct SightApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @ObservedObject private var model = AppModel.shared

    var body: some Scene {
        MenuBarExtra {
            MenuContent(model: model)
        } label: {
            HStack(spacing: 3) {
                Image(systemName: model.clock.isPaused || model.clock.phase == .suppressed ? "eye.slash" : "eye")
                Text(model.menuBarTitle).monospacedDigit()
            }
        }
        .menuBarExtraStyle(.menu)
    }
}

struct MenuContent: View {
    @ObservedObject var model: AppModel

    var body: some View {
        Text(model.statusLine)
        if let last = model.lastBreakLine { Text(last) }
        Divider()
        Button("Take a Break Now") { model.breakNow() }
        if model.clock.isPaused {
            Button("Resume") { model.resume() }
        } else {
            Button("Restart Timer") { model.restartTimer() }
            Button("Pause for 1 Hour") { model.pause(for: 3600) }
            Button("Pause Until Tomorrow") { model.pauseUntilTomorrow() }
        }
        Toggle("Skip Next Break", isOn: Binding(get: { model.clock.skipNext }, set: { model.setSkipNext($0) }))
        Divider()
        Button("Settings…") { SettingsWindow.show() }
            .keyboardShortcut(",")
        Button("Quit Sight") { NSApp.terminate(nil) }
            .keyboardShortcut("q")
    }
}
