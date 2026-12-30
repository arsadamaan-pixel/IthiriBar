import Foundation

/// Decides from two readings of the sessions who has finished a turn and who waits for the
/// user. Holds no clock and shows nothing, like `UsageWatch`.
public struct TurnWatch: Sendable {
    public enum Kind: Equatable, Sendable { case finished, needsYou }
    public struct Event: Equatable, Sendable {
        public let session: Conversation
        public let kind: Kind
    }
    private struct Key: Hashable, Sendable { let agent: Agent; let id: String }
    private struct State: Sendable { var started: Date?; var waiting: Bool }
    private let shortest: TimeInterval
    private var states: [Key: State] = [:]
    public init(shortest: TimeInterval = 10) { self.shortest = shortest }
    public mutating func observe(_ sessions: [Conversation], now: Date) -> [Event] {
        var events: [Event] = []
        var seen: Set<Key> = []
        for session in sessions {
            let key = Key(agent: session.agent, id: session.id)
            seen.insert(key)
            // Seen for the first time: whatever it does now is not news.
            guard var state = states[key] else {
                states[key] = State(started: session.isBusy ? now : nil, waiting: session.isWaiting)
                continue
            }
            if session.isWaiting && !state.waiting { events.append(Event(session: session, kind: .needsYou)) }
            state.waiting = session.isWaiting
            if session.isBusy {
                if state.started == nil { state.started = now }
            } else if !session.isWaiting {
                if let start = state.started, !session.wasAborted,
                   (session.agent == .claude || session.agent == .codex), now.timeIntervalSince(start) >= shortest {
                    events.append(Event(session: session, kind: .finished))
                }
                state.started = nil
            }
            states[key] = state
        }
        states = states.filter { seen.contains($0.key) }
        return events
    }
}
