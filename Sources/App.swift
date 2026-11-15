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
    private let status = StatusController()
    private var settingsWindow: NSWindow?
    private var hotKey: HotKey?
    private var timer: Timer?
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
        settings.onChange = { [weak self] in self?.settingsChanged() }
        status.buildMenu = { [weak self] menu in self?.buildMenu(menu) }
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
            DispatchQueue.main.async { self?.settings.barVisible.toggle() }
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
        if settings.barVisible {
            bar.view.update(events: events, now: now, startHour: settings.startHour, endHour: settings.endHour)
        }
        status.setText(settings.showStatusText ? DayModel.statusText(now: now, events: events) : nil)
        scheduleTick()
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
        bar.layout()
        if settings.disabledCalendars != loadedDisabled { reload() } else { refresh() }
    }

    // MARK: Menu

    private func buildMenu(_ menu: NSMenu) {
        if !demo && !calendar.hasAccess {
            menu.addItem(ClosureMenuItem("Kalenderzugriff erlauben…") { [weak self] in
                guard let self else { return }
                if self.calendar.status == .notDetermined {
                    self.calendar.requestAccess { [weak self] _ in self?.reload() }
                } else {
                    CalendarService.openPrivacySettings()
                }
            })
            menu.addItem(.separator())
        }
        menu.addItem(ClosureMenuItem(settings.barVisible ? "Leiste ausblenden" : "Leiste einblenden",
                                     key: "b", modifiers: [.control, .option, .command]) { [weak self] in
            self?.settings.barVisible.toggle()
        })
        let position = NSMenuItem(title: "Position", action: nil, keyEquivalent: "")
        let sub = NSMenu()
        for (edge, title) in [(Settings.Edge.left, "Linker Rand"), (.right, "Rechter Rand"), (.free, "Frei")] {
            sub.addItem(ClosureMenuItem(title, checked: settings.edge == edge) { [weak self] in
                self?.settings.edge = edge
                self?.settings.barVisible = true
            })
        }
        position.submenu = sub
        menu.addItem(position)
        menu.addItem(ClosureMenuItem("Termin in der Menüleiste anzeigen", checked: settings.showStatusText) { [weak self] in
            self?.settings.showStatusText.toggle()
        })
        menu.addItem(.separator())
        menu.addItem(ClosureMenuItem("Kalender öffnen") {
            NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/Calendar.app"))
        })
        menu.addItem(ClosureMenuItem("Einstellungen…", key: ",") { [weak self] in self?.showSettings() })
        menu.addItem(.separator())
        menu.addItem(ClosureMenuItem("Dayline beenden", key: "q") { NSApp.terminate(nil) })
    }

    private func showSettings() {
        let infos = calendar.calendars().map {
            CalendarInfo(id: $0.calendarIdentifier, title: $0.title, source: $0.source?.title ?? "Andere",
                         color: Color(nsColor: $0.color ?? .systemBlue))
        }
        let root = SettingsView(settings: settings, calendars: infos, hasAccess: demo || calendar.hasAccess)
        if let window = settingsWindow {
            window.contentViewController = NSHostingController(rootView: root)
        } else {
            let window = NSWindow(contentViewController: NSHostingController(rootView: root))
            window.title = "Dayline-Einstellungen"
            window.styleMask = [.titled, .closable]
            window.collectionBehavior = .moveToActiveSpace
            window.isReleasedWhenClosed = false
            window.center()
            settingsWindow = window
        }
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow?.makeKeyAndOrderFront(nil)
    }
}

/// `Dayline --snapshot out.png [--now HH:MM] [--hover Title] [--size WxH] [--rounded]` renders the bar with demo data to a PNG.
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
        var size = NSSize(width: 130, height: 900)
        if let wh = value("--size")?.split(separator: "x").compactMap({ Double($0) }), wh.count == 2 {
            size = NSSize(width: wh[0], height: wh[1])
        }
        let events = DemoData.events(for: now)
        let view = BarView(frame: NSRect(origin: .zero, size: size))
        view.rounded = args.contains("--rounded")
        view.update(events: events, now: now, startHour: 7, endHour: 22)
        if let title = value("--hover") { view.hover(title: title) }
        guard let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return 1 }
        view.cacheDisplay(in: view.bounds, to: rep)
        guard let png = rep.representation(using: .png, properties: [:]) else { return 1 }
        do { try png.write(to: URL(fileURLWithPath: path)) } catch { print(error); return 1 }
        print("status: \(DayModel.statusText(now: now, events: events) ?? "-")")
        return 0
    }
}
