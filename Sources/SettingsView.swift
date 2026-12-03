import AppKit
import SwiftUI

struct CalendarInfo: Identifiable {
    let id: String
    let title: String
    let source: String
    let color: Color
}

/// The settings window: General, Calendar and Reminders as toolbar tabs, each a grouped SwiftUI Form.
/// Only built when it is opened. Resizable; the forms scroll when it is small.
@MainActor enum SettingsWindow {
    static func tabs(settings: Settings, calendars: [CalendarInfo], hasAccess: Bool) -> NSTabViewController {
        let tabs = NSTabViewController()
        tabs.tabStyle = .toolbar
        tabs.canPropagateSelectedChildViewControllerTitle = false // keep "Dayline" as the window title
        func tab(_ title: String, _ symbol: String, _ view: some View) {
            let host = NSHostingController(rootView: view)
            host.sizingOptions = .minSize // no fixed preferred size, so the window stays resizable
            let item = NSTabViewItem(viewController: host)
            item.label = title
            item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: title)
            tabs.addTabViewItem(item)
        }
        tab("General", "gearshape", GeneralSettingsView(settings: settings))
        tab("Calendar", "calendar", CalendarSettingsView(settings: settings, calendars: calendars, hasAccess: hasAccess))
        tab("Reminders", "bell", RemindersSettingsView(settings: settings))
        return tabs
    }

    static func make(_ tabs: NSTabViewController) -> NSWindow {
        let window = NSWindow(contentViewController: tabs)
        window.styleMask = [.titled, .closable, .resizable]
        window.title = "Dayline"
        window.collectionBehavior = .moveToActiveSpace
        window.isReleasedWhenClosed = false
        window.setContentSize(NSSize(width: 480, height: 640))
        window.center()
        return window
    }

    /// Swaps in fresh tabs (current calendar list) but keeps the window's size and the selected tab.
    static func reload(_ window: NSWindow, with tabs: NSTabViewController) {
        let frame = window.frame
        tabs.selectedTabViewItemIndex = (window.contentViewController as? NSTabViewController)?.selectedTabViewItemIndex ?? 0
        window.contentViewController = tabs
        window.title = "Dayline"
        window.setFrame(frame, display: false)
    }
}

struct GeneralSettingsView: View {
    @ObservedObject var settings: Settings

