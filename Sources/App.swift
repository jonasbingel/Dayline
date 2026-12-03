import AppKit
import Carbon
import SwiftUI

@main enum Main {
    @MainActor static func main() {
        let args = CommandLine.arguments
        if let i = args.firstIndex(of: "--snapshot"), i + 1 < args.count {
            exit(Snapshot.run(path: args[i + 1], args: args))
        }
        let app = NSApplication.shared
        let delegate = AppDelegate(demo: args.contains("--demo"))
        app.delegate = delegate
        app.setActivationPolicy(.accessory) // no Dock icon
        withExtendedLifetime(delegate) { app.run() }
    }
}

@MainActor final class AppDelegate: NSObject, NSApplicationDelegate {
    private let demo: Bool
    private let settings: Settings
    private let calendar = CalendarService()
    private lazy var bar = BarController(settings: settings)
    private lazy var status = StatusController() // lazy: created after SingleInstance.quitOthers()
    private var settingsWindow: NSWindow?
    private var hotKey: HotKey?
    private var timer: Timer?
    private var snoozeTimer: Timer?
    /// End of a "Hide Line" snooze.
    private var hiddenUntil: Date?
    /// Last refresh, so the start/end flash fires once per event crossing.
    private var lastTick = Date()
    private var events: [BarEvent] = []
    private var loadedDisabled: Set<String> = []
    private var loadedAccess = false

