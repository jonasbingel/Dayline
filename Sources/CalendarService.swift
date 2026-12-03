import AppKit
import EventKit

/// Thin wrapper around EventKit: access, calendar list, and the events the bar shows.
@MainActor final class CalendarService {
    private let store = EKEventStore()
    /// The last fetched events by `BarEvent` id, so a dragged pill saves its exact occurrence of a repeating event.
    private var fetched: [String: EKEvent] = [:]
    var onChange: (() -> Void)?

    init() {
        NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: store, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.onChange?() }
        }
    }

    var status: EKAuthorizationStatus { EKEventStore.authorizationStatus(for: .event) }
    var hasAccess: Bool { status == .fullAccess }

    func requestAccess(_ done: @escaping (Bool) -> Void) {
        if hasAccess { done(true); return }
        store.requestFullAccessToEvents { granted, _ in
            DispatchQueue.main.async { done(granted) }
        }
    }

    func calendars() -> [EKCalendar] {
        hasAccess ? store.calendars(for: .event) : []
    }

    /// Timed events in [from, to) from all calendars not in `disabled`.
    /// Skips all-day events (and timed ones of 24 h or more, which Calendar.app also shows as all-day), cancelled and declined events.
    func events(from: Date, to: Date, disabled: Set<String>) -> [BarEvent] {
        let cals = calendars().filter { !disabled.contains($0.calendarIdentifier) }
        fetched = [:]
        guard !cals.isEmpty else { return [] }
        let predicate = store.predicateForEvents(withStart: from, end: to, calendars: cals)
        return store.events(matching: predicate).compactMap { e in
            guard !e.isAllDay, e.endDate.timeIntervalSince(e.startDate) < 86400,
                  e.status != .canceled, !Self.declined(e) else { return nil }
            // Recurring occurrences share eventIdentifier, so add the start time.
            let id = "\(e.eventIdentifier ?? e.calendarItemIdentifier)@\(e.startDate.timeIntervalSince1970)"
            fetched[id] = e
            return BarEvent(
                id: id,
                title: e.title ?? "",
                start: e.startDate, end: e.endDate,
                color: (e.calendar.color ?? .systemBlue).cgColor,
                editable: e.calendar.allowsContentModifications)
        }
    }

    /// What the save dialog asks about, or nil if the event no longer exists.
    /// `organizer`: the user organizes it, or nobody does (no attendees).
    func details(id: String) -> (repeats: Bool, hasAttendees: Bool, organizer: Bool)? {
        guard let e = fetched[id], e.refresh() else { return nil }
        return (e.hasRecurrenceRules, e.hasAttendees, e.organizer?.isCurrentUser ?? true)
    }

    /// Moves an event to new times. `future`: this occurrence and all later ones of a repeating event.
    /// The calendar server decides whether attendees are notified; EventKit has no say in it.
    func save(id: String, start: Date, end: Date, future: Bool) throws {
        guard let e = fetched[id], e.refresh() else {
            throw NSError(domain: "Dayline", code: 1, userInfo: [NSLocalizedDescriptionKey: "The event no longer exists."])
        }
        e.startDate = start
        e.endDate = end
        do {
            try store.save(e, span: future ? .futureEvents : .thisEvent, commit: true)
        } catch {
            e.rollback()
            throw error
        }
    }

    private static func declined(_ e: EKEvent) -> Bool {
        e.attendees?.first(where: \.isCurrentUser)?.participantStatus == .declined
    }

    static func openPrivacySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars") {
            NSWorkspace.shared.open(url)
        }
    }
}
