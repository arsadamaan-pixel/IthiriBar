import Foundation

/// What the live sign beside the closed notch shows, one after another.
public enum WorkingAgents {
    public enum Turn: Equatable, Sendable { case limits(Agent), session(Conversation) }

    /// For each agent at work, in the user's order, its limits and then its running sessions.
    /// While all rest, the limits of one: the first with an open session, else with figures.
    public static func turns(_ snapshot: Snapshot, order: [Agent]) -> [Turn] {
        let running = snapshot.conversations.filter { $0.isBusy || $0.isWaiting }
        let turns = order.flatMap { agent -> [Turn] in
            let own = running.filter { $0.agent == agent }
            return own.isEmpty ? [] : [.limits(agent)] + own.map(Turn.session)
        }
        guard turns.isEmpty else { return turns }
        let resting = order.first { agent in snapshot.conversations.contains { $0.agent == agent } }
            ?? order.first { !snapshot.limits(for: $0).isEmpty } ?? order.first
        return resting.map { [.limits($0)] } ?? []
    }

    /// The short window and the weekly one. The first of each kind: a provider lists the one
    /// for all its models first.
    public static func limits(of agent: Agent, in snapshot: Snapshot, at now: Date) -> (short: UsageLimit?, weekly: UsageLimit?) {
        guard !snapshot.isStale(agent, at: now) else { return (nil, nil) }
        let current = snapshot.limits(for: agent).filter { !$0.hasRolledOver(by: now) }
        return (current.first { $0.title.hasPrefix("5h") || $0.title.hasPrefix("Current") },
                current.first { $0.title.hasPrefix("Weekly") })
    }
}
