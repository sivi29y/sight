import AppKit
import SwiftUI

/// Countdown state shared by the overlay windows on every display.
final class OverlayState: ObservableObject {
    @Published var secondsLeft: Int = 20
    @Published var totalSeconds: Int = 20
    var onSkip: () -> Void = {}
    var onRestart: () -> Void = {}
}

/// A panel that never takes keyboard focus, so typing keeps going to the app you're in.
private final class OverlayPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

/// Lets the buttons work on the first click even though the panel is never key.
private final class FirstClickHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// Shows and hides the soft break overlay on every display.
@MainActor
final class OverlayController {
    private var panels: [NSPanel] = []
    private let state = OverlayState()
    private var timer: Timer?
    private var endsAt = Date()
    private var onFinish: (() -> Void)?
    private var onSkip: (() -> Void)?
    private var onRestart: (() -> Void)?

    var isShowing: Bool { !panels.isEmpty }

    func show(seconds: Int, onFinish: @escaping () -> Void, onSkip: @escaping () -> Void,
              onRestart: @escaping () -> Void) {
        guard !isShowing else { return }
        self.onFinish = onFinish
        self.onSkip = onSkip
        self.onRestart = onRestart
        endsAt = Date().addingTimeInterval(TimeInterval(seconds))
        state.totalSeconds = seconds
        state.secondsLeft = seconds
        state.onSkip = { [weak self] in self?.end { $0.onSkip } }
        state.onRestart = { [weak self] in self?.end { $0.onRestart } }

        for screen in NSScreen.screens {
            let panel = makePanel(for: screen)
            panel.alphaValue = 0
            panel.orderFrontRegardless()   // shown without activating Sight
            panels.append(panel)
        }
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.8
            for p in panels { p.animator().alphaValue = 1 }
        }

        timer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.update() }
        }
        RunLoop.main.add(timer!, forMode: .common)
    }

    private func update() {
        let left = Int(ceil(endsAt.timeIntervalSinceNow))
        if left != state.secondsLeft { state.secondsLeft = max(0, left) }
        if left <= 0 {
            let done = onFinish
            close()
            done?()
        }
    }

    /// A button was pressed: close first, then run its action.
    private func end(_ action: (OverlayController) -> (() -> Void)?) {
        let chosen = action(self)
        close()
        chosen?()
    }

    private func close() {
        timer?.invalidate()
        timer = nil
        onFinish = nil
        onSkip = nil
        onRestart = nil
        let closing = panels
        panels = []
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.6
            for p in closing { p.animator().alphaValue = 0 }
        }, completionHandler: {
            for p in closing { p.orderOut(nil) }
        })
    }

    private func makePanel(for screen: NSScreen) -> NSPanel {
        let panel = OverlayPanel(
            contentRect: screen.frame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false)
        panel.level = .screenSaver
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.becomesKeyOnlyIfNeeded = true
        panel.setFrame(screen.frame, display: false)

        let blur = NSVisualEffectView(frame: NSRect(origin: .zero, size: screen.frame.size))
        blur.material = .fullScreenUI
        blur.blendingMode = .behindWindow
        blur.state = .active
        blur.appearance = NSAppearance(named: .darkAqua)
        blur.autoresizingMask = [.width, .height]

        let host = FirstClickHostingView(rootView: OverlayView(state: state))
        host.frame = blur.bounds
        host.autoresizingMask = [.width, .height]
        blur.addSubview(host)

        panel.contentView = blur
        return panel
    }
}

struct OverlayView: View {
    @ObservedObject var state: OverlayState

    var body: some View {
        ZStack {
            Color.black.opacity(0.35)
            VStack(spacing: 28) {
                Image(systemName: "eye")
                    .font(.system(size: 44, weight: .light))
                    .foregroundStyle(.white.opacity(0.85))
                Text("Look about 6 m away")
                    .font(.system(size: 40, weight: .medium, design: .rounded))
                    .foregroundStyle(.white)
                Text("Let your eyes rest on something far off.")
                    .font(.system(size: 18))
                    .foregroundStyle(.white.opacity(0.7))
                ZStack {
                    Circle()
                        .stroke(.white.opacity(0.15), lineWidth: 6)
                    Circle()
                        .trim(from: 0, to: CGFloat(state.secondsLeft) / CGFloat(max(state.totalSeconds, 1)))
                        .stroke(.white.opacity(0.85), style: StrokeStyle(lineWidth: 6, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .animation(.linear(duration: 0.25), value: state.secondsLeft)
                    Text("\(state.secondsLeft)")
                        .font(.system(size: 44, weight: .light, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                }
                .frame(width: 120, height: 120)
                HStack(spacing: 12) {
                    Button("Skip") { state.onSkip() }
                    Button("Reset") { state.onRestart() }
                }
                .buttonStyle(.bordered)
                .controlSize(.large)
                .tint(.white)
            }
        }
        .ignoresSafeArea()
    }
}
