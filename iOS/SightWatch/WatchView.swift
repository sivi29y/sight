import SightCore
import SwiftUI

struct WatchView: View {
    @ObservedObject var model: WatchModel

    var body: some View {
        ZStack {
            NavigationStack {
                List {
                    Section {
                        VStack(alignment: .leading, spacing: 4) {
                            Label(model.state.running ? "On" : "Off",
                                  systemImage: model.state.running ? "eye" : "eye.slash")
                                .font(.headline)
                            Text(statusText).font(.footnote).foregroundStyle(.secondary)
                        }
                    }
                    if model.state.running {
                        Button("I just took a break") { model.tookBreakNow() }
                        Button("Stop", role: .destructive) { model.stop() }
                    } else {
                        Button("Start") { Task { await model.start() } }
                    }
                    Section("Remind me on") {
                        Picker("Remind me on", selection: Binding(get: { model.state.device },
                                                                  set: { model.setDevice($0) })) {
                            Text("iPhone").tag(AlertDevice.iPhone)
                            Text("Apple Watch").tag(AlertDevice.watch)
                        }
                        .labelsHidden()
                    }
                    Section {
                    } footer: {
                        Text("For a tap with no sound, turn on Silent Mode (the bell) in Control Center.")
                    }
                }
                .navigationTitle("Sight")
            }
            if let ends = model.overlayEndsAt {
                WatchBreakView(endsAt: ends, total: model.state.settings.breakSeconds,
                               onFinish: model.overlayFinished, onSkip: model.overlaySkipped)
                    .transition(.opacity)
                    .zIndex(1)
            }
        }
        .animation(.easeInOut(duration: 0.4), value: model.overlayEndsAt)
        #if DEBUG
        .task {   // -demoOverlay: show the break countdown now (simulator testing)
            if ProcessInfo.processInfo.arguments.contains("-demoOverlay") { model.lookAwayArrived(at: Date()) }
        }
        #endif
    }

    private var statusText: String {
        guard model.state.running else { return "Tap Start to begin." }
        guard let next = model.nextBreak else { return "No break in the next 10 hours." }
        let time = next.formatted(date: .omitted, time: .shortened)
        return model.alertsHere ? "Next tap at \(time)" : "Next break at \(time), on iPhone"
    }
}

/// The break countdown, filling the Watch screen.
struct WatchBreakView: View {
    let endsAt: Date
    let total: Int
    let onFinish: () -> Void
    let onSkip: () -> Void

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.25)) { context in
            let left = max(0, Int(ceil(endsAt.timeIntervalSince(context.date))))
            ZStack {
                Color(red: 0.05, green: 0.09, blue: 0.14).ignoresSafeArea()
                VStack(spacing: 8) {
                    Text("Look about 6 m away")
                        .font(.system(.headline, design: .rounded))
                        .multilineTextAlignment(.center)
                    ZStack {
                        Circle().stroke(.white.opacity(0.15), lineWidth: 5)
                        Circle()
                            .trim(from: 0, to: CGFloat(left) / CGFloat(max(total, 1)))
                            .stroke(.white.opacity(0.85), style: StrokeStyle(lineWidth: 5, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                            .animation(.linear(duration: 0.25), value: left)
                        Text("\(left)").font(.system(size: 34, weight: .light, design: .rounded)).monospacedDigit()
                    }
                    .frame(width: 84, height: 84)
                    Button("Skip", action: onSkip).controlSize(.small)
                }
                .foregroundStyle(.white)
            }
            .onChange(of: left) { _, value in if value == 0 { onFinish() } }
        }
    }
}
