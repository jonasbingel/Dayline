import CoreGraphics
import Foundation

// Assert-based self-check for DayModel. Run with: ./build.sh test
@main struct SelfTest {
    static var failures = 0

    static func check(_ ok: Bool, _ what: String, line: Int = #line) {
        if !ok { failures += 1; print("FAIL (line \(line)): \(what)") }
    }

    static func main() {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Europe/Berlin")!
        let day = cal.date(from: DateComponents(year: 2026, month: 11, day: 16, hour: 12))!
        func t(_ h: Int, _ m: Int = 0, dayOffset: Int = 0) -> Date {
            let d = cal.date(byAdding: .day, value: dayOffset, to: day)!
            return cal.date(bySettingHour: h, minute: m, second: 0, of: d)!
        }
        func ev(_ title: String, _ s: Date, _ e: Date) -> BarEvent {
            BarEvent(id: title, title: title, start: s, end: e, color: CGColor(gray: 0.5, alpha: 1))
        }

        // duration
        check(DayModel.duration(23 * 60) == "23 Min", "23 Min")
        check(DayModel.duration(22 * 60 + 1) == "23 Min", "rounds up")
        check(DayModel.duration(5) == "1 Min", "minimum 1 Min")
        check(DayModel.duration(60 * 60) == "1 Std", "1 Std")
        check(DayModel.duration(65 * 60) == "1 Std 5 Min", "1 Std 5 Min")

        // truncate
        check(DayModel.truncate("  ", 10) == "Ohne Titel", "empty title")
        check(DayModel.truncate("Kurz", 10) == "Kurz", "short title unchanged")
        check(DayModel.truncate("Ein sehr langer Titel", 10) == "Ein sehr…", "long title truncated: \(DayModel.truncate("Ein sehr langer Titel", 10))")

        // statusText
        let standup = ev("Standup", t(9), t(9, 30))
        let lunch = ev("Mittag", t(12), t(13))
        let review = ev("Review", t(9, 15), t(10))
        check(DayModel.statusText(now: t(9, 7), events: [standup, lunch]) == "Standup · noch 23 Min", "current event")
        check(DayModel.statusText(now: t(9, 20), events: [review, standup]) == "Standup · noch 10 Min", "overlap picks earliest end")
        check(DayModel.statusText(now: t(10, 55), events: [standup, lunch]) == "Mittag in 1 Std 5 Min", "next event")
        check(DayModel.statusText(now: t(9, 30), events: [standup]) == nil, "end is exclusive, nothing next")
        check(DayModel.statusText(now: t(14), events: []) == nil, "no events")

        // layout
        let a = ev("A", t(9), t(10)), b = ev("B", t(9, 30), t(11)), c = ev("C", t(10), t(10, 30)), d = ev("D", t(12), t(13))
        let placed = DayModel.layout([d, c, b, a])
        func p(_ id: String) -> PlacedEvent { placed.first { $0.event.id == id }! }
        check(placed.count == 4, "all events placed")
        check(p("A").column == 0 && p("A").columns == 2, "A col 0 of 2")
        check(p("B").column == 1 && p("B").columns == 2, "B col 1 of 2")
        check(p("C").column == 0 && p("C").columns == 2, "C reuses col 0")
        check(p("D").column == 0 && p("D").columns == 1, "D alone")
        let triple = DayModel.layout([ev("X", t(9), t(10)), ev("Y", t(9), t(10)), ev("Z", t(9), t(10))])
        check(Set(triple.map(\.column)) == [0, 1, 2] && triple.allSatisfy { $0.columns == 3 }, "three identical events")

        // visibleRange
        let r1 = DayModel.visibleRange(day: day, events: [standup], startHour: 7, endHour: 22, calendar: cal)
        check(r1.lowerBound == t(7) && r1.upperBound == t(22), "default range")
        let early = ev("Early", t(5, 45), t(6, 15)), late = ev("Late", t(22, 10), t(23, 5))
        let r2 = DayModel.visibleRange(day: day, events: [early, late], startHour: 7, endHour: 22, calendar: cal)
        check(r2.lowerBound == t(5) && r2.upperBound == t(0, dayOffset: 1), "expands to whole hours: \(r2)")
        let overnight = ev("Night", t(23, dayOffset: -1), t(1, 30))
        let r3 = DayModel.visibleRange(day: day, events: [overnight], startHour: 7, endHour: 24, calendar: cal)
        check(r3.lowerBound == t(0) && r3.upperBound == t(0, dayOffset: 1), "clamped to today: \(r3)")
        let tomorrow = ev("Tomorrow", t(9, dayOffset: 1), t(10, dayOffset: 1))
        let r4 = DayModel.visibleRange(day: day, events: [tomorrow], startHour: 8, endHour: 18, calendar: cal)
        check(r4.lowerBound == t(8) && r4.upperBound == t(18), "other days ignored")
        let r5 = DayModel.visibleRange(day: day, events: [], startHour: 23, endHour: 23, calendar: cal)
        check(r5.lowerBound < r5.upperBound, "never empty")
        let r6 = DayModel.visibleRange(day: day, events: [], startHour: 7, endHour: 22, now: t(23, 30), calendar: cal)
        check(r6.upperBound == t(0, dayOffset: 1), "late now-line stays visible: \(r6)")
        let r7 = DayModel.visibleRange(day: day, events: [], startHour: 7, endHour: 22, now: t(6, 15), calendar: cal)
        check(r7.lowerBound == t(6) && r7.upperBound == t(22), "early now-line stays visible: \(r7)")
        let r8 = DayModel.visibleRange(day: day, events: [], startHour: 7, endHour: 22, now: t(22), calendar: cal)
        check(r8.upperBound == t(23), "now exactly at end hour widens by one hour: \(r8)")

        print(failures == 0 ? "All self-tests passed." : "\(failures) self-test(s) failed.")
        exit(failures == 0 ? 0 : 1)
    }
}
