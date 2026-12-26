import Foundation

/// Everything one read of the agents' files produced. The app publishes it, writes it for
/// the widget, and the views draw it; nothing downstream reads a file.
public struct Snapshot: Equatable, Codable, Sendable {
    public var limits: [UsageLimit]
    public var conversations: [Conversation]
    /// When each agent's numbers were last written. A figure is only as fresh as the last
    /// time that agent ran - Codex writes its limits mid-session and not otherwise.
    public var lastWritten: [Agent: Date]
    /// When this snapshot was taken.
    public var readAt: Date
    /// What asking each agent's account gave: when it last answered, or why it did not.
    public var accounts: [Agent: AccountStatus]
    /// What each agent holds against running out: a prepaid balance, or an unlimited
    /// allowance. Not a window, so it is drawn beside the agent's name and not as a row.
    public var credits: [Agent: Credits]
    /// Whose figures each agent's are: the plan.
    public var identities: [Agent: Identity]
    /// The model and effort an agent was last used with, for while none of its sessions run.
    public var lastModels: [Agent: String]

    public init(limits: [UsageLimit] = [], conversations: [Conversation] = [],
                lastWritten: [Agent: Date] = [:], readAt: Date = .now,
                accounts: [Agent: AccountStatus] = [:], credits: [Agent: Credits] = [:],
                identities: [Agent: Identity] = [:], lastModels: [Agent: String] = [:]) {
        self.limits = limits
        self.conversations = conversations
        self.lastWritten = lastWritten
        self.readAt = readAt
        self.accounts = accounts
        self.credits = credits
        self.identities = identities
        self.lastModels = lastModels
    }

    /// Folds one agent's reading in: its windows, its balance, and when it was written.
    public mutating func take(_ reading: Reading, for agent: Agent) {
        limits += reading.limits
        if let credits = reading.credits { self.credits[agent] = credits }
        if !reading.identity.isEmpty {
            identities[agent] = (identities[agent] ?? Identity()).merged(with: reading.identity)
        }
        if let written = reading.written { lastWritten[agent] = written }
    }

    public var isEmpty: Bool { limits.isEmpty && conversations.isEmpty }

    public func limits(for agent: Agent) -> [UsageLimit] { limits.filter { $0.agent == agent } }

    /// How old a reading may be before it is doubtful.
    public static let staleAfter: TimeInterval = 15 * 60

    /// The agent's numbers may have moved since they were read: they are older than
    /// `staleAfter`, or the last attempt to read them failed.
    public func isStale(_ agent: Agent, at now: Date) -> Bool {
        guard let written = lastWritten[agent] else { return false }
        return now.timeIntervalSince(written) > Self.staleAfter || accounts[agent]?.problem != nil
    }

    /// The agent's fullest live window. Rolled-over windows are history and do not count.
    public func fullest(of agent: Agent, at now: Date) -> UsageLimit? {
        limits.filter { $0.agent == agent && !$0.hasRolledOver(by: now) }.max { $0.percentUsed < $1.percentUsed }
    }

    /// The model an agent is running now and its effort, "Opus 5.6 \u{00B7} medium": of its
    /// first session in the list, the one at work. Nil with no session, or none that says.
    public func runningModel(of agent: Agent) -> String? {
        conversations.first { $0.agent == agent && $0.model != nil }
            .flatMap { Conversation.modelLine($0.model, $0.effort) }
    }

    /// The running model, or else the last used one, and saying so.
    public func modelNote(of agent: Agent) -> String? {
        runningModel(of: agent) ?? lastModels[agent].map { "last: \($0)" }
    }

    /// The menu bar's turns, always in the same order: each agent's fullest live window. An
    /// agent with no figure gets no turn.
    public func menuBarTurns(showing agents: [Agent], at now: Date) -> [UsageLimit] {
        Agent.allCases.filter(agents.contains).compactMap { fullest(of: $0, at: now) }
    }
}

/// The state of one agent's account read.
public struct AccountStatus: Equatable, Codable, Sendable {
    /// When the account last answered with numbers.
    public var fetchedAt: Date?
    /// Why the last attempt gave nothing, in words for the panel; nil after a success.
    public var problem: String?
    /// What the panel can offer to do about the problem, when anything.
    public var action: AccountAction?

    public init(fetchedAt: Date? = nil, problem: String? = nil, action: AccountAction? = nil) {
        self.fetchedAt = fetchedAt
        self.problem = problem
        self.action = action
    }
}
