import Foundation

/// What the live sign beside the closed notch shows: the agents at work, one after another.
public enum WorkingAgents {
    /// Each agent with a working session once, in the user's order.
    public static func list(_ sessions: [Conversation], order: [Agent]) -> [Agent] {
        let working = Set(sessions.filter(\.isBusy).map(\.agent))
        return order.filter(working.contains)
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
