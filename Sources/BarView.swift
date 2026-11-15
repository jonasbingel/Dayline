import AppKit

/// LAUNCH Rhein-Main brand colours and Montserrat (falls back to the system font if it isn't installed).
enum Brand {
    static let navy = NSColor(srgbRed: 0, green: 3 / 255, blue: 35 / 255, alpha: 1)
    static let sky = NSColor(srgbRed: 166 / 255, green: 221 / 255, blue: 1, alpha: 1)
    static func font(_ size: CGFloat, bold: Bool = false) -> NSFont {
        NSFont(name: bold ? "Montserrat-Bold" : "Montserrat-Medium", size: size)
            ?? .systemFont(ofSize: size, weight: bold ? .bold : .medium)
    }
}

/// The day timeline, drawn by hand: hour grid, event blocks, past events greyed, red now-line, hover card.
/// It only redraws when data, time (once a minute) or the hovered event changes.
@MainActor final class BarView: NSView {
    var rounded = false { didSet { needsDisplay = true } }
    var onDragBegan: (() -> Void)?
    var onDragMoved: (() -> Void)?
    var onDragEnded: (() -> Void)?

    private var now = Date()
    private var placed: [PlacedEvent] = []
    private var range: ClosedRange<Date> = Date()...Date().addingTimeInterval(3600)
    private var hovered: PlacedEvent?
    private var dragStart: NSPoint?
    private var dragging = false

