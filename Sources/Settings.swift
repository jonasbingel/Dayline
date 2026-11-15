import AppKit
import Combine
import ServiceManagement

/// User preferences, persisted in UserDefaults. Every change calls `onChange` so the app can re-apply.
@MainActor final class Settings: ObservableObject {
    enum Edge: String { case left, right, free }

    private let defaults: UserDefaults
    var onChange: (() -> Void)?

    @Published var edge: Edge { didSet { defaults.set(edge.rawValue, forKey: "edge"); onChange?() } }
    @Published var width: Double { didSet { defaults.set(width, forKey: "width"); onChange?() } }
    @Published var startHour: Int { didSet { defaults.set(startHour, forKey: "startHour"); onChange?() } }
    @Published var endHour: Int { didSet { defaults.set(endHour, forKey: "endHour"); onChange?() } }
    @Published var barVisible: Bool { didSet { defaults.set(barVisible, forKey: "barVisible"); onChange?() } }
    @Published var showStatusText: Bool { didSet { defaults.set(showStatusText, forKey: "showStatusText"); onChange?() } }
    /// Stored as the hidden set, so calendars added later show up by default.
    @Published var disabledCalendars: Set<String> {
        didSet { defaults.set(Array(disabledCalendars), forKey: "disabledCalendars"); onChange?() }
    }
    /// Bottom-left corner of the bar in free mode.
    var freeOrigin: NSPoint? {
        get { defaults.string(forKey: "freeOrigin").map { NSPointFromString($0) } }
        set { defaults.set(newValue.map { NSStringFromPoint($0) }, forKey: "freeOrigin") }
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

    static let widthRange: ClosedRange<Double> = 80...260

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        defaults.register(defaults: [
            "edge": Edge.right.rawValue, "width": 130.0, "startHour": 7, "endHour": 22,
            "barVisible": true, "showStatusText": true,
        ])
        edge = Edge(rawValue: defaults.string(forKey: "edge") ?? "") ?? .right
        width = min(max(defaults.double(forKey: "width"), Self.widthRange.lowerBound), Self.widthRange.upperBound)
        let start = min(max(defaults.integer(forKey: "startHour"), 0), 23)
        startHour = start
        endHour = min(max(defaults.integer(forKey: "endHour"), start + 1), 24)
        barVisible = defaults.bool(forKey: "barVisible")
        showStatusText = defaults.bool(forKey: "showStatusText")
        disabledCalendars = Set(defaults.stringArray(forKey: "disabledCalendars") ?? [])
    }
}
