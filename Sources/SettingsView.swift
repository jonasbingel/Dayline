import SwiftUI

struct CalendarInfo: Identifiable {
    let id: String
    let title: String
    let source: String
    let color: Color
}

/// Settings tabs. Only loaded when the window is opened. Each tab is a plain grouped Form.

struct GeneralSettingsView: View {
    @ObservedObject var settings: Settings

    var body: some View {
        Form {
            Section("Line") {
                Toggle("Show line", isOn: $settings.barVisible)
                Picker("Position", selection: $settings.edge) {
                    Text("Left").tag(Settings.Edge.left)
                    Text("Right").tag(Settings.Edge.right)
                    Text("Free").tag(Settings.Edge.free)
                }
                .pickerStyle(.segmented)
                LabeledContent("Width") {
                    Slider(value: $settings.width, in: Settings.widthRange)
                }
                DatePicker("Start time", selection: time($settings.startMinute, isEnd: false), displayedComponents: .hourAndMinute)
                    .datePickerStyle(.stepperField)
                DatePicker("End time", selection: time($settings.endMinute, isEnd: true), displayedComponents: .hourAndMinute)
                    .datePickerStyle(.stepperField)
                if settings.endMinute <= settings.startMinute {
                    Text("End time must be after start time.").caption(.red)
                }
                Text("Drag the line to move it, also to another display, and drop it near a screen edge to dock it. Drag its inner edge to resize: wide enough, events show their title and time. Events outside the day range widen the line automatically. Double-click opens Calendar.")
                    .caption(.secondary)
            }
            Section("Appearance") {
                Toggle("Liquid Glass", isOn: $settings.glass)
                LabeledContent("Background opacity") {
                    Slider(value: $settings.opacity, in: 0...1)
                }
                Text("Lower opacity lets more of the glass, or the desktop, show through.")
                    .caption(.secondary)
            }
            Section("Menu Bar") {
                Toggle("Show current or next event", isOn: $settings.showStatusText)
                Text("Shows the running event with the time left or, if none is running, the next one with the time until it starts.")
                    .caption(.secondary)
            }
            Section("Startup") {
                Toggle("Launch at Login", isOn: $settings.launchAtLogin)
                if let error = settings.loginError { Text(error).caption(.red) }
                LabeledContent("Show or hide line", value: "⌃⌥⌘B")
            }
        }
        .settingsPage()
    }

    /// Minutes after midnight as a time of day for the DatePicker; 00:00 as end time means midnight (1440).
    private func time(_ minutes: Binding<Int>, isEnd: Bool) -> Binding<Date> {
        let cal = Calendar.current
        return Binding(
            get: {
                let m = minutes.wrappedValue % 1440
                return cal.date(bySettingHour: m / 60, minute: m % 60, second: 0, of: Date())!
            },
            set: { date in
                let c = cal.dateComponents([.hour, .minute], from: date)
                let m = (c.hour ?? 0) * 60 + (c.minute ?? 0)
                minutes.wrappedValue = isEnd && m == 0 ? 1440 : m
            })
    }
}

struct CalendarSettingsView: View {
    @ObservedObject var settings: Settings
    let calendars: [CalendarInfo]
    let hasAccess: Bool

    private var groups: [(String, [CalendarInfo])] {
        Dictionary(grouping: calendars, by: \.source)
            .map { ($0.key, $0.value.sorted { $0.title.localizedCompare($1.title) == .orderedAscending }) }
            .sorted { $0.0.localizedCompare($1.0) == .orderedAscending }
    }

    var body: some View {
        Form {
            if !hasAccess {
                Section {
                    Text("Dayline has no access to your calendars. Allow it in System Settings › Privacy & Security › Calendars.")
                        .foregroundStyle(.secondary)
                    Button("Open System Settings") { CalendarService.openPrivacySettings() }
                }
            }
            ForEach(groups, id: \.0) { source, cals in
                Section(source) {
                    ForEach(cals) { cal in
                        Toggle(isOn: binding(for: cal.id)) {
                            HStack(spacing: 8) {
                                Circle().fill(cal.color).frame(width: 10, height: 10)
                                Text(cal.title)
                            }
                        }
                    }
                }
            }
        }
        .settingsPage()
    }

    private func binding(for id: String) -> Binding<Bool> {
        Binding(
            get: { !settings.disabledCalendars.contains(id) },
            set: { on in
                if on { settings.disabledCalendars.remove(id) } else { settings.disabledCalendars.insert(id) }
            })
    }
}

struct RemindersSettingsView: View {
    @ObservedObject var settings: Settings

    var body: some View {
        Form {
            Section("Event Warnings") {
                warning("Warn before events start", "Yellow indicator appears before events start",
                        isOn: $settings.warnStart, minutes: $settings.warnStartMinutes)
                warning("Warn before events end", "Yellow indicator appears before events end",
                        isOn: $settings.warnEnd, minutes: $settings.warnEndMinutes)
            }
            Section("Visual Effects") {
                Toggle(isOn: $settings.flashStart) {
                    Text("Event start animation")
                    Text("Flash animation when events begin")
                }
                Toggle(isOn: $settings.flashEnd) {
                    Text("Event end animation")
                    Text("Flash animation when events finish")
                }
            }
        }
        .settingsPage()
    }

    private func warning(_ title: String, _ hint: String, isOn: Binding<Bool>, minutes: Binding<Int>) -> some View {
        HStack {
            Toggle(isOn: isOn) {
                Text(title)
                Text(hint)
            }
            Picker(title, selection: minutes) {
                ForEach(Settings.warnChoices, id: \.self) { Text("\($0) min").tag($0) }
            }
            .labelsHidden()
            .fixedSize()
            .disabled(!isOn.wrappedValue)
        }
    }
}

private extension View {
    /// Shared style and size of every settings tab.
    func settingsPage() -> some View {
        formStyle(.grouped).frame(width: 460, height: 620)
    }

    func caption<S: ShapeStyle>(_ style: S) -> some View {
        font(.caption).foregroundStyle(style)
    }
}
