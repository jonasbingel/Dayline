import CoreGraphics
import Foundation

/// One timed (non all-day) calendar event, already filtered for display.
struct BarEvent: Equatable {
    let id: String
    let title: String
    let start: Date
    let end: Date
    let color: CGColor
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

    /// The span of `day` the bar shows: the configured hours, widened to whole hours so no event of that day
    /// is cut off and the now-line (if `now` is that day) stays visible.
    static func visibleRange(day: Date, events: [BarEvent], startHour: Int, endHour: Int, now: Date? = nil,
                             calendar: Calendar = .current) -> ClosedRange<Date> {
        let dayStart = calendar.startOfDay(for: day)
        let dayEnd = calendar.date(byAdding: .day, value: 1, to: dayStart)!
        func at(_ hour: Int) -> Date {
            hour >= 24 ? dayEnd : calendar.date(bySettingHour: max(0, hour), minute: 0, second: 0, of: dayStart) ?? dayStart
        }
        func floorHour(_ d: Date) -> Date { calendar.dateInterval(of: .hour, for: d)?.start ?? d }
        func ceilHour(_ d: Date) -> Date {
            let f = floorHour(d)
            return f == d ? d : calendar.date(byAdding: .hour, value: 1, to: f)!
        }

        var lower = at(startHour)
        var upper = at(endHour)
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

    /// Menu bar text: the running event with time left, else the next one with time until it starts.
    static func statusText(now: Date, events: [BarEvent], maxTitle: Int = 24) -> String? {
        if let current = events.filter({ $0.start <= now && now < $0.end }).min(by: { $0.end < $1.end }) {
            return "\(truncate(current.title, maxTitle)) · noch \(duration(current.end.timeIntervalSince(now)))"
        }
        if let next = events.filter({ $0.start > now }).min(by: { $0.start < $1.start }) {
            return "\(truncate(next.title, maxTitle)) in \(duration(next.start.timeIntervalSince(now)))"
        }
        return nil
    }

    /// German short duration, rounded up to whole minutes so "noch 1 Min" shows until the very end.
    static func duration(_ seconds: TimeInterval) -> String {
        let minutes = max(1, Int((seconds / 60).rounded(.up)))
        if minutes < 60 { return "\(minutes) Min" }
        let h = minutes / 60, m = minutes % 60
        return m == 0 ? "\(h) Std" : "\(h) Std \(m) Min"
    }

    static func truncate(_ s: String, _ max: Int) -> String {
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.isEmpty { return "Ohne Titel" }
        return t.count <= max ? t : String(t.prefix(max - 1)).trimmingCharacters(in: .whitespaces) + "…"
    }
}
