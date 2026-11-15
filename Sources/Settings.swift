import AppKit
import Combine
import ServiceManagement

/// User preferences, persisted in UserDefaults. Every change calls `onChange` so the app can re-apply.
@MainActor final class Settings: ObservableObject {
    private let defaults: UserDefaults
    var onChange: (() -> Void)?

    // Line
    @Published var barVisible: Bool { didSet { save(barVisible, "barVisible") } }
    @Published var edge: Edge { didSet { save(edge.rawValue, "edge") } }
    @Published var width: Double { didSet { save(width, "barWidth") } }
    /// Height of the line in points, also when docked; clamped to the display.
    @Published var height: Double { didSet { save(height, "lineHeight") } }
    /// Minutes after midnight; 1440 is the end of the day.
    @Published var startMinute: Int { didSet { save(startMinute, "startMinute") } }
    @Published var endMinute: Int { didSet { save(endMinute, "endMinute") } }
    @Published var glass: Bool { didSet { save(glass, "glass") } }
    @Published var opacity: Double { didSet { save(opacity, "opacity") } }
    @Published var showStatusText: Bool { didSet { save(showStatusText, "showStatusText") } }
    /// Stored as the hidden set, so calendars added later show up by default.
    @Published var disabledCalendars: Set<String> { didSet { save(Array(disabledCalendars), "disabledCalendars") } }

    // Reminders
    @Published var warnStart: Bool { didSet { save(warnStart, "warnStart") } }
    @Published var warnStartMinutes: Int { didSet { save(warnStartMinutes, "warnStartMinutes") } }
    @Published var warnEnd: Bool { didSet { save(warnEnd, "warnEnd") } }
    @Published var warnEndMinutes: Int { didSet { save(warnEndMinutes, "warnEndMinutes") } }
    @Published var flashStart: Bool { didSet { save(flashStart, "flashStart") } }
    @Published var flashEnd: Bool { didSet { save(flashEnd, "flashEnd") } }

    /// Display the line lives on (CGDisplay UUID). Nil or unplugged means the main screen.
    var screenID: String? {
        get { defaults.string(forKey: "screenID") }
        set { defaults.set(newValue, forKey: "screenID") }
    }
    /// Bottom-left corner of the line's window in global screen coordinates. Docked lines use only its y.
    var origin: NSPoint? {
        get { defaults.string(forKey: "origin").map { NSPointFromString($0) } }
        set { defaults.set(newValue.map { NSStringFromPoint($0) }, forKey: "origin") }
    }

    /// Login item state lives in the system (System Settings › General › Login Items), not in UserDefaults.
    var launchAtLogin: Bool {
        get { SMAppService.mainApp.status == .enabled }
        set {
            do {
                if newValue { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
                loginError = nil
            } catch {
                loginError = error.localizedDescription
            }
            objectWillChange.send()
        }
    }
    @Published var loginError: String?

    static let widthRange: ClosedRange<Double> = 16...320
    /// The upper bound only guards against junk; the display clamps the real height.
    static let heightRange: ClosedRange<Double> = 120...10000
    /// From this width on, events show their title and time; below it they are plain pills.
    static let textWidth: Double = 60
    static let warnChoices = [1, 2, 5, 10, 15]

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        defaults.register(defaults: [
            "barVisible": true, "edge": Edge.right.rawValue, "barWidth": 22.0, "lineHeight": 640.0,
            "startMinute": 7 * 60, "endMinute": 22 * 60, "glass": false, "opacity": 0.85, "showStatusText": true,
            "warnStart": true, "warnStartMinutes": 5, "warnEnd": true, "warnEndMinutes": 5,
            "flashStart": true, "flashEnd": true,
        ])
        func clamp<T: Comparable>(_ v: T, _ r: ClosedRange<T>) -> T { min(max(v, r.lowerBound), r.upperBound) }
        barVisible = defaults.bool(forKey: "barVisible")
        edge = Edge(rawValue: defaults.string(forKey: "edge") ?? "") ?? .right
        width = clamp(defaults.double(forKey: "barWidth"), Self.widthRange)
        height = clamp(defaults.double(forKey: "lineHeight"), Self.heightRange)
        startMinute = clamp(defaults.integer(forKey: "startMinute"), 0...1439)
        endMinute = clamp(defaults.integer(forKey: "endMinute"), 1...1440)
        glass = defaults.bool(forKey: "glass")
        opacity = clamp(defaults.double(forKey: "opacity"), 0...1)
        showStatusText = defaults.bool(forKey: "showStatusText")
        disabledCalendars = Set(defaults.stringArray(forKey: "disabledCalendars") ?? [])
        warnStart = defaults.bool(forKey: "warnStart")
        warnStartMinutes = clamp(defaults.integer(forKey: "warnStartMinutes"), 1...60)
        warnEnd = defaults.bool(forKey: "warnEnd")
        warnEndMinutes = clamp(defaults.integer(forKey: "warnEndMinutes"), 1...60)
        flashStart = defaults.bool(forKey: "flashStart")
        flashEnd = defaults.bool(forKey: "flashEnd")
    }

    private func save(_ value: Any, _ key: String) {
        defaults.set(value, forKey: key)
        onChange?()
    }
}
