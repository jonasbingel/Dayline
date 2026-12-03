import AppKit

/// The day line, drawn by hand: rounded background, event pills, past events faded, warnings, red now-line.
/// Narrow, events are plain pills; from `Settings.textWidth` on they show title and time.
/// It only redraws when data, time (once a minute), size or the hovered event changes.
@MainActor final class BarView: NSView {
    enum Side { case left, right, top, bottom }

    /// Transparent margin around the line: room for the now-dot and the resize grab zone.
    static let margin = NSSize(width: 7, height: 4)

    var dotSide = Side.left { didSet { needsDisplay = true } }
    var resizableSides: Set<Side> = [.left, .top, .bottom]
    var opacity: CGFloat = 0.85 { didSet { needsDisplay = true } }
    /// With Liquid Glass the pills turn translucent too, following `opacity`.
    var glass = false { didSet { needsDisplay = true } }
    var warnColor = NSColor.systemYellow { didSet { needsDisplay = true } }

    var onDragBegan: (() -> Void)?
    var onDragMoved: (() -> Void)?
    var onDragEnded: (() -> Void)?
    var onResizeBegan: ((Side) -> Void)?
    var onResizeMoved: (() -> Void)?
    var onResizeEnded: (() -> Void)?
    /// The hovered event and its pill in screen coordinates, or nil when the mouse leaves all events.
    var onHover: ((BarEvent?, NSRect) -> Void)?
    /// The app menu (same as the menu bar item's) for a right-click or control-click on the line.
    var contextMenu: (() -> NSMenu)?
    /// Dragging a pill moves its event, dragging its top or bottom edge changes the length (Settings › Editing).
    var editsEvents = false
    var snapMinutes = 15
    /// A dragged event was dropped at new times. The owner saves it (or not) and then calls `endEdit()`.
    var onEventEdited: ((BarEvent, Date, Date) -> Void)?

    /// `editing`: an event pressed (`dragging` false) or being dragged, and the view point where it was grabbed.
    private enum Mouse { case idle, pressed(NSPoint), moving, resizing, editing(BarEvent, DayModel.EventDrag, NSPoint, dragging: Bool) }

    private var now = Date()
    private var placed: [PlacedEvent] = []
    private var warned: Set<String> = []
    private var range: ClosedRange<Date> = Date()...Date().addingTimeInterval(3600)
    private var hovered: String?
    /// New times of the dragged event, drawn instead of its real ones until `endEdit()`.
    private var preview: (id: String, start: Date, end: Date)?
    private var mouse = Mouse.idle

