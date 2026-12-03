import AppKit

/// Owns the floating panel: docks it to the left/right edge of a display or places it freely,
/// and handles moving (also to another display), snapping, resizing (width and height), the glass background and the hover card.
@MainActor final class BarController {
    let view = BarView()
    /// Hidden for a while via "Hide Line"; the app delegate sets it and calls `layout()`.
    var snoozed = false
    var isShown: Bool { settings.barVisible && !snoozed }

    private let panel: NSPanel
    private let root = NSView()
    private var glassView: NSView?
    private let hover = HoverPanel()
    private let settings: Settings
    private var grabOffset = NSPoint.zero
    private var resizeStart: (mouse: NSPoint, frame: NSRect, side: BarView.Side)?
    private let snapDistance: CGFloat = 40

    init(settings: Settings) {
        self.settings = settings
        // Explicitly false: the transparent margin (resize grab zone) must take clicks too.
        panel = floatingPanel(ignoresMouseEvents: false)
        BarView.allowCursorChangesInBackground()
        view.frame = root.bounds
        view.autoresizingMask = [.width, .height]
        root.addSubview(view)
        panel.contentView = root
        view.onDragBegan = { [weak self] in self?.dragBegan() }
        view.onDragMoved = { [weak self] in self?.dragMoved() }
        view.onDragEnded = { [weak self] in self?.dragEnded() }
        view.onResizeBegan = { [weak self] side in self?.resizeBegan(side) }
        view.onResizeMoved = { [weak self] in self?.resizeMoved() }
        view.onResizeEnded = { [weak self] in self?.resizeEnded() }
        view.onHover = { [weak self] event, rect in self?.showHover(event, rect) }
    }

    // MARK: Displays

    /// Stable display id (survives reboots and re-plugging, unlike the CGDirectDisplayID).
    static func id(of screen: NSScreen) -> String? {
        guard let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber,
              let uuid = CGDisplayCreateUUIDFromDisplayID(number.uint32Value)?.takeRetainedValue() else { return nil }
        return CFUUIDCreateString(nil, uuid) as String
    }

    /// The display from the settings, or the main one (with the menu bar) if it is unplugged.
    private var screen: NSScreen? {
        NSScreen.screens.first { Self.id(of: $0) == settings.screenID } ?? NSScreen.screens.first
    }

    // MARK: Layout

    /// Applies visibility, display, edge, size and background from the settings.
    func layout() {
        guard isShown, let vf = screen?.visibleFrame else {
            view.clearHover() // an ordered-out window gets no mouseExited
            panel.orderOut(nil)
            return
        }
        let size = NSSize(width: CGFloat(settings.width) + 2 * margin.width, height: CGFloat(settings.height) + 2 * margin.height)
        view.dotSide = settings.edge == .left ? .right : .left
        view.resizableSides = switch settings.edge {
        case .left: [.right, .top, .bottom]
        case .right: [.left, .top, .bottom]
        case .free: [.left, .right, .top, .bottom]
        }
        view.opacity = settings.opacity
        view.glass = settings.glass
        view.warnColor = Settings.color(hex: settings.warnColor)
        view.editsEvents = settings.editEvents
        view.snapMinutes = settings.snapMinutes
        setFrame(DayModel.frame(edge: settings.edge, size: size, origin: settings.origin, in: vf))
        panel.orderFrontRegardless()
    }

    private var margin: NSSize { BarView.margin }

    private func clamp(_ r: NSRect, to vf: NSRect) -> NSRect {
        var r = r
        r.origin.x = min(max(r.minX, vf.minX), vf.maxX - r.width)
        r.origin.y = min(max(r.minY, vf.minY), vf.maxY - r.height)
        return r
    }

    /// `frame` resized to `height`, with the point at `mouseY` keeping its relative position.
    private func refit(_ frame: NSRect, height: CGFloat, mouseY: CGFloat) -> NSRect {
        let rel = (mouseY - frame.minY) / max(frame.height, 1)
        return NSRect(x: frame.minX, y: mouseY - rel * height, width: frame.width, height: height)
    }

    private func setFrame(_ frame: NSRect) {
        if panel.frame != frame { panel.setFrame(frame, display: true) }
        syncGlass()
        panel.invalidateShadow()
    }

