import AppKit

/// NSMenuItem that runs a closure, so the menu needs no target/selector plumbing.
final class ClosureMenuItem: NSMenuItem {
    private let handler: () -> Void

    init(_ title: String, key: String = "", modifiers: NSEvent.ModifierFlags = .command,
         checked: Bool = false, handler: @escaping () -> Void) {
        self.handler = handler
        super.init(title: title, action: #selector(fire), keyEquivalent: key)
        keyEquivalentModifierMask = modifiers
        state = checked ? .on : .off
        target = self
    }

    @available(*, unavailable) required init(coder: NSCoder) { fatalError() }

    @objc private func fire() { handler() }
}

/// The menu bar item: an icon, optionally followed by the current/next event, plus the app menu.
@MainActor final class StatusController: NSObject, NSMenuDelegate {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let menu = NSMenu()
    private var shownText: String?
    /// Filled by the app delegate; rebuilt each time the menu opens so checkmarks are current.
    var buildMenu: ((NSMenu) -> Void)?

    override init() {
        super.init()
        if let button = item.button {
            let image = NSImage(systemSymbolName: "calendar.day.timeline.left", accessibilityDescription: "Dayline")
                ?? NSImage(systemSymbolName: "calendar", accessibilityDescription: "Dayline")
            image?.isTemplate = true
            button.image = image
            button.imagePosition = .imageLeading
        }
        menu.delegate = self
        item.menu = menu
    }

    func setText(_ text: String?) {
        guard text != shownText, let button = item.button else { return }
        shownText = text
        button.attributedTitle = NSAttributedString(
            string: text.map { " " + $0 } ?? "",
            attributes: [.font: NSFont.monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .regular)])
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        buildMenu?(menu)
    }
}
