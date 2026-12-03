import CoreGraphics
import Foundation

/// Where the line sits on its display: docked to the left or right edge, or free.
enum Edge: String { case left, right, free }

/// One timed (non all-day) calendar event, already filtered for display.
struct BarEvent: Equatable {
    let id: String
    let title: String
    let start: Date
    let end: Date
    let color: CGColor
    /// Its calendar allows changes, so it can be dragged when editing is on.
    var editable = false
}

/// An event with its column inside a cluster of overlapping events.
struct PlacedEvent: Equatable {
    let event: BarEvent
    let column: Int
    let columns: Int
}

/// Pure logic shared by the bar and the menu bar text. No AppKit, so the self-test can compile it alone.
enum DayModel {
    /// Side-by-side columns for overlapping events, like the day view in Calendar.app.
    static func layout(_ events: [BarEvent]) -> [PlacedEvent] {
        let sorted = events.sorted { ($0.start, $0.end) < ($1.start, $1.end) }
        var result: [PlacedEvent] = []
        var cluster: [(BarEvent, Int)] = []
        var columnEnds: [Date] = []
        var clusterEnd = Date.distantPast

        func flush() {
            result += cluster.map { PlacedEvent(event: $0.0, column: $0.1, columns: columnEnds.count) }
            cluster = []
            columnEnds = []
        }

        for event in sorted {
            if event.start >= clusterEnd { flush() }
            if let free = columnEnds.firstIndex(where: { $0 <= event.start }) {
                columnEnds[free] = event.end
                cluster.append((event, free))
            } else {
                columnEnds.append(event.end)
                cluster.append((event, columnEnds.count - 1))
            }
            clusterEnd = max(clusterEnd, event.end)
        }
        flush()
        return result
    }

    /// The span of `day` the bar shows: the configured start/end (minutes after midnight, 1440 = next midnight),
    /// widened to whole hours so no event of that day is cut off and the now-line (if `now` is that day) stays visible.
    static func visibleRange(day: Date, events: [BarEvent], startMinute: Int, endMinute: Int, now: Date? = nil,
                             calendar: Calendar = .current) -> ClosedRange<Date> {
        let dayStart = calendar.startOfDay(for: day)
        let dayEnd = calendar.date(byAdding: .day, value: 1, to: dayStart)!
        func at(_ minute: Int) -> Date {
            // Clock time, not elapsed minutes, so DST change days keep 07:00 at 07:00.
            minute >= 1440 ? dayEnd
                : calendar.date(bySettingHour: max(0, minute) / 60, minute: max(0, minute) % 60, second: 0, of: dayStart) ?? dayStart
        }
        func floorHour(_ d: Date) -> Date { calendar.dateInterval(of: .hour, for: d)?.start ?? d }
        func ceilHour(_ d: Date) -> Date {
            let f = floorHour(d)
            return f == d ? d : calendar.date(byAdding: .hour, value: 1, to: f)!
        }

        var lower = at(startMinute)
        var upper = at(endMinute)
        for e in events where e.end > dayStart && e.start < dayEnd {
            lower = min(lower, floorHour(max(e.start, dayStart)))
            upper = max(upper, min(ceilHour(min(e.end, dayEnd)), dayEnd))
        }
        if let now, now >= dayStart, now < dayEnd {
            lower = min(lower, floorHour(now))
            upper = max(upper, min(ceilHour(now.addingTimeInterval(1)), dayEnd))
        }
        if upper <= lower { upper = min(dayEnd, lower.addingTimeInterval(3600)) }
        if upper <= lower { lower = upper.addingTimeInterval(-3600) }
        return lower...upper
    }

    /// The running event; with overlaps, the one that ends first.
    static func currentEvent(now: Date, events: [BarEvent]) -> BarEvent? {
        events.filter { $0.start <= now && now < $0.end }.min { $0.end < $1.end }
    }

    /// The line's window frame on a display's visible frame `vf`: docked lines snap to the edge, the saved origin keeps
    /// the vertical position (and the horizontal one when free) if it lies on this display, and the size is clamped to fit.
    static func frame(edge: Edge, size: CGSize, origin: CGPoint?, in vf: CGRect) -> CGRect {
        let w = min(size.width, vf.width), h = min(size.height, vf.height)
        let saved = origin.flatMap { vf.contains($0) ? $0 : nil }
        let x = switch edge {
        case .left: vf.minX
        case .right: vf.maxX - w
        case .free: saved?.x ?? vf.maxX - w - 80 // off-centre, so it doesn't cover the centred settings window
        }
        let y = saved?.y ?? vf.midY - h / 2
        return CGRect(x: min(max(x, vf.minX), vf.maxX - w), y: min(max(y, vf.minY), vf.maxY - h), width: w, height: h)
    }

    /// Menu bar text: the running event with time left, else the next one with time until it starts.
    static func statusText(now: Date, events: [BarEvent], maxTitle: Int = 24) -> String? {
        if let current = currentEvent(now: now, events: events) {
            return "\(truncate(current.title, maxTitle)) · \(duration(current.end.timeIntervalSince(now))) left"
        }
        if let next = events.filter({ $0.start > now }).min(by: { $0.start < $1.start }) {
            return "\(truncate(next.title, maxTitle)) in \(duration(next.start.timeIntervalSince(now)))"
        }
        return nil
    }

