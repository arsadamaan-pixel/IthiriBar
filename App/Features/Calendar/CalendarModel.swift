import AppKit
import EventKit
import Observation
import IthiriBarKit

@Observable
final class CalendarModel {
    enum Access { case off, asking, allowed, refused }
    nonisolated struct Choice: Identifiable, Sendable {
        let id: String
        let title: String
        let account: String
        let kind: String
        let color: CGColor?
    }

    var isEnabled = false {
        didSet {
            guard isEnabled != oldValue else { return }
            if isEnabled { enable() } else { forget() }
        }
    }
    var hidden: Set<String> = [] { didSet { tick(now: Date()) } }
    private(set) var access: Access = .off
    private(set) var calendars: [Choice] = []
    private(set) var agenda = Agenda(events: [], now: Date(), calendar: .current)
    @ObservationIgnored private var store: EKEventStore?
    @ObservationIgnored private var events: [AgendaEvent] = []
    @ObservationIgnored private var observer: NSObjectProtocol?
    @ObservationIgnored private var generation = 0
    @ObservationIgnored private var reading = false
    @ObservationIgnored private var pending = false
    var shownEvents: [AgendaEvent] { events.filter { !hidden.contains($0.calendarID) } }

    private func enable() {
        generation += 1
        let version = generation
        let store = EKEventStore()
        self.store = store
        access = .asking
        Task { [self] in
            let allowed = (try? await store.requestFullAccessToEvents()) ?? false
            guard isEnabled, generation == version else { return }
            access = allowed ? .allowed : .refused
            guard allowed else { return }
            observer = NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: store, queue: .main) { [weak self] _ in
                Task { @MainActor in self?.refresh() }
            }
            refresh()
        }
    }

    private func forget() {
        generation += 1
        if let observer { NotificationCenter.default.removeObserver(observer) }
        observer = nil
        store = nil
        events = []
        calendars = []
        access = .off
        pending = false
        tick(now: Date())
    }

    func refresh() {
        let isGranted = EKEventStore.authorizationStatus(for: .event) == .fullAccess
        if access == .refused, isGranted {
            enable()
            return
        }
        if access == .allowed, !isGranted {
            forget()
            access = .refused
            return
        }
        guard access == .allowed, let store else { return }
        guard !reading else { pending = true; return }
        reading = true
        let version = generation
        // The store may be read from any thread, and one reading runs at a time.
        nonisolated(unsafe) let source = store
        Task {
            let read = await Self.read(source)
            reading = false
            if version == generation {
                (calendars, events) = read
                tick(now: .now)
            }
            if pending { pending = false; refresh() }
        }
    }

    /// Away from the main thread: a large calendar would hold up the opening panel.
    @concurrent nonisolated private static func read(_ store: EKEventStore) async -> ([Choice], [AgendaEvent]) {
        let calendars = store.calendars(for: .event).map { calendar in
            let source = calendar.source.title
            let text = (source + " " + calendar.title).lowercased()
            let kind = text.contains("google") || text.contains("gmail") ? "Google" : text.contains("icloud") ? "Apple" : source
            return Choice(id: calendar.calendarIdentifier, title: calendar.title, account: source, kind: kind, color: calendar.cgColor)
        }
        let start = Calendar.current.startOfDay(for: Date())
        let end = Calendar.current.date(byAdding: .day, value: 31, to: start) ?? start
        let predicate = store.predicateForEvents(withStart: start, end: end, calendars: nil)
        let events = store.events(matching: predicate).filter { $0.attendees?.first(where: { $0.isCurrentUser })?.participantStatus != .declined }.map { event in
            AgendaEvent(id: "\(event.eventIdentifier ?? "")-\(event.startDate.timeIntervalSince1970)", title: event.title ?? "", start: event.startDate, end: event.endDate, isAllDay: event.isAllDay, account: event.calendar.source.title, calendarID: event.calendar.calendarIdentifier, link: MeetingLink.find(in: [event.url?.absoluteString, event.location, event.notes]))
        }
        return (calendars, events)
    }

    func tick(now: Date) {
        agenda = Agenda(events: shownEvents, now: now, calendar: .current)
    }
    func color(of calendarID: String) -> CGColor? { calendars.first { $0.id == calendarID }?.color }
    static func openAccounts() { if let url = URL(string: "x-apple.systempreferences:com.apple.Internet-Accounts-Settings.extension") { NSWorkspace.shared.open(url) } }
    static func openPrivacy() { if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars") { NSWorkspace.shared.open(url) } }
}
