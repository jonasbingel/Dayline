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
        func t(_ h: Int, _ m: Int = 0, _ s: Int = 0, dayOffset: Int = 0) -> Date {
            let d = cal.date(byAdding: .day, value: dayOffset, to: day)!
            return cal.date(bySettingHour: h, minute: m, second: s, of: d)!
        }
        func ev(_ title: String, _ s: Date, _ e: Date) -> BarEvent {
            BarEvent(id: title, title: title, start: s, end: e, color: CGColor(gray: 0.5, alpha: 1))
        }

        // duration (English)
        check(DayModel.duration(23 * 60) == "23 min", "23 min")
        check(DayModel.duration(22 * 60 + 1) == "23 min", "rounds up")
        check(DayModel.duration(5) == "1 min", "minimum 1 min")
        check(DayModel.duration(60 * 60) == "1 h", "1 h")
        check(DayModel.duration(65 * 60) == "1 h 5 min", "1 h 5 min")

        // truncate
        check(DayModel.truncate("  ", 10) == "Untitled", "empty title")
        check(DayModel.truncate("Short", 10) == "Short", "short title unchanged")
        check(DayModel.truncate("A very long title", 10) == "A very lo…", "long title truncated: \(DayModel.truncate("A very long title", 10))")

        // statusText
        let standup = ev("Standup", t(9), t(9, 30))
        let lunch = ev("Lunch", t(12), t(13))
        let review = ev("Review", t(9, 15), t(10))
        check(DayModel.statusText(now: t(9, 7), events: [standup, lunch]) == "Standup · 23 min left", "current event")
        check(DayModel.statusText(now: t(9, 20), events: [review, standup]) == "Standup · 10 min left", "overlap picks earliest end")
        check(DayModel.statusText(now: t(10, 55), events: [standup, lunch]) == "Lunch in 1 h 5 min", "next event")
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

        // visibleRange (minutes of the day)
        func range(_ events: [BarEvent], _ s: Int, _ e: Int, now: Date? = nil) -> ClosedRange<Date> {
            DayModel.visibleRange(day: day, events: events, startMinute: s, endMinute: e, now: now, calendar: cal)
        }
        let r1 = range([standup], 7 * 60, 22 * 60)
        check(r1.lowerBound == t(7) && r1.upperBound == t(22), "default range")
        let r1b = range([], 7 * 60 + 30, 21 * 60 + 45)
        check(r1b.lowerBound == t(7, 30) && r1b.upperBound == t(21, 45), "minutes are kept: \(r1b)")
        let early = ev("Early", t(5, 45), t(6, 15)), late = ev("Late", t(22, 10), t(23, 5))
        let r2 = range([early, late], 7 * 60, 22 * 60)
        check(r2.lowerBound == t(5) && r2.upperBound == t(0, dayOffset: 1), "expands to whole hours: \(r2)")
        let overnight = ev("Night", t(23, dayOffset: -1), t(1, 30))
        let r3 = range([overnight], 7 * 60, 24 * 60)
        check(r3.lowerBound == t(0) && r3.upperBound == t(0, dayOffset: 1), "clamped to today: \(r3)")
        let tomorrow = ev("Tomorrow", t(9, dayOffset: 1), t(10, dayOffset: 1))
        let r4 = range([tomorrow], 8 * 60, 18 * 60)
        check(r4.lowerBound == t(8) && r4.upperBound == t(18), "other days ignored")
        let r5 = range([], 23 * 60, 23 * 60)
        check(r5.lowerBound < r5.upperBound, "never empty")
        let r5b = range([], 20 * 60, 8 * 60)
        check(r5b.lowerBound < r5b.upperBound, "end before start never empty: \(r5b)")
        let r6 = range([], 7 * 60, 22 * 60, now: t(23, 30))
        check(r6.upperBound == t(0, dayOffset: 1), "late now-line stays visible: \(r6)")
        let r7 = range([], 7 * 60, 22 * 60, now: t(6, 15))
        check(r7.lowerBound == t(6) && r7.upperBound == t(22), "early now-line stays visible: \(r7)")
        let r8 = range([], 7 * 60, 22 * 60, now: t(22))
        check(r8.upperBound == t(23), "now exactly at end widens by one hour: \(r8)")

        let springForward = cal.date(from: DateComponents(year: 2027, month: 3, day: 28, hour: 12))!
        let dst = DayModel.visibleRange(day: springForward, events: [], startMinute: 7 * 60, endMinute: 22 * 60, calendar: cal)
        check(cal.component(.hour, from: dst.lowerBound) == 7 && cal.component(.hour, from: dst.upperBound) == 22, "DST day keeps clock times: \(dst)")

        // hideUntil
        check(DayModel.hideUntil(.tenMinutes, now: t(9, 7), events: [], calendar: cal) == t(9, 17), "hide 10 min")
        check(DayModel.hideUntil(.oneHour, now: t(9, 7), events: [], calendar: cal) == t(10, 7), "hide 1 h")
        check(DayModel.hideUntil(.endOfEvent, now: t(9, 20), events: [review, standup], calendar: cal) == t(9, 30), "hide until end of current event")
        check(DayModel.hideUntil(.endOfEvent, now: t(11), events: [standup, lunch], calendar: cal) == nil, "no current event")
        check(DayModel.hideUntil(.endOfDay, now: t(9, 7), events: [], calendar: cal) == t(0, dayOffset: 1), "hide until midnight")

        // warnings: ids of events in their warning window
        let w1 = DayModel.warnings(now: t(11, 55), events: [standup, lunch], beforeStart: 300, beforeEnd: nil)
        check(w1 == ["Lunch"], "warn 5 min before start: \(w1)")
        let w2 = DayModel.warnings(now: t(11, 54), events: [lunch], beforeStart: 300, beforeEnd: nil)
        check(w2.isEmpty, "not yet in window")
        let w3 = DayModel.warnings(now: t(12), events: [lunch], beforeStart: 300, beforeEnd: nil)
        check(w3.isEmpty, "start warning ends when the event starts")
        let w4 = DayModel.warnings(now: t(12, 56), events: [lunch], beforeStart: 300, beforeEnd: 300)
        check(w4 == ["Lunch"], "warn 5 min before end")
        let w5 = DayModel.warnings(now: t(13), events: [lunch], beforeStart: nil, beforeEnd: 300)
        check(w5.isEmpty, "end warning ends with the event")
        let w6 = DayModel.warnings(now: t(12, 56), events: [lunch], beforeStart: 300, beforeEnd: nil)
        check(w6.isEmpty, "end warning off")

        // crossings: events that started / ended in (from, to]
        let x1 = DayModel.crossings(events: [standup, lunch], from: t(8, 59, 30), to: t(9, 0, 30))
        check(x1.started.map(\.id) == ["Standup"] && x1.ended.isEmpty, "standup started")
        let x2 = DayModel.crossings(events: [standup, review], from: t(9, 29, 30), to: t(9, 30, 30))
        check(x2.ended.map(\.id) == ["Standup"] && x2.started.isEmpty, "standup ended")
        let x3 = DayModel.crossings(events: [standup], from: t(9), to: t(9, 1))
        check(x3.started.isEmpty, "start exactly at from is not counted again")

        // frame: where the line's window goes on a display's visible frame
        let vf = CGRect(x: 0, y: 0, width: 1000, height: 800)
        let size = CGSize(width: 36, height: 500)
        let fr1 = DayModel.frame(edge: .right, size: size, origin: nil, in: vf)
        check(fr1 == CGRect(x: 964, y: 150, width: 36, height: 500), "docked right, centred, keeps its height: \(fr1)")
        let fr2 = DayModel.frame(edge: .left, size: size, origin: CGPoint(x: 964, y: 20), in: vf)
        check(fr2 == CGRect(x: 0, y: 20, width: 36, height: 500), "docked left keeps the saved height position: \(fr2)")
        let fr3 = DayModel.frame(edge: .free, size: size, origin: CGPoint(x: 400, y: 100), in: vf)
        check(fr3.origin == CGPoint(x: 400, y: 100), "free keeps its origin: \(fr3)")
        let fr4 = DayModel.frame(edge: .free, size: size, origin: CGPoint(x: 2400, y: 100), in: vf)
        check(fr4.origin == CGPoint(x: 884, y: 150), "origin on another display is ignored: \(fr4)")
        let fr5 = DayModel.frame(edge: .right, size: CGSize(width: 36, height: 1200), origin: CGPoint(x: 964, y: 600), in: vf)
        check(fr5 == CGRect(x: 964, y: 0, width: 36, height: 800), "taller than the display: clamped to fit: \(fr5)")
        let fr6 = DayModel.frame(edge: .free, size: size, origin: CGPoint(x: 990, y: 790), in: vf)
        check(fr6.maxX == 1000 && fr6.maxY == 800, "pulled back onto the display: \(fr6)")

        // hex colours for the warning ring
        let c1 = DayModel.rgb(hex: "#FF8000")
        check(c1?.red == 1 && c1?.green == Double(0x80) / 255 && c1?.blue == 0, "parses #RRGGBB: \(String(describing: c1))")
        check(DayModel.rgb(hex: " 0a84ff ") != nil, "accepts lowercase, no #, whitespace")
        for bad in ["", "#", "#FFF", "#GGGGGG", "#FF80001", "FF 800"] {
            check(DayModel.rgb(hex: bad) == nil, "rejects \"\(bad)\"")
        }
        check(DayModel.hex(red: 1, green: Double(0x80) / 255, blue: 0) == "#FF8000", "formats #RRGGBB")
        check(DayModel.hex(red: 1.2, green: -0.1, blue: 0.5) == "#FF0080", "clamps and rounds")
        let c2 = DayModel.rgb(hex: "0a84ff")!
        check(DayModel.hex(red: c2.red, green: c2.green, blue: c2.blue) == "#0A84FF", "round trip normalizes")

        // dragged: new times for an event dragged on the line, snapped to the grid and kept inside the visible range
        let span = t(7)...t(22)
        func drag(_ s: Date, _ e: Date, _ mode: DayModel.EventDrag, _ minutes: Double, snap: Int = 15) -> [Date] {
            let r = DayModel.dragged(start: s, end: e, mode: mode, by: minutes * 60, snapMinutes: snap, within: span, calendar: cal)
            return [r.start, r.end]
        }
        check(drag(t(9), t(9, 30), .move, 22) == [t(9, 15), t(9, 45)], "move snaps the start and keeps the length")
        check(drag(t(9, 7), t(9, 37), .move, 1, snap: 5) == [t(9, 10), t(9, 40)], "off-grid start lands on the grid")
        check(drag(t(9), t(9, 30), .move, -180) == [t(7), t(7, 30)], "move stops at the top of the range")
        check(drag(t(21), t(21, 50), .move, 60) == [t(21, 10), t(22)], "move stops at the bottom of the range")
        check(drag(t(9), t(10), .end, 38) == [t(9), t(10, 45)], "end edge snaps")
        check(drag(t(9), t(10), .end, -120) == [t(9), t(9, 15)], "end keeps one grid step of length")
        check(drag(t(9), t(10), .start, -50) == [t(8, 15), t(10)], "start edge snaps")
        check(drag(t(9), t(10), .start, 120) == [t(9, 45), t(10)], "start keeps one grid step of length")
        check(drag(t(9), t(9, 5), .start, 4) == [t(9), t(9, 5)], "short event: start never passes its end")
        check(drag(t(9), t(9, 5), .end, -4) == [t(9), t(9, 5)], "short event keeps its length")
        check(drag(t(9), t(10), .start, -200) == [t(7), t(10)], "start stops at the top of the range")
        check(drag(t(9), t(10), .end, 900) == [t(9), t(22)], "end stops at the bottom of the range")
        check(drag(t(9), t(10), .move, 4) == [t(9), t(10)], "small drag snaps back to the old time")
        for mode in [DayModel.EventDrag.move, .start, .end] {
            check(drag(t(9, 7), t(9, 37), mode, 0) == [t(9, 7), t(9, 37)], "off-grid event dropped where it was stays put (\(mode))")
            check(drag(t(9, 7), t(9, 37), mode, -2) == [t(9, 7), t(9, 37)], "off-grid event that snaps to its own grid time stays put (\(mode))")
        }
        check(drag(t(9, 7), t(9, 37), .move, 10) == [t(9, 15), t(9, 45)], "off-grid event moved to the next cell snaps")
        let dstDay = cal.date(from: DateComponents(year: 2027, month: 3, day: 28, hour: 12))!
        func spring(_ h: Int, _ m: Int) -> Date { cal.date(bySettingHour: h, minute: m, second: 0, of: dstDay)! }
        let d1 = DayModel.dragged(start: spring(9, 0), end: spring(9, 30), mode: .move, by: 20 * 60, snapMinutes: 15,
                                  within: spring(7, 0)...spring(22, 0), calendar: cal)
        check(d1.start == spring(9, 15), "DST day snaps to clock times: \(d1)")

        print(failures == 0 ? "All self-tests passed." : "\(failures) self-test(s) failed.")
        exit(failures == 0 ? 0 : 1)
    }
}