    init(demo: Bool) {
        self.demo = demo
        // Demo runs keep their settings apart from the real ones.
        settings = Settings(defaults: demo ? UserDefaults(suiteName: "local.dayline.demo")! : .standard)
        super.init()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        if !demo { SingleInstance.quitOthers() } // demo runs share the bundle id and must not quit the real app
        settings.onChange = { [weak self] in self?.settingsChanged() }
        status.buildMenu = { [weak self] menu in self?.buildMenu(menu) }
        bar.view.contextMenu = { [weak self] in
            let menu = NSMenu()
            self?.buildMenu(menu)
            return menu
        }
        bar.view.onEventEdited = { [weak self] event, start, end in self?.edit(event, start: start, end: end) }
        calendar.onChange = { [weak self] in self?.reload() }

        let center = NotificationCenter.default
        let ws = NSWorkspace.shared.notificationCenter
        for (nc, name) in [(center, Notification.Name.NSCalendarDayChanged),
                           (center, .NSSystemTimeZoneDidChange),
                           (ws, NSWorkspace.didWakeNotification)] {
            nc.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.reload() }
            }
        }
        center.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.bar.layout() }
        }

        hotKey = HotKey(keyCode: kVK_ANSI_B, modifiers: controlKey | optionKey | cmdKey) { [weak self] in
            DispatchQueue.main.async { self?.toggleLine() }
        }

        bar.layout()
        if demo {
            reload()
        } else {
            calendar.requestAccess { [weak self] _ in self?.reload() }
        }
    }

    // MARK: Data and refresh

    /// Re-fetches events (today plus tomorrow, so the menu bar can show tomorrow's first event) and redraws.
    private func reload() {
        let start = Calendar.current.startOfDay(for: Date())
        let end = Calendar.current.date(byAdding: .day, value: 2, to: start)!
        events = demo ? DemoData.events(for: start) : calendar.events(from: start, to: end, disabled: settings.disabledCalendars)
        loadedDisabled = settings.disabledCalendars
        loadedAccess = calendar.hasAccess
        refresh()
    }

    private func refresh() {
        // Access granted (or revoked) later in System Settings: macOS doesn't relaunch us, so pick it up here.
        if !demo, calendar.hasAccess != loadedAccess { reload(); return }
        let now = Date()
        // Timers pause during sleep, so a snooze that ran out meanwhile ends here.
        if let until = hiddenUntil, now >= until { snooze(until: nil); return }
        if bar.isShown {
            let warned = DayModel.warnings(
                now: now, events: events,
                beforeStart: settings.warnStart ? TimeInterval(settings.warnStartMinutes * 60) : nil,
                beforeEnd: settings.warnEnd ? TimeInterval(settings.warnEndMinutes * 60) : nil)
            bar.view.update(events: events, now: now, startMinute: settings.startMinute, endMinute: settings.endMinute, warned: warned)
            // At most 90 s back, so waking from sleep doesn't flash for events that passed long ago.
            let crossed = DayModel.crossings(events: events, from: max(lastTick, now.addingTimeInterval(-90)), to: now)
            if settings.flashStart, let e = crossed.started.first {
                bar.view.flash(e.color)
            } else if settings.flashEnd, let e = crossed.ended.first {
                bar.view.flash(e.color)
            }
        }
        lastTick = now
        status.setText(settings.showStatusText ? DayModel.statusText(now: now, events: events) : nil)
        scheduleTick()
    }

    /// Hides the line until `until`, or shows it again for nil.
    private func snooze(until: Date?) {
        snoozeTimer?.invalidate()
        snoozeTimer = nil
        hiddenUntil = until
        if let until {
            let t = Timer(fire: until, interval: 0, repeats: false) { [weak self] _ in
                MainActor.assumeIsolated { self?.snooze(until: nil) }
            }
            RunLoop.main.add(t, forMode: .common)
            snoozeTimer = t
        }
        bar.snoozed = until != nil
        bar.layout()
        refresh()
    }

    /// ⌃⌥⌘B and the menu: hide indefinitely, or show again (also ending a snooze).
    private func toggleLine() {
        if bar.isShown {
            settings.barVisible = false
        } else {
            if hiddenUntil != nil { snooze(until: nil) }
            settings.barVisible = true
        }
    }

    /// One-shot timer at the next full minute (+0.5 s). Re-armed on every refresh, so it self-corrects after sleep.
    /// Nothing ticks while both the bar and the menu bar text are off.
    private func scheduleTick() {
        timer?.invalidate()
        timer = nil
        guard settings.barVisible || settings.showStatusText else { return }
        let next = (Date().timeIntervalSinceReferenceDate / 60).rounded(.down) * 60 + 60.5
        let t = Timer(fire: Date(timeIntervalSinceReferenceDate: next), interval: 0, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
        t.tolerance = 1
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func settingsChanged() {
        // "Show line" switched off in Settings during a snooze: end the snooze, so switching it on shows the line.
        if !settings.barVisible, hiddenUntil != nil { snooze(until: nil); return }
        bar.layout()
        if settings.disabledCalendars != loadedDisabled { reload() } else { refresh() }
    }

    // MARK: Editing

    /// Saves a pill dropped at new times. Repeating events ask for this one or all future ones; events with attendees
    /// warn first, because the calendar server may notify them. Cancel or an error leaves the event as it was.
    private func edit(_ event: BarEvent, start: Date, end: Date) {
        defer { bar.view.endEdit() }
        let moved = BarEvent(id: event.id, title: event.title, start: start, end: end, color: event.color, editable: event.editable)
        if demo { // no calendar: change the sample data until the next reload
            events = events.map { $0.id == event.id ? moved : $0 }
            refresh()
            return
        }
        guard let details = calendar.details(id: event.id) else { reload(); return }
        var future = false
        if details.repeats || details.hasAttendees {
            let alert = NSAlert()
            alert.messageText = "Change “\(DayModel.truncate(event.title, 60))” to \(bar.view.timeSpan(moved))?"
            var notes: [String] = []
            if details.repeats { notes.append("This is a repeating event.") }
            if details.hasAttendees {
                notes.append(details.organizer
                    ? "Your calendar server may notify the attendees of the change."
                    : "You didn’t organize it, so the change may only apply to your copy, and the next sync may undo it.")
            }
            alert.informativeText = notes.joined(separator: " ")
            if details.repeats {
                alert.addButton(withTitle: "Only This Event")
                alert.addButton(withTitle: "All Future Events")
            } else {
                alert.addButton(withTitle: "Save")
            }
            alert.addButton(withTitle: "Cancel")
            switch Self.runModal(alert) {
            case .alertFirstButtonReturn: break
            case .alertSecondButtonReturn where details.repeats: future = true
            default: return
            }
        }
        do {
            try calendar.save(id: event.id, start: start, end: end, future: future)
            reload() // now, so the pill doesn't jump back until EKEventStoreChanged arrives
        } catch {
            let alert = NSAlert()
            alert.messageText = "Couldn’t change “\(DayModel.truncate(event.title, 60))”"
            alert.informativeText = error.localizedDescription
            Self.runModal(alert)
        }
    }

    /// Shows the alert in front and then hands focus back to the app the user was in: Dayline has no window of its
    /// own to stay active for (the line is a non-activating panel).
    @discardableResult private static func runModal(_ alert: NSAlert) -> NSApplication.ModalResponse {
        let previous = NSWorkspace.shared.frontmostApplication
        NSApp.activate(ignoringOtherApps: true)
        let response = alert.runModal()
        if let previous, previous != NSRunningApplication.current { previous.activate() }
        return response
    }

    // MARK: Menu

    private func buildMenu(_ menu: NSMenu) {
        func toggleLineItem(_ title: String) -> NSMenuItem {
            ClosureMenuItem(title, key: "b", modifiers: [.control, .option, .command]) { [weak self] in self?.toggleLine() }
        }
        if !demo && !calendar.hasAccess {
            menu.addItem(ClosureMenuItem("Allow Calendar Access…") { [weak self] in
                guard let self else { return }
                if self.calendar.status == .notDetermined {
                    self.calendar.requestAccess { [weak self] _ in self?.reload() }
                } else {
                    CalendarService.openPrivacySettings()
                }
            })
            menu.addItem(.separator())
        }
        if bar.isShown {
            let hide = NSMenuItem(title: "Hide Line", action: nil, keyEquivalent: "")
            let sub = NSMenu()
            let now = Date()
            for (option, title) in [(DayModel.HideOption.tenMinutes, "10 Minutes"), (.oneHour, "1 Hour"),
                                    (.endOfEvent, "Until End of Event"), (.endOfDay, "Until End of Day")] {
                if let until = DayModel.hideUntil(option, now: now, events: events) {
                    sub.addItem(ClosureMenuItem(title) { [weak self] in self?.snooze(until: until) })
                } else {
                    sub.addItem(NSMenuItem(title: title, action: nil, keyEquivalent: "")) // no action: shown disabled
                }
            }
            sub.addItem(.separator())
            sub.addItem(toggleLineItem("Indefinitely"))
            hide.submenu = sub
            menu.addItem(hide)
        } else {
            menu.addItem(toggleLineItem("Show Line"))
            if let until = hiddenUntil {
                let f = DateFormatter()
                f.timeStyle = .short
                f.dateStyle = Calendar.current.isDateInToday(until) ? .none : .short
                menu.addItem(NSMenuItem(title: "Hidden until \(f.string(from: until))", action: nil, keyEquivalent: ""))
            }
        }
        let position = NSMenuItem(title: "Position", action: nil, keyEquivalent: "")
        let sub = NSMenu()
        for (edge, title) in [(Edge.left, "Left Edge"), (.right, "Right Edge"), (.free, "Free")] {
            sub.addItem(ClosureMenuItem(title, checked: settings.edge == edge) { [weak self] in
                self?.settings.edge = edge
                if self?.bar.isShown == false { self?.toggleLine() }
            })
        }
        position.submenu = sub
        menu.addItem(position)
        menu.addItem(ClosureMenuItem("Show Event in Menu Bar", checked: settings.showStatusText) { [weak self] in
            self?.settings.showStatusText.toggle()
        })
        menu.addItem(.separator())
        menu.addItem(ClosureMenuItem("Open Calendar") {
            NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/Calendar.app"))
        })
        menu.addItem(ClosureMenuItem("Settings…", key: ",") { [weak self] in self?.showSettings() })
        menu.addItem(.separator())
        menu.addItem(ClosureMenuItem("Quit Dayline", key: "q") { NSApp.terminate(nil) })
    }

    private func showSettings() {
        let infos = calendar.calendars().map {
            CalendarInfo(id: $0.calendarIdentifier, title: $0.title, source: $0.source?.title ?? "Other",
                         color: Color(nsColor: $0.color ?? .systemBlue))
        }
        let tabs = SettingsWindow.tabs(settings: settings, calendars: infos, hasAccess: demo || calendar.hasAccess)
        if let window = settingsWindow {
            SettingsWindow.reload(window, with: tabs)
        } else {
            settingsWindow = SettingsWindow.make(tabs)
        }
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow?.makeKeyAndOrderFront(nil)
    }
}

/// `Dayline --snapshot out.png [--now HH:MM] [--size WxH]` renders the line with demo data to a PNG.
/// The size includes the transparent margin. Liquid Glass and the hover card are separate windows and not part of it.
enum Snapshot {
    @MainActor static func run(path: String, args: [String]) -> Int32 {
        func value(_ flag: String) -> String? {
            args.firstIndex(of: flag).flatMap { $0 + 1 < args.count ? args[$0 + 1] : nil }
        }
        let cal = Calendar.current
        var now = Date()
        if let hm = value("--now")?.split(separator: ":").compactMap({ Int($0) }), hm.count == 2 {
            now = cal.date(bySettingHour: hm[0], minute: hm[1], second: 0, of: now) ?? now
        }
        var size = NSSize(width: 36, height: 900)
        if let wh = value("--size")?.split(separator: "x").compactMap({ Double($0) }), wh.count == 2 {
            size = NSSize(width: wh[0], height: wh[1])
        }
        let events = DemoData.events(for: now)
        let view = BarView(frame: NSRect(origin: .zero, size: size))
        view.update(events: events, now: now, startMinute: 7 * 60, endMinute: 22 * 60,
                    warned: DayModel.warnings(now: now, events: events, beforeStart: 300, beforeEnd: 300))
        guard let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return 1 }
        view.cacheDisplay(in: view.bounds, to: rep)
        guard let png = rep.representation(using: .png, properties: [:]) else { return 1 }
        do { try png.write(to: URL(fileURLWithPath: path)) } catch { print(error); return 1 }
        print("status: \(DayModel.statusText(now: now, events: events) ?? "-")")
        return 0
    }
}
