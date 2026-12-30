import Foundation

public struct AgendaEvent: Identifiable, Equatable, Sendable {
    public let id: String
    public let title: String
    public let start: Date
    public let end: Date
    public let isAllDay: Bool
    public let account: String
    public let calendarID: String
    public let link: URL?
    public init(id: String, title: String, start: Date, end: Date, isAllDay: Bool, account: String, calendarID: String, link: URL? = nil) {
        self.id = id; self.title = title; self.start = start; self.end = end; self.isAllDay = isAllDay
        self.account = account; self.calendarID = calendarID; self.link = link
    }
}
/// The next meeting, and what comes after it day by day.
public struct Agenda: Sendable {
    public struct Day: Identifiable, Sendable {
        public var id: Date { day }
        public let day: Date
        public let events: [AgendaEvent]
    }
    public let next: AgendaEvent?
    public let days: [Day]
    public init(events: [AgendaEvent], now: Date, calendar: Calendar, days: Int = 30) {
        let today = calendar.startOfDay(for: now)
        let end = calendar.date(byAdding: .day, value: max(0, days) + 1, to: today) ?? today
        let remaining = events.filter { $0.end > now && $0.start < end }
        next = remaining.filter { !$0.isAllDay }.min { $0.start < $1.start }
        let nextEvent = next
        self.days = (0...max(0, days)).compactMap { offset in
            guard let day = calendar.date(byAdding: .day, value: offset, to: today),
                  let tomorrow = calendar.date(byAdding: .day, value: 1, to: day) else { return nil }
            let items = remaining.filter { $0 != nextEvent && $0.start < tomorrow && $0.end > day }.sorted {
                if $0.isAllDay != $1.isAllDay { return $0.isAllDay }
                return $0.start < $1.start
            }
            return Day(day: day, events: items)
        }
    }
}
/// The link of a video call in an event's text. The whole host is compared, since anyone can
/// send an invitation with an address that only looks like a known service.
public enum MeetingLink {
    public static func find(in texts: [String?]) -> URL? {
        let hosts = ["meet.google.com", "zoom.us", "zoom.com", "teams.microsoft.com", "teams.live.com", "webex.com", "whereby.com", "meet.jit.si"]
        let pattern = #"https://[^\s<>\"']+"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive) else { return nil }
        for text in texts.compactMap({ $0 }) {
            for match in regex.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
                guard let range = Range(match.range, in: text) else { continue }
                let candidate = String(text[range]).trimmingCharacters(in: CharacterSet(charactersIn: ".,;:!?)]}"))
                guard let url = URL(string: candidate), let parts = URLComponents(url: url, resolvingAgainstBaseURL: false),
                      parts.user == nil, parts.password == nil, let host = parts.host?.lowercased(),
                      hosts.contains(where: { host == $0 || host.hasSuffix("." + $0) }) else { continue }
                return url
            }
        }
        return nil
    }
}