    /// Liquid Glass (macOS 26+, a blur material before) behind the hand-drawn line, which tints it with `opacity`.
    private func syncGlass() {
        guard settings.glass else {
            glassView?.removeFromSuperview()
            glassView = nil
            return
        }
        if glassView == nil {
            let glass: NSView
            if #available(macOS 26, *) {
                glass = NSGlassEffectView()
            } else {
                let blur = NSVisualEffectView()
                blur.material = .hudWindow
                blur.blendingMode = .behindWindow
                blur.state = .active
                blur.wantsLayer = true
                blur.layer?.masksToBounds = true
                glass = blur
            }
            root.addSubview(glass, positioned: .below, relativeTo: view)
            glassView = glass
        }
        root.layoutSubtreeIfNeeded()
        glassView?.frame = view.convert(view.lineRect, to: root)
        if #available(macOS 26, *), let glass = glassView as? NSGlassEffectView {
            glass.cornerRadius = view.cornerRadius
        } else {
            glassView?.layer?.cornerRadius = view.cornerRadius
        }
    }

    // MARK: Hover card

    private func showHover(_ event: BarEvent?, _ pill: NSRect) {
        guard let event, let screen = panel.screen else { hover.hide(); return }
        let line = panel.convertToScreen(view.convert(view.lineRect, to: nil))
        hover.show(title: DayModel.truncate(event.title, 200), detail: view.timeSpan(event),
                   pill: pill, line: line, screen: screen)
    }

    // MARK: Move and snap

    private func dragBegan() {
        let m = NSEvent.mouseLocation
        grabOffset = NSPoint(x: m.x - panel.frame.minX, y: m.y - panel.frame.minY)
    }

    private func dragMoved() {
        let m = NSEvent.mouseLocation
        panel.setFrameOrigin(NSPoint(x: m.x - grabOffset.x, y: m.y - grabOffset.y))
    }

    /// Lands on the display under the cursor: docks to its left/right edge when close, else stays free there.
    private func dragEnded() {
        let m = NSEvent.mouseLocation
        guard let target = NSScreen.screens.first(where: { NSMouseInRect(m, $0.frame, false) }) ?? screen else { return }
        let vf = target.visibleFrame
        let f = panel.frame
        settings.screenID = Self.id(of: target)
        // A display lower than the line: shrink it to fit, keeping the grabbed spot under the cursor.
        settings.origin = clamp(refit(f, height: min(f.height, vf.height), mouseY: m.y), to: vf).origin
        if f.minX - vf.minX < snapDistance {
            settings.edge = .left
        } else if vf.maxX - f.maxX < snapDistance {
            settings.edge = .right
        } else {
            settings.edge = .free
        }
        layout()
    }

    // MARK: Resize by dragging an edge: the inner one for the width, top and bottom for the height

    private func resizeBegan(_ side: BarView.Side) {
        resizeStart = (NSEvent.mouseLocation, panel.frame, side)
    }

    private func resizeMoved() {
        guard let start = resizeStart, let vf = screen?.visibleFrame else { return }
        let m = NSEvent.mouseLocation
        var f = start.frame
        // Growth stops at the display's visible frame, measured from the edge that stays put,
        // so what you see while dragging is what gets stored.
        switch start.side {
        case .left, .right:
            let dx = m.x - start.mouse.x
            let line = f.width - 2 * margin.width + (start.side == .right ? dx : -dx)
            let room = (start.side == .right ? vf.maxX - f.minX : f.maxX - vf.minX) - 2 * margin.width
            let w = max(min(line, Settings.widthRange.upperBound, room), Settings.widthRange.lowerBound) + 2 * margin.width
            if start.side == .left { f.origin.x = f.maxX - w }
            f.size.width = w
        case .top, .bottom: // screen coordinates grow upwards, so the top edge is maxY
            let dy = m.y - start.mouse.y
            let line = f.height - 2 * margin.height + (start.side == .top ? dy : -dy)
            let room = (start.side == .top ? vf.maxY - f.minY : f.maxY - vf.minY) - 2 * margin.height
            let h = max(min(line, room), Settings.heightRange.lowerBound) + 2 * margin.height
            if start.side == .bottom { f.origin.y = f.maxY - h }
            f.size.height = h
        }
        setFrame(f)
    }

    private func resizeEnded() {
        guard resizeStart != nil else { return }
        resizeStart = nil
        let f = panel.frame
        settings.origin = f.origin
        settings.width = Double(f.width - 2 * margin.width) // each persists and re-lays out
        settings.height = Double(f.height - 2 * margin.height)
    }
}

/// Small card next to the line with the hovered event's full title and time.
@MainActor final class HoverPanel {
    private let panel = floatingPanel(ignoresMouseEvents: true)
    private let label = NSTextField(wrappingLabelWithString: "")
    private let pad = NSSize(width: 9, height: 6)

    init() {
        let background = NSVisualEffectView()
        background.material = .toolTip
        background.state = .active
        background.wantsLayer = true
        background.layer?.cornerRadius = 6
        background.layer?.masksToBounds = true
        label.maximumNumberOfLines = 4
        label.preferredMaxLayoutWidth = 240
        background.addSubview(label)
        panel.contentView = background
    }

    /// Shows the card beside `line`, on the side with more room, vertically centred on `pill`.
    func show(title: String, detail: String, pill: NSRect, line: NSRect, screen: NSScreen) {
        let text = NSMutableAttributedString(string: title, attributes: [
            .font: NSFont.systemFont(ofSize: 12, weight: .semibold), .foregroundColor: NSColor.labelColor])
        text.append(NSAttributedString(string: "\n" + detail, attributes: [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .regular), .foregroundColor: NSColor.secondaryLabelColor]))
        label.attributedStringValue = text
        let size = label.fittingSize
        label.frame = NSRect(origin: NSPoint(x: pad.width, y: pad.height), size: size)
        let card = NSSize(width: size.width + 2 * pad.width, height: size.height + 2 * pad.height)
        let vf = screen.visibleFrame
        let leftOfLine = line.midX > vf.midX
        var origin = NSPoint(x: leftOfLine ? line.minX - card.width - 8 : line.maxX + 8, y: pill.midY - card.height / 2)
        origin.y = min(max(origin.y, vf.minY + 4), vf.maxY - card.height - 4)
        panel.setFrame(NSRect(origin: origin, size: card), display: true)
        panel.orderFrontRegardless()
    }

    func hide() { panel.orderOut(nil) }
}

/// Borderless, transparent, non-activating panel that floats on every Space, also over full-screen apps.
@MainActor private func floatingPanel(ignoresMouseEvents: Bool) -> NSPanel {
    let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
    panel.level = .floating
    panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
    panel.isOpaque = false
    panel.backgroundColor = .clear
    panel.hasShadow = true
    panel.ignoresMouseEvents = ignoresMouseEvents
    panel.hidesOnDeactivate = false
    panel.isReleasedWhenClosed = false
    panel.animationBehavior = .none
    return panel
}