    enum HideOption {
        case tenMinutes, oneHour, endOfEvent, endOfDay
    }

    /// When a "Hide Line" snooze ends. Nil for "end of event" when no event is running.
    static func hideUntil(_ option: HideOption, now: Date, events: [BarEvent], calendar: Calendar = .current) -> Date? {
        switch option {
        case .tenMinutes: return now.addingTimeInterval(10 * 60)
        case .oneHour: return now.addingTimeInterval(60 * 60)
        case .endOfEvent: return currentEvent(now: now, events: events)?.end
        case .endOfDay: return calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now))
        }
    }

    /// Ids of events in a warning window: `beforeStart` seconds before they start, or `beforeEnd` seconds before they end.
    static func warnings(now: Date, events: [BarEvent], beforeStart: TimeInterval?, beforeEnd: TimeInterval?) -> Set<String> {
        Set(events.filter { e in
            if let lead = beforeStart, e.start.addingTimeInterval(-lead) <= now, now < e.start { return true }
            if let lead = beforeEnd, e.end.addingTimeInterval(-lead) <= now, now < e.end, e.start <= now { return true }
            return false
        }.map(\.id))
    }

    /// Events that started or ended in the interval (from, to], for the start/end flash.
    static func crossings(events: [BarEvent], from: Date, to: Date) -> (started: [BarEvent], ended: [BarEvent]) {
        (events.filter { from < $0.start && $0.start <= to }, events.filter { from < $0.end && $0.end <= to })
    }

    /// What dragging an event changes: both times, or only its start or end edge.
    enum EventDrag { case move, start, end }

    /// New times for an event dragged on the line by `delta` seconds. The dragged times snap to `snapMinutes` of clock
    /// time and stay inside `bounds`; a move keeps the length, an edge keeps at least one grid step (or the old length if shorter).
    static func dragged(start: Date, end: Date, mode: EventDrag, by delta: TimeInterval, snapMinutes: Int,
                        within bounds: ClosedRange<Date>, calendar: Calendar = .current) -> (start: Date, end: Date) {
        let step = TimeInterval(max(1, snapMinutes) * 60)
        func snap(_ d: Date) -> Date {
            // From midnight, so the grid is :00, :15, …; DST shifts are whole hours (or half), so it stays on clock times.
            let midnight = calendar.startOfDay(for: d)
            return midnight.addingTimeInterval((d.timeIntervalSince(midnight) / step).rounded() * step)
        }
        /// `d` moved by `delta` and snapped; `d` itself while that snaps to the same grid time as `d`, so an off-grid
        /// event dropped where it was (or nudged within its grid step) isn't changed.
        func target(_ d: Date) -> Date {
            let t = snap(d.addingTimeInterval(delta))
            return t == snap(d) ? d : t
        }
        let length = end.timeIntervalSince(start)
        let minLength = min(step, length)
        switch mode {
        case .move:
            var s = max(target(start), bounds.lowerBound)
            if s.addingTimeInterval(length) > bounds.upperBound { s = bounds.upperBound.addingTimeInterval(-length) }
            return (s, s.addingTimeInterval(length))
        case .start:
            let s = min(max(target(start), bounds.lowerBound), end.addingTimeInterval(-minLength))
            return (s, end)
        case .end:
            let e = max(min(target(end), bounds.upperBound), start.addingTimeInterval(minLength))
            return (start, e)
        }
    }

    /// English short duration, rounded up to whole minutes so "1 min left" shows until the very end.
    static func duration(_ seconds: TimeInterval) -> String {
        let minutes = max(1, Int((seconds / 60).rounded(.up)))
        if minutes < 60 { return "\(minutes) min" }
        let h = minutes / 60, m = minutes % 60
        return m == 0 ? "\(h) h" : "\(h) h \(m) min"
    }

    /// "#RRGGBB" (the # and case optional) as components 0...1, or nil if it isn't exactly six hex digits.
    static func rgb(hex: String) -> (red: Double, green: Double, blue: Double)? {
        var s = Substring(hex.trimmingCharacters(in: .whitespaces))
        if s.hasPrefix("#") { s = s.dropFirst() }
        guard s.count == 6, s.allSatisfy(\.isHexDigit), let v = UInt32(s, radix: 16) else { return nil }
        return (Double(v >> 16 & 0xFF) / 255, Double(v >> 8 & 0xFF) / 255, Double(v & 0xFF) / 255)
    }

    static func hex(red: Double, green: Double, blue: Double) -> String {
        "#" + [red, green, blue].map { String(format: "%02X", Int((min(max($0, 0), 1) * 255).rounded())) }.joined()
    }

    static func truncate(_ s: String, _ max: Int) -> String {
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.isEmpty { return "Untitled" }
        return t.count <= max ? t : String(t.prefix(max - 1)).trimmingCharacters(in: .whitespaces) + "…"
    }
}