    var body: some View {
        Form {
            Section("Line") {
                Toggle("Show line", isOn: $settings.barVisible)
                Picker("Position", selection: $settings.edge) {
                    Text("Left").tag(Edge.left)
                    Text("Right").tag(Edge.right)
                    Text("Free").tag(Edge.free)
                }
                .pickerStyle(.segmented)
                LabeledContent("Width") {
                    Slider(value: $settings.width, in: Settings.widthRange)
                }
                LabeledContent("Height") {
                    Slider(value: $settings.height, in: Settings.heightRange.lowerBound...maxHeight)
                }
                DatePicker("Start time", selection: time($settings.startMinute, isEnd: false), displayedComponents: .hourAndMinute)
                    .datePickerStyle(.stepperField)
                DatePicker("End time", selection: time($settings.endMinute, isEnd: true), displayedComponents: .hourAndMinute)
                    .datePickerStyle(.stepperField)
                if settings.endMinute <= settings.startMinute {
                    Text("End time must be after start time.").caption(.red)
                }
                Text("Drag the line to move it, also to another display, and drop it near a screen edge to dock it. Drag its inner edge to change the width (wide enough, events show their title and time) and its top or bottom end to change the height. Events outside the day range widen the line automatically. Double-click opens Calendar, right-click shows the Dayline menu.")
                    .caption(.secondary)
            }
            Section("Editing") {
                Toggle("Edit events by dragging", isOn: $settings.editEvents)
                Picker("Snap to", selection: $settings.snapMinutes) {
                    ForEach(Settings.snapChoices, id: \.self) { Text("\($0) min").tag($0) }
                }
                .disabled(!settings.editEvents)
                Text("Drag an event to move it, or its top or bottom edge to change its length. Repeating events and events with attendees ask before saving. Drag empty space to move the line.")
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

    /// The tallest line any connected display fits, so the whole slider has an effect.
    private var maxHeight: Double {
        let tallest = NSScreen.screens.map { Double($0.visibleFrame.height - 2 * BarView.margin.height) }.max() ?? 1000
        return max(tallest, Settings.heightRange.lowerBound + 1)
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
                warning("Warn before events start", "A ring appears around events before they start",
                        isOn: $settings.warnStart, minutes: $settings.warnStartMinutes)
                warning("Warn before events end", "A ring appears around events before they end",
                        isOn: $settings.warnEnd, minutes: $settings.warnEndMinutes)
                LabeledContent("Ring color") {
                    HStack(spacing: 6) {
                        ForEach(Settings.warnPresets, id: \.hex) { preset in
                            Button { settings.warnColor = preset.hex } label: {
                                Circle().fill(Color(nsColor: Settings.color(hex: preset.hex)))
                                    .frame(width: 16, height: 16)
                                    .padding(3)
                                    .overlay(Circle().stroke(Color.primary, lineWidth: settings.warnColor == preset.hex ? 2 : 0))
                            }
                            .buttonStyle(.plain)
                            .help(preset.name)
                            .accessibilityLabel(preset.name)
                            .accessibilityAddTraits(settings.warnColor == preset.hex ? .isSelected : [])
                        }
                    }
                }
                LabeledContent("Custom color") {
                    HStack {
                        TextField("Hex", value: $settings.warnColor, formatter: HexFormatter(), prompt: Text("#RRGGBB"))
                            .labelsHidden()
                            .frame(width: 80)
                        ColorPicker("Custom color", selection: pickerColor, supportsOpacity: false)
                            .labelsHidden()
                    }
                }
                Text("Pick a color, type a hex code like #FF9500 and press Return, or choose any color in the picker.")
                    .caption(.secondary)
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

    /// Hands the picker back the exact colour it set, not its rounded hex, or the panel would jump while dragging.
    private var pickerColor: Binding<Color> {
        func hex(_ color: NSColor) -> String? {
            color.usingColorSpace(.sRGB).map { DayModel.hex(red: $0.redComponent, green: $0.greenComponent, blue: $0.blueComponent) }
        }
        return Binding(
            get: {
                if let picked = settings.pickedColor, hex(picked) == settings.warnColor { return Color(nsColor: picked) }
                return Color(nsColor: Settings.color(hex: settings.warnColor))
            },
            set: { color in
                let picked = NSColor(color)
                guard let h = hex(picked) else { return }
                settings.pickedColor = picked
                if h != settings.warnColor { settings.warnColor = h }
            })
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

/// Commits only a valid hex colour, normalized to "#RRGGBB", so half-typed text never reaches the line.
private final class HexFormatter: Formatter {
    override func string(for obj: Any?) -> String? { obj as? String }

    override func getObjectValue(_ obj: AutoreleasingUnsafeMutablePointer<AnyObject?>?, for string: String,
                                 errorDescription error: AutoreleasingUnsafeMutablePointer<NSString?>?) -> Bool {
        guard let c = DayModel.rgb(hex: string) else { return false }
        obj?.pointee = DayModel.hex(red: c.red, green: c.green, blue: c.blue) as NSString
        return true
    }
}

private extension View {
    /// Shared style and size of every settings tab.
    func settingsPage() -> some View {
        formStyle(.grouped).frame(minWidth: 420, idealWidth: 480, maxWidth: .infinity, minHeight: 300, idealHeight: 640, maxHeight: .infinity)
    }

    func caption<S: ShapeStyle>(_ style: S) -> some View {
        font(.caption).foregroundStyle(style)
    }
}
