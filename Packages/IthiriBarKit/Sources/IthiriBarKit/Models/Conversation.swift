import Foundation

/// A conversation running right now.
public struct Conversation: Identifiable, Hashable, Codable, Sendable {
    public let agent: Agent
    public let id: String
    /// What it is about: the last thing said in it, which is what a person recognises a
    /// conversation by. Falls back to the agent's own auto-generated name.
    public let name: String
    /// The project it is working in.
    public let project: String
    /// Its folder's whole path: what tells an editor's windows apart.
    public let folder: String?
    public let isBusy: Bool
    /// It stopped to ask for the user's permission or an answer.
    public let isWaiting: Bool
    /// Its last turn was stopped by the user, so it is idle without being done.
    public let wasAborted: Bool
    /// The agent's own process - what leads back to the window it is running in.
    public let pid: Int
    /// How full its context window is, 0...100 - nil when the limit cannot be known, and
    /// then `contextTokens` is what there is to show. A percentage of an unknown
    /// denominator is a made-up number.
    public let contextPercent: Double?
    /// What the model is carrying, in tokens.
    public let contextTokens: Int?
    /// Everything the session has used so far; nil when its agent writes no count.
    public let tokens: SessionTokens?
    /// The model it last answered with, written the way a person would say it.
    public let model: String?
    /// How hard it was told to think - "high", "medium".
    public let effort: String?
    /// The git branch it is working on; what tells two sessions in one project apart.
    public let branch: String?
    /// The process of the app it is running inside: iTerm, Terminal, Cursor. Resolved
    /// once here, so no view walks the process tree while it draws.
    public let appPID: Int?
    /// When the agent last wrote to this session's record - what orders the list.
    public let lastActivity: Date?

    public init(agent: Agent, id: String, name: String, project: String, isBusy: Bool, pid: Int,
                contextPercent: Double? = nil, contextTokens: Int? = nil, tokens: SessionTokens? = nil, model: String? = nil,
                effort: String? = nil, branch: String? = nil, appPID: Int? = nil, lastActivity: Date? = nil,
                isWaiting: Bool = false, wasAborted: Bool = false, folder: String? = nil) {
        self.agent = agent
        self.id = id
        self.name = name
        self.project = project
        self.folder = folder
        self.isBusy = isBusy
        self.isWaiting = isWaiting
        self.wasAborted = wasAborted
        self.pid = pid
        self.contextPercent = contextPercent
        self.contextTokens = contextTokens
        self.tokens = tokens
        self.model = model
        self.effort = effort
        self.branch = branch
        self.appPID = appPID
        self.lastActivity = lastActivity
    }
}

extension Array where Element == Conversation {
    /// Sessions at work or waiting for the user come first, and within each group whatever moved last.
    public func sortedByActivity() -> [Conversation] {
        sorted { first, second in
            let isFirst = first.isBusy || first.isWaiting
            if isFirst != (second.isBusy || second.isWaiting) { return isFirst }
            let a = first.lastActivity ?? .distantPast
            let b = second.lastActivity ?? .distantPast
            if a != b { return a > b }
            return first.name.localizedStandardCompare(second.name) == .orderedAscending
        }
    }
}

extension Conversation {
    /// "Opus 5.6 \u{00B7} medium"; nil when the model is not known.
    public static func modelLine(_ model: String?, _ effort: String?) -> String? {
        model.map { [$0, effort].compactMap { $0 }.joined(separator: " \u{00B7} ") }
    }
}