    private static let titleFont = NSFont.systemFont(ofSize: 11, weight: .semibold)
    private static let timeFont = NSFont.monospacedDigitSystemFont(ofSize: 10, weight: .regular)
    private static let timeFormat: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        return f
    }()

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true // for the start/end flash
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    func update(events: [BarEvent], now: Date, startMinute: Int, endMinute: Int, warned: Set<String>) {
        self.now = now
        self.warned = warned
        range = DayModel.visibleRange(day: now, events: events, startMinute: startMinute, endMinute: endMinute, now: now)
        placed = DayModel.layout(events.filter { $0.end > range.lowerBound && $0.start < range.upperBound })
        if let h = hovered, !placed.contains(where: { $0.event.id == h }) { clearHover() }
        needsDisplay = true
    }

    /// Drops the drag preview, after the dropped event was saved or the save was cancelled.
    func endEdit() {
        preview = nil
        needsDisplay = true
    }

    func clearHover() {
        guard hovered != nil else { return }
        hovered = nil
        onHover?(nil, .zero)
    }

    /// Briefly pulses the line in `color` (event start/end animation).
    func flash(_ color: CGColor) {
        let l = CALayer()
        l.frame = lineRect
        l.cornerRadius = cornerRadius
        l.backgroundColor = color
        l.opacity = 0
        layer?.addSublayer(l)
        let pulse = CAKeyframeAnimation(keyPath: "opacity")
        pulse.values = [0, 0.75, 0, 0.75, 0]
        pulse.duration = 1.4
        CATransaction.begin()
        CATransaction.setCompletionBlock { l.removeFromSuperlayer() }
        l.add(pulse, forKey: "flash")
        CATransaction.commit()
    }

    // MARK: Geometry

    /// The visible line inside the transparent margin.
    var lineRect: NSRect { bounds.insetBy(dx: Self.margin.width, dy: Self.margin.height) }
    var cornerRadius: CGFloat { min(lineRect.width / 2, 12) }
    private var showsText: Bool { lineRect.width >= Settings.textWidth }

    private var content: NSRect {
        lineRect.insetBy(dx: showsText ? 5 : 4, dy: max(cornerRadius, 8))
    }

    private func y(_ date: Date) -> CGFloat {
        let total = range.upperBound.timeIntervalSince(range.lowerBound)
        let f = max(0, min(1, date.timeIntervalSince(range.lowerBound) / total))
        return content.minY + CGFloat(f) * content.height
    }

    private func rect(for p: PlacedEvent) -> NSRect {
        let gap: CGFloat = 2
        let c = content
        let width = (c.width - gap * CGFloat(p.columns - 1)) / CGFloat(p.columns)
        let top = y(p.event.start)
        let bottom = max(y(p.event.end), top + 4)
        return NSRect(x: c.minX + (width + gap) * CGFloat(p.column), y: top, width: width, height: bottom - top)
            .insetBy(dx: 0, dy: 0.5)
    }

    // MARK: Drawing

    override func draw(_ dirtyRect: NSRect) {
        let background = NSBezierPath(roundedRect: lineRect, xRadius: cornerRadius, yRadius: cornerRadius)
        NSColor(white: 0.93, alpha: opacity).setFill()
        background.fill()
        NSColor(white: 0, alpha: 0.08).setStroke()
        background.lineWidth = 0.5
        background.stroke()

        NSGraphicsContext.saveGraphicsState()
        background.addClip()
        // The dragged event last, so its preview sits on top of the pills it passes.
        for p in placed where p.event.id != preview?.id { drawEvent(p) }
        for p in placed where p.event.id == preview?.id { drawEvent(previewed(p)) }
        let nowY = range.contains(now) ? y(now) : nil
        if let nowY {
            NSColor.systemRed.setFill()
            NSRect(x: lineRect.minX, y: nowY - 1, width: lineRect.width, height: 2).fill()
        }
        NSGraphicsContext.restoreGraphicsState()

        // The dot sits on the line's inner edge and sticks out into the margin, like daybar's.
        if let nowY {
            let x = dotSide == .left ? lineRect.minX : lineRect.maxX
            NSColor.systemRed.setFill()
            NSBezierPath(ovalIn: NSRect(x: x - 4.5, y: nowY - 4.5, width: 9, height: 9)).fill()
        }
    }

    private func drawEvent(_ p: PlacedEvent) {
        let r = rect(for: p)
        let past = p.event.end <= now
        // sRGB fallback: the luminance below reads RGB components, which throws on catalog colours like .systemBlue.
        let base = NSColor(cgColor: p.event.color)?.usingColorSpace(.sRGB) ?? NSColor(srgbRed: 0, green: 0.48, blue: 1, alpha: 1)
        let radius = showsText ? min(6, r.height / 2) : min(r.width, r.height) / 2
        let path = NSBezierPath(roundedRect: r, xRadius: radius, yRadius: radius)
        // Pills with text keep at least 0.8, so white titles stay readable on the light glass.
        let alpha = glass ? max(0.5 + 0.4 * opacity, showsText ? 0.8 : 0) : 0.9
        base.withAlphaComponent(past ? alpha / 3 : alpha).setFill()
        path.fill()
        if warned.contains(p.event.id) {
            // Outside the pill, so it also shows on calendars of the same colour.
            let ring = NSBezierPath(roundedRect: r.insetBy(dx: -1.5, dy: -1.5), xRadius: radius + 1.5, yRadius: radius + 1.5)
            ring.lineWidth = 2
            warnColor.setStroke()
            ring.stroke()
        }
        guard showsText else { return }

        let box = r.insetBy(dx: 5, dy: 2)
        let titleLH = Self.lineHeight(Self.titleFont)
        guard box.height >= titleLH - 4, box.width >= 12 else { return }
        let textColor: NSColor = past ? NSColor(white: 0, alpha: 0.45)
            : (Self.luminance(base) > 0.6 ? NSColor(white: 0, alpha: 0.85) : .white)
        let titleAttrs: [NSAttributedString.Key: Any] = [.font: Self.titleFont, .foregroundColor: textColor]
        let timeAttrs: [NSAttributedString.Key: Any] = [
            .font: Self.timeFont, .foregroundColor: textColor.withAlphaComponent(textColor.alphaComponent * 0.75)]
        let title = DayModel.truncate(p.event.title, 200)
        let time = timeSpan(p.event)
        let gap: CGFloat = 5
        let timeW = Self.width(time, Self.timeFont)
        let timeDY = Self.titleFont.ascender - Self.timeFont.ascender // shared baseline

        NSGraphicsContext.saveGraphicsState()
        NSBezierPath(rect: r).setClip()
        let lines = max(1, Int(box.height / titleLH))
        func drawLine(_ text: String, time: String?, at yy: CGFloat) {
            (text as NSString).draw(at: NSPoint(x: box.minX, y: yy), withAttributes: titleAttrs)
            if let time {
                let x = text.isEmpty ? box.minX : box.minX + Self.width(text, Self.titleFont) + gap
                (time as NSString).draw(at: NSPoint(x: x, y: yy + timeDY), withAttributes: timeAttrs)
            }
        }
        if Self.width(title, Self.titleFont) + gap + timeW <= box.width {
            drawLine(title, time: time, at: box.minY) // "ETH hours 11:45–14:15"
        } else if lines >= 2 {
            var yy = box.minY
            for line in Self.wrap(title, font: Self.titleFont, width: box.width, maxLines: lines - 1) {
                drawLine(line, time: nil, at: yy)
                yy += titleLH
            }
            let start = Self.timeFormat.string(from: p.event.start)
            if let t = [time, start].first(where: { Self.width($0, Self.timeFont) <= box.width }) { drawLine("", time: t, at: yy) }
        } else if box.width - timeW - gap >= 30 {
            drawLine(Self.fit(title, font: Self.titleFont, width: box.width - timeW - gap), time: time, at: box.minY)
        } else {
            drawLine(Self.fit(title, font: Self.titleFont, width: box.width), time: nil, at: box.minY)
        }
        NSGraphicsContext.restoreGraphicsState()
    }

    private static func lineHeight(_ font: NSFont) -> CGFloat { ceil(font.ascender - font.descender + font.leading) }
    private static func width(_ s: String, _ font: NSFont) -> CGFloat { (s as NSString).size(withAttributes: [.font: font]).width }

    /// `s`, cut with "…" so it fits `width`.
    static func fit(_ s: String, font: NSFont, width: CGFloat) -> String {
        if Self.width(s, font) <= width { return s }
        var t = s
        while !t.isEmpty && Self.width(t + "…", font) > width { t.removeLast() }
        return t.isEmpty ? "" : t.trimmingCharacters(in: .whitespaces) + "…"
    }

    /// Word-wrapped lines that never split a word. Words that are too long, and leftover text on the last line, end in "…".
    static func wrap(_ text: String, font: NSFont, width: CGFloat, maxLines: Int) -> [String] {
        var rest = text.split(separator: " ").map(String.init)[...]
        var lines: [String] = []
        while let first = rest.first, lines.count < maxLines {
            var line = first
            rest.removeFirst()
            while let next = rest.first, Self.width(line + " " + next, font) <= width {
                line += " " + next
                rest.removeFirst()
            }
            lines.append(line)
        }
        if !rest.isEmpty, let last = lines.popLast() { lines.append(last + " " + rest.joined(separator: " ")) }
        // A word cut before the last line reads worse ("D… W…") than one truncated line ("Deep W…").
        if lines.dropLast().contains(where: { Self.width($0, font) > width }) {
            return [fit(text, font: font, width: width)].filter { !$0.isEmpty }
        }
        return lines.map { fit($0, font: font, width: width) }.filter { !$0.isEmpty }
    }

    private func previewed(_ p: PlacedEvent) -> PlacedEvent {
        guard let preview, preview.id == p.event.id else { return p }
        let e = p.event
        return PlacedEvent(event: BarEvent(id: e.id, title: e.title, start: preview.start, end: preview.end, color: e.color, editable: e.editable),
                           column: p.column, columns: p.columns)
    }

    func timeSpan(_ e: BarEvent) -> String {
        "\(Self.timeFormat.string(from: e.start))–\(Self.timeFormat.string(from: e.end))"
    }

    private static func luminance(_ c: NSColor) -> CGFloat {
        0.299 * c.redComponent + 0.587 * c.greenComponent + 0.114 * c.blueComponent
    }

    // MARK: Mouse: hover, drag to move, drag an edge to resize, drag a pill to edit its event, double-click opens Calendar

    /// AppKit ignores cursor changes from background apps, and Dayline always is one (accessory app, non-activating panel).
    /// shortcut: private SkyLight connection property, looked up at runtime so it is a no-op if it ever disappears;
    /// no public API lets a background app set the cursor. Upgrade if Apple adds one.
    static func allowCursorChangesInBackground() {
        typealias DefaultConnection = @convention(c) () -> Int32
        typealias SetProperty = @convention(c) (Int32, Int32, CFString, CFTypeRef) -> Int32
        let anyImage = UnsafeMutableRawPointer(bitPattern: -2) // RTLD_DEFAULT
        guard let connection = dlsym(anyImage, "_CGSDefaultConnection"),
              let setProperty = dlsym(anyImage, "CGSSetConnectionProperty") else { return }
        let cid = unsafeBitCast(connection, to: DefaultConnection.self)()
        _ = unsafeBitCast(setProperty, to: SetProperty.self)(cid, cid, "SetsCursorInBackground" as CFString, kCFBooleanTrue)
    }

    private func resizeSide(at point: NSPoint) -> Side? {
        let grab: CGFloat = 4
        // The ends first, so the rounded caps of a thin line still resize its height. Flipped: minY is the top.
        if resizableSides.contains(.top), point.y < lineRect.minY + grab { return .top }
        if resizableSides.contains(.bottom), point.y > lineRect.maxY - grab { return .bottom }
        if resizableSides.contains(.left), point.x < lineRect.minX + grab { return .left }
        if resizableSides.contains(.right), point.x > lineRect.maxX - grab { return .right }
        return nil
    }

    /// The editable pill under `point` and what dragging there changes: its top or bottom edge (on pills tall enough
    /// to grab one), or the whole event. Only events that fit in the shown range, so a move can't cut them off.
    private func editTarget(at point: NSPoint) -> (BarEvent, DayModel.EventDrag)? {
        guard editsEvents, let p = placed.last(where: { rect(for: $0).contains(point) }), p.event.editable,
              range.contains(p.event.start), range.contains(p.event.end) else { return nil }
        let r = rect(for: p), grab: CGFloat = 4
        guard r.height >= 16 else { return (p.event, .move) }
        if point.y < r.minY + grab { return (p.event, .start) } // flipped: minY is the top
        if point.y > r.maxY - grab { return (p.event, .end) }
        return (p.event, .move)
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                                       owner: self, userInfo: nil))
    }

    override func mouseMoved(with event: NSEvent) {
        guard case .idle = mouse else { return }
        let point = convert(event.locationInWindow, from: nil)
        if let side = resizeSide(at: point) {
            (side == .top || side == .bottom ? NSCursor.resizeUpDown : NSCursor.resizeLeftRight).set()
            clearHover()
            return
        }
        switch editTarget(at: point)?.1 {
        case .start?, .end?: NSCursor.resizeUpDown.set()
        case .move?: NSCursor.openHand.set()
        case nil: NSCursor.arrow.set()
        }
        let hit = placed.last { rect(for: $0).contains(point) }
        guard hit?.event.id != hovered else { return }
        hovered = hit?.event.id
        if let hit, let window {
            onHover?(hit.event, window.convertToScreen(convert(rect(for: hit), to: nil)))
        } else {
            onHover?(nil, .zero)
        }
    }

    override func mouseExited(with event: NSEvent) {
        if case .idle = mouse { NSCursor.arrow.set() }
        clearHover()
    }

    /// AppKit asks this on right-click and control-click and shows the menu itself.
    override func menu(for event: NSEvent) -> NSMenu? {
        clearHover()
        // The menu's tracking loop swallows the left mouseUp, so a drag in progress ends here, unsaved.
        if case .editing = mouse {
            mouse = .idle
            endEdit()
        }
        return contextMenu?()
    }

    override func mouseDown(with event: NSEvent) {
        if event.clickCount == 2 {
            NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/Calendar.app"))
            return
        }
        clearHover()
        let point = convert(event.locationInWindow, from: nil)
        if let side = resizeSide(at: point) {
            mouse = .resizing
            onResizeBegan?(side)
        } else if let (target, mode) = editTarget(at: point) {
            mouse = .editing(target, mode, point, dragging: false)
        } else {
            mouse = .pressed(NSEvent.mouseLocation)
        }
    }

    override func mouseDragged(with event: NSEvent) {
        switch mouse {
        case .resizing:
            onResizeMoved?()
        case .pressed(let start):
            let m = NSEvent.mouseLocation
            guard hypot(m.x - start.x, m.y - start.y) > 3 else { return }
            mouse = .moving
            onDragBegan?()
            onDragMoved?()
        case .moving:
            onDragMoved?()
        case .editing(let target, let mode, let from, let dragging):
            let point = convert(event.locationInWindow, from: nil)
            if !dragging {
                guard hypot(point.x - from.x, point.y - from.y) > 3 else { return }
                mouse = .editing(target, mode, from, dragging: true)
                (mode == .move ? NSCursor.closedHand : NSCursor.resizeUpDown).set()
            }
            let seconds = Double((point.y - from.y) / content.height) * range.upperBound.timeIntervalSince(range.lowerBound)
            let t = DayModel.dragged(start: target.start, end: target.end, mode: mode, by: seconds,
                                     snapMinutes: snapMinutes, within: range)
            preview = (target.id, t.start, t.end)
            needsDisplay = true
            // The hover card follows the pill and shows the new time.
            if let window, let p = placed.first(where: { $0.event.id == target.id }) {
                let shown = previewed(p)
                hovered = target.id
                onHover?(shown.event, window.convertToScreen(convert(rect(for: shown), to: nil)))
            }
        case .idle:
            break
        }
    }

    override func mouseUp(with event: NSEvent) {
        switch mouse {
        case .resizing: onResizeEnded?()
        case .moving: onDragEnded?()
        case .editing(let target, _, _, dragging: true):
            clearHover()
            if let p = preview, p.start != target.start || p.end != target.end {
                // After this event, so a dialog for the save doesn't run inside mouse handling.
                DispatchQueue.main.async { [weak self] in self?.onEventEdited?(target, p.start, p.end) }
            } else {
                endEdit()
            }
        default: break
        }
        mouse = .idle
        // A resize can end outside the window, where no mouseMoved resets the cursor.
        if !bounds.contains(convert(event.locationInWindow, from: nil)) { NSCursor.arrow.set() }
    }
}
