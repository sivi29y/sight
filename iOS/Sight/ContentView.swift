import SightCore
import SwiftUI

struct ContentView: View {
    @ObservedObject var model: PhoneModel

    var body: some View {
        ZStack {
            NavigationStack {
                Form {
                    statusSection
                    if model.authorization == .denied { permissionSection }
                    if model.watchAvailable { deviceSection }
                    breaksSection
                    workHoursSection
                }
                .navigationTitle("Sight")
            }
            if let ends = model.overlayEndsAt {
                BreakOverlay(endsAt: ends, total: model.settings.breakSeconds,
                             onFinish: model.overlayFinished, onSkip: model.overlaySkipped)
                    .transition(.opacity)
                    .zIndex(1)
            }
        }
        .animation(.easeInOut(duration: 0.6), value: model.overlayEndsAt)
    }

    // MARK: Sections

    private var statusSection: some View {
        Section {
            VStack(alignment: .leading, spacing: 6) {
                Label(model.isRunning ? "On" : "Off", systemImage: model.isRunning ? "eye" : "eye.slash")
                    .font(.headline)
                Text(statusText).foregroundStyle(.secondary)
            }
            .padding(.vertical, 4)

            if model.isRunning {
                Button("I just took a break") { Task { await model.tookBreakNow() } }
                Button("Stop", role: .destructive) { model.stop() }
            } else {
                Button { Task { await model.start() } } label: {
                    Text("Start").font(.headline).frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
            }
        } footer: {
            Text("Every \(model.settings.intervalSeconds / 60) minutes Sight reminds you to look about 6 m away for \(model.settings.breakSeconds) seconds, and tells you when the break is over. Alerts arrive with Sight closed and reach your Apple Watch when the phone is locked.")
        }
    }

    private var statusText: String {
        guard model.isRunning else { return "Tap Start to begin reminders." }
        guard let next = model.nextBreak else {
            return model.settings.workHours.enabled && model.settings.workHours.days.isEmpty
                ? "No work days selected." : "No break planned in the next 10 hours."
        }
        let sameDay = Calendar.current.isDateInToday(next)
        return "Next break at \(next.formatted(date: sameDay ? .omitted : .abbreviated, time: .shortened))"
    }

    private var permissionSection: some View {
        Section {
            Text("Notifications are off for Sight, so breaks can only show while the app is open.")
            Button("Open Settings") {
                if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
            }
        }
    }

    private var deviceSection: some View {
        Section {
            Picker("Remind me on", selection: $model.alertDevice) {
                Text("iPhone").tag(AlertDevice.iPhone)
                Text("Apple Watch").tag(AlertDevice.watch)
            }
            .pickerStyle(.segmented)
        } header: {
            Text("Remind me on")
        } footer: {
            Text(model.alertDevice == .watch
                 ? "Your Apple Watch taps your wrist every \(model.settings.intervalSeconds / 60) minutes, even while you're using this iPhone. This iPhone stays quiet."
                 : "Alerts come from this iPhone. They reach your Apple Watch when the phone is locked.")
        }
    }

    private var breaksSection: some View {
        Section {
            Stepper(value: minutes, in: 1...120) {
                Text("Every \(model.settings.intervalSeconds / 60) min")
            }
            Stepper(value: $model.settings.breakSeconds, in: 10...120, step: 5) {
                Text("Break length \(model.settings.breakSeconds) s")
            }
            Toggle("Sound", isOn: $model.settings.soundEnabled)
        } header: {
            Text("Breaks")
        } footer: {
            Text("Off: iPhone alerts vibrate with no sound. On Apple Watch, use the Watch's Silent Mode for a tap only.")
        }
    }

    private var workHoursSection: some View {
        Section("Work hours") {
            Toggle("Only during work hours", isOn: $model.settings.workHours.enabled)
            if model.settings.workHours.enabled {
                HStack(spacing: 4) {
                    ForEach(1...7, id: \.self) { day in
                        Toggle(Calendar.current.veryShortWeekdaySymbols[day - 1], isOn: dayBinding(day))
                            .toggleStyle(.button)
                            .buttonStyle(.bordered)
                    }
                }
                DatePicker("From", selection: time(\.startMinute), displayedComponents: .hourAndMinute)
                DatePicker("To", selection: time(\.endMinute), displayedComponents: .hourAndMinute)
            }
        }
    }

    // MARK: Bindings

    private var minutes: Binding<Int> {
        Binding(get: { model.settings.intervalSeconds / 60 },
                set: { model.settings.intervalSeconds = $0 * 60 })
    }

    private func dayBinding(_ day: Int) -> Binding<Bool> {
        Binding(get: { model.settings.workHours.days.contains(day) },
                set: { on in
                    if on { model.settings.workHours.days.insert(day) } else { model.settings.workHours.days.remove(day) }
                })
    }

    private func time(_ path: WritableKeyPath<WorkHours, Int>) -> Binding<Date> {
        Binding(
            get: {
                let m = model.settings.workHours[keyPath: path]
                return Calendar.current.date(bySettingHour: m / 60, minute: m % 60, second: 0, of: Date()) ?? Date()
            },
            set: { date in
                let c = Calendar.current.dateComponents([.hour, .minute], from: date)
                model.settings.workHours[keyPath: path] = (c.hour ?? 0) * 60 + (c.minute ?? 0)
            })
    }
}

/// The same soft break screen as on the Mac, shown while Sight is open.
struct BreakOverlay: View {
    let endsAt: Date
    let total: Int
    let onFinish: () -> Void
    let onSkip: () -> Void

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.25)) { context in
            let left = max(0, Int(ceil(endsAt.timeIntervalSince(context.date))))
            ZStack {
                Rectangle().fill(.ultraThinMaterial)
                Color.black.opacity(0.45)
                VStack(spacing: 24) {
                    Image(systemName: "eye").font(.system(size: 40, weight: .light))
                    Text("Look about 6 m away")
                        .font(.system(.largeTitle, design: .rounded).weight(.medium))
                        .multilineTextAlignment(.center)
                    Text("Let your eyes rest on something far off.")
                        .foregroundStyle(.white.opacity(0.7))
                    ZStack {
                        Circle().stroke(.white.opacity(0.15), lineWidth: 6)
                        Circle()
                            .trim(from: 0, to: CGFloat(left) / CGFloat(max(total, 1)))
                            .stroke(.white.opacity(0.85), style: StrokeStyle(lineWidth: 6, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                            .animation(.linear(duration: 0.25), value: left)
                        Text("\(left)").font(.system(size: 44, weight: .light, design: .rounded)).monospacedDigit()
                    }
                    .frame(width: 120, height: 120)
                    Button("Skip", action: onSkip)
                        .buttonStyle(.bordered)
                        .controlSize(.large)
                        .tint(.white)
                }
                .foregroundStyle(.white)
                .padding(32)
            }
            .ignoresSafeArea()
            .onChange(of: left) { _, value in if value == 0 { onFinish() } }
        }
        .environment(\.colorScheme, .dark)
    }
}
