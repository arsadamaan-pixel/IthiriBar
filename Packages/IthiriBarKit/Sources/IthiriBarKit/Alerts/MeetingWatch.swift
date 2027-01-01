import Foundation

/// Decides which meetings to remind of: once for each of the last 5 minutes. Holds no clock
/// and shows nothing, like `TurnWatch`.
public struct MeetingWatch: Sendable {
    public struct Event: Equatable, Sendable {
        public let meeting: AgendaEvent
        public let minutesLeft: Int
    }

    private var saidMinutes: [String: Set<Int>] = [:]

    public init() {}

    public mutating func observe(_ events: [AgendaEvent], now: Date) -> [Event] {
        var reminders: [Event] = []
        var near: Set<String> = []
        for event in events where !event.isAllDay {
            let seconds = event.start.timeIntervalSince(now)
            guard seconds > 0, seconds <= 300 else { continue }
            near.insert(event.id)
            let minute = Int(ceil(seconds / 60))
            if !saidMinutes[event.id, default: []].contains(minute) {
                reminders.append(Event(meeting: event, minutesLeft: minute))
                saidMinutes[event.id, default: []].insert(minute)
            }
        }
        saidMinutes = saidMinutes.filter { near.contains($0.key) }
        return reminders
    }
}
