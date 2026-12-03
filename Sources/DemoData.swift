import AppKit

/// Sample events for `--demo` and `--snapshot`, so the UI can be tried without calendar access.
enum DemoData {
    static func events(for day: Date) -> [BarEvent] {
        let cal = Calendar.current
        func t(_ h: Int, _ m: Int = 0, _ dayOffset: Int = 0) -> Date {
            let d = cal.date(byAdding: .day, value: dayOffset, to: day)!
            return cal.date(bySettingHour: h, minute: m, second: 0, of: d)!
        }
        let blue = NSColor.systemBlue.cgColor, green = NSColor.systemGreen.cgColor
        let orange = NSColor.systemOrange.cgColor, purple = NSColor.systemPurple.cgColor
        let yellow = NSColor.systemYellow.cgColor
        let items: [(String, Date, Date, CGColor)] = [
            ("Standup", t(8, 30), t(9), blue),
            ("Deep Work: Pitch Deck", t(9, 15), t(11), purple),
            ("Mentor Call", t(10), t(10, 30), orange),
            ("Lunch", t(12), t(13), green),
            ("Build Days Workshop", t(14), t(16), blue),
            ("1:1 Co-Founder", t(15), t(15, 45), yellow),
            ("Gym", t(18), t(19), green),
            ("Kick-Off Winter Batch", t(9, 0, 1), t(10, 0, 1), orange), // tomorrow: only in the menu bar text
        ]
        return items.map { BarEvent(id: $0.0, title: $0.0, start: $0.1, end: $0.2, color: $0.3, editable: true) }
    }
}
