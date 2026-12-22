import AppKit
import SwiftUI
import SightCore

struct SettingsView: View {
    @ObservedObject var model: AppModel
    @State private var launchAtLogin = LaunchAtLogin.isEnabled
    @State private var newApp = ""

    private let weekdays: [(Int, String)] = {
        let symbols = Calendar.current.shortWeekdaySymbols   // Sunday first
        return (1...7).map { ($0, symbols[$0 - 1]) }
    }()

    var body: some View {
        Form {
            Section("Breaks") {
                Stepper(value: minutes(\.intervalSeconds), in: 1...120) {
                    Text("Break every \(model.settings.intervalSeconds / 60) min of screen time")
                }
                Stepper(value: $model.settings.breakSeconds, in: 10...120, step: 5) {
                    Text("Break length \(model.settings.breakSeconds) s")
                }
                Toggle("Gentle sound when a break ends", isOn: $model.settings.soundEnabled)
            }
            Section {
                Toggle("A video call is live (Zoom, Meet, Teams, FaceTime…)", isOn: $model.settings.pauseForCalls)
                Toggle("YouTube is playing", isOn: $model.settings.pauseForYouTube)
                ForEach(model.settings.pauseApps, id: \.self) { app in
                    HStack {
                        Text("\(app) is open")
                        Spacer()
                        Button {
                            model.settings.pauseApps.removeAll { $0 == app }
                        } label: { Image(systemName: "minus.circle") }
                        .buttonStyle(.borderless)
                        .help("Remove \(app)")
                    }
                }
                HStack {
                    TextField("Add an app by name", text: $newApp)
                        .onSubmit(addApp)
                    Menu("Open Apps") {
                        ForEach(openAppNames, id: \.self) { name in
                            Button(name) { newApp = name; addApp() }
                        }
                    }
                    .fixedSize()
                    Button("Add", action: addApp).disabled(newApp.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            } header: {
                Text("No breaks while")
            } footer: {
                Text("A call counts while the camera or microphone is on in a call app or a meeting tab. YouTube counts only when it's the tab showing and video is playing. For browser tabs, macOS asks once whether Sight may read them; in Firefox, any video playing counts.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("Work hours") {
                Toggle("Only remind me during work hours", isOn: $model.settings.workHours.enabled)
                HStack(spacing: 6) {
                    ForEach(weekdays, id: \.0) { day, name in
                        Toggle(name, isOn: dayBinding(day)).toggleStyle(.button)
                    }
                }
                .disabled(!model.settings.workHours.enabled)
                DatePicker("From", selection: time(\.startMinute), displayedComponents: .hourAndMinute)
                    .disabled(!model.settings.workHours.enabled)
                DatePicker("To", selection: time(\.endMinute), displayedComponents: .hourAndMinute)
                    .disabled(!model.settings.workHours.enabled)
            }
            Section {
                Toggle("Open Sight at login", isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { LaunchAtLogin.set($0) }
            }
        }
        .formStyle(.grouped)
        .frame(width: 460, height: 640)
    }

    private var openAppNames: [String] {
        NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular }
            .compactMap(\.localizedName)
            .filter { $0 != "Sight" && !model.settings.pauseApps.contains($0) }
            .sorted()
    }

    private func addApp() {
        let name = newApp.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty, !model.settings.pauseApps.contains(name) else { return }
        model.settings.pauseApps.append(name)
        newApp = ""
    }

    private func minutes(_ path: WritableKeyPath<SightSettings, Int>) -> Binding<Int> {
        Binding(get: { model.settings[keyPath: path] / 60 },
                set: { model.settings[keyPath: path] = $0 * 60 })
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

@MainActor
enum SettingsWindow {
    private static var window: NSWindow?

    static func show() {
        if window == nil {
            let w = NSWindow(contentViewController: NSHostingController(rootView: SettingsView(model: .shared)))
            w.title = "Sight Settings"
            w.styleMask = [.titled, .closable]
            w.isReleasedWhenClosed = false
            w.center()
            window = w
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }
}
