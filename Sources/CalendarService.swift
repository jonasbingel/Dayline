import AppKit
import EventKit

/// Thin wrapper around EventKit: access, calendar list, and the events the bar shows.
@MainActor final class CalendarService {
    private let store = EKEventStore()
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
        guard !cals.isEmpty else { return [] }
        let predicate = store.predicateForEvents(withStart: from, end: to, calendars: cals)
        return store.events(matching: predicate).compactMap { e in
            guard !e.isAllDay, e.endDate.timeIntervalSince(e.startDate) < 86400,
                  e.status != .canceled, !Self.declined(e) else { return nil }
            return BarEvent(
                // Recurring occurrences share eventIdentifier, so add the start time.
                id: "\(e.eventIdentifier ?? e.calendarItemIdentifier)@\(e.startDate.timeIntervalSince1970)",
                title: e.title ?? "",
                start: e.startDate, end: e.endDate,
                color: (e.calendar.color ?? .systemBlue).cgColor)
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