    private static let hourFont = Brand.font(9)
    private static let titleFont = Brand.font(10, bold: true)
    private static let timeFont = Brand.font(9)
    private static let pillFont = NSFont.monospacedDigitSystemFont(ofSize: 9, weight: .bold)
    private static let timeFormat: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        return f
    }()

    private let pad: CGFloat = 8
    private let gutter: CGFloat = 30

    override var isFlipped: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    func update(events: [BarEvent], now: Date, startHour: Int, endHour: Int) {
        self.now = now
        range = DayModel.visibleRange(day: now, events: events, startHour: startHour, endHour: endHour, now: now)
        placed = DayModel.layout(events.filter { $0.end > range.lowerBound && $0.start < range.upperBound })
        if let h = hovered { hovered = placed.first { $0.event.id == h.event.id } }
        needsDisplay = true
    }

    func clearHover() {
        if hovered != nil { hovered = nil; needsDisplay = true }
    }

    /// For snapshots: show the hover card for the event with this title.
    func hover(title: String) { hovered = placed.first { $0.event.title == title }; needsDisplay = true }

    // MARK: Geometry

    private func y(_ date: Date) -> CGFloat {
        let total = range.upperBound.timeIntervalSince(range.lowerBound)
        let f = max(0, min(1, date.timeIntervalSince(range.lowerBound) / total))
        return pad + CGFloat(f) * (bounds.height - 2 * pad)
    }

    private func rect(for p: PlacedEvent) -> NSRect {
        let width = (bounds.width - gutter - 4) / CGFloat(p.columns)
        let top = y(p.event.start)
        let bottom = max(y(p.event.end), top + 4)
        return NSRect(x: gutter + width * CGFloat(p.column), y: top, width: width, height: bottom - top)
            .insetBy(dx: 1, dy: 0.5)
    }

    // MARK: Drawing

    override func draw(_ dirtyRect: NSRect) {
        let background = rounded
            ? NSBezierPath(roundedRect: bounds, xRadius: 10, yRadius: 10)
            : NSBezierPath(rect: bounds)
        Brand.navy.withAlphaComponent(0.92).setFill()
        background.fill()
        background.addClip()

        drawHours()
        for p in placed { drawEvent(p) }
        drawNowLine()
        if let h = hovered { drawHoverCard(h) }
    }

    private func drawHours() {
        let cal = Calendar.current
        let hours = max(1, range.upperBound.timeIntervalSince(range.lowerBound) / 3600)
        let step = (bounds.height - 2 * pad) / CGFloat(hours) < 14 ? 2 : 1
        let attrs: [NSAttributedString.Key: Any] = [.font: Self.hourFont, .foregroundColor: Brand.sky.withAlphaComponent(0.7)]
        var hour = range.lowerBound
        var index = 0
        while hour <= range.upperBound {
            let yy = y(hour).rounded()
            Brand.sky.withAlphaComponent(0.12).setFill()
            NSRect(x: gutter - 4, y: yy, width: bounds.width - gutter + 4, height: 1).fill()
            if index % step == 0 {
                var h = cal.component(.hour, from: hour)
                if h == 0 && hour == range.upperBound && hour != range.lowerBound { h = 24 }
                let label = "\(h)" as NSString
                let size = label.size(withAttributes: attrs)
                label.draw(at: NSPoint(x: gutter - 8 - size.width, y: yy - size.height / 2), withAttributes: attrs)
            }
            guard let next = cal.date(byAdding: .hour, value: 1, to: hour) else { break }
            hour = next
            index += 1
        }
    }

    private func drawEvent(_ p: PlacedEvent) {
        let r = rect(for: p)
        let past = p.event.end <= now
        let current = p.event.start <= now && now < p.event.end
        // sRGB fallback: luminance() reads RGB components, which throws on catalog colours like .systemBlue.
        let base = NSColor(cgColor: p.event.color)?.usingColorSpace(.sRGB) ?? NSColor(srgbRed: 0, green: 0.48, blue: 1, alpha: 1)
        let path = NSBezierPath(roundedRect: r, xRadius: 3, yRadius: 3)
        (past ? NSColor(white: 0.55, alpha: 0.3) : base.withAlphaComponent(0.88)).setFill()
        path.fill()
        if current {
            NSColor.white.withAlphaComponent(0.9).setStroke()
            path.lineWidth = 1.5
            path.stroke()
        }

        let box = r.insetBy(dx: 3, dy: 1.5)
        let titleLH = Self.lineHeight(Self.titleFont), timeLH = Self.lineHeight(Self.timeFont)
        guard box.height >= titleLH - 2, box.width >= 10 else { return }
        let textColor: NSColor = past ? NSColor(white: 1, alpha: 0.45) : (Self.luminance(base) > 0.62 ? Brand.navy : .white)

        var time: String?
        if box.height >= titleLH + timeLH {
            let full = timeSpan(p.event), short = Self.timeFormat.string(from: p.event.start)
            time = [full, short].first { Self.width($0, Self.timeFont) <= box.width }
        }
        let maxLines = max(1, Int((box.height - (time == nil ? 0 : timeLH)) / titleLH))
        let lines = Self.wrap(DayModel.truncate(p.event.title, 200), font: Self.titleFont, width: box.width, maxLines: maxLines)

        NSGraphicsContext.saveGraphicsState()
        NSBezierPath(rect: r).setClip()
        var yy = box.minY
        let titleAttrs: [NSAttributedString.Key: Any] = [.font: Self.titleFont, .foregroundColor: textColor]
        for line in lines {
            (line as NSString).draw(at: NSPoint(x: box.minX, y: yy), withAttributes: titleAttrs)
            yy += titleLH
        }
        if let time {
            (time as NSString).draw(at: NSPoint(x: box.minX, y: yy),
                                    withAttributes: [.font: Self.timeFont,
                                                     .foregroundColor: textColor.withAlphaComponent(textColor.alphaComponent * 0.85)])
        }
        NSGraphicsContext.restoreGraphicsState()
    }

    private static func lineHeight(_ font: NSFont) -> CGFloat { ceil(font.ascender - font.descender + font.leading) }
    private static func width(_ s: String, _ font: NSFont) -> CGFloat { (s as NSString).size(withAttributes: [.font: font]).width }

    /// Word-wrapped lines that never split a word. Words that are too long, and leftover text on the last line, end in "…".
    static func wrap(_ text: String, font: NSFont, width: CGFloat, maxLines: Int) -> [String] {
        func fit(_ s: String) -> String {
            if Self.width(s, font) <= width { return s }
            var t = s
            while !t.isEmpty && Self.width(t + "…", font) > width { t.removeLast() }
            return t.isEmpty ? "" : t.trimmingCharacters(in: .whitespaces) + "…"
        }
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
        if lines.dropLast().contains(where: { Self.width($0, font) > width }) { return [fit(text)].filter { !$0.isEmpty } }
        return lines.map(fit).filter { !$0.isEmpty }
    }

    private func drawNowLine() {
        guard range.contains(now) else { return }
        let yy = y(now)
        NSColor.systemRed.setFill()
        NSRect(x: gutter - 2, y: yy - 1, width: bounds.width - gutter + 2, height: 2).fill()

        let label = Self.timeFormat.string(from: now) as NSString
        let attrs: [NSAttributedString.Key: Any] = [.font: Self.pillFont, .foregroundColor: NSColor.white]
        let size = label.size(withAttributes: attrs)
        let pill = NSRect(x: 2, y: yy - size.height / 2 - 1.5, width: gutter - 3, height: size.height + 3)
        NSBezierPath(roundedRect: pill, xRadius: pill.height / 2, yRadius: pill.height / 2).fill()
        label.draw(at: NSPoint(x: pill.midX - size.width / 2, y: pill.minY + 1.5), withAttributes: attrs)
    }

    private func drawHoverCard(_ p: PlacedEvent) {
        let text = NSMutableAttributedString(
            string: DayModel.truncate(p.event.title, 200),
            attributes: [.font: Self.titleFont, .foregroundColor: Brand.navy])
        text.append(NSAttributedString(
            string: "\n" + timeSpan(p.event),
            attributes: [.font: Self.timeFont, .foregroundColor: Brand.navy.withAlphaComponent(0.8)]))
        let width = bounds.width - 8
        let textSize = text.boundingRect(with: NSSize(width: width - 12, height: 120), options: .usesLineFragmentOrigin).size
        let r = rect(for: p)
        var card = NSRect(x: 4, y: r.maxY + 4, width: width, height: min(ceil(textSize.height), 120) + 10)
        if card.maxY > bounds.height - 4 { card.origin.y = max(4, r.minY - 4 - card.height) }
        Brand.sky.setFill()
        NSBezierPath(roundedRect: card, xRadius: 6, yRadius: 6).fill()
        text.draw(with: card.insetBy(dx: 6, dy: 5), options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine])
    }

    private func timeSpan(_ e: BarEvent) -> String {
        "\(Self.timeFormat.string(from: e.start))–\(Self.timeFormat.string(from: e.end))"
    }

    private static func luminance(_ c: NSColor) -> CGFloat {
        0.299 * c.redComponent + 0.587 * c.greenComponent + 0.114 * c.blueComponent
    }

    // MARK: Mouse: hover card, drag to move, double-click opens Calendar

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                                       owner: self, userInfo: nil))
    }

    override func mouseMoved(with event: NSEvent) {
        guard !dragging else { return }
        let point = convert(event.locationInWindow, from: nil)
        let hit = placed.last { rect(for: $0).contains(point) }
        if hit?.event.id != hovered?.event.id {
            hovered = hit
            needsDisplay = true
        }
    }

    override func mouseExited(with event: NSEvent) {
        clearHover()
    }

    override func mouseDown(with event: NSEvent) {
        if event.clickCount == 2 {
            NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/Calendar.app"))
            return
        }
        dragStart = NSEvent.mouseLocation
        dragging = false
    }

    override func mouseDragged(with event: NSEvent) {
        guard let start = dragStart else { return }
        let m = NSEvent.mouseLocation
        if !dragging, hypot(m.x - start.x, m.y - start.y) > 3 {
            dragging = true
            hovered = nil
            needsDisplay = true
            onDragBegan?()
        }
        if dragging { onDragMoved?() }
    }

    override func mouseUp(with event: NSEvent) {
        if dragging { onDragEnded?() }
        dragging = false
        dragStart = nil
    }
}
