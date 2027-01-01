import Foundation

/// When an agent's account may be asked again.
///
/// The providers limit how often they answer, and Claude's limit is shared by every client
/// of the same account, so the app asks seldom and stops when told to:
///
/// - **On its own**, every 10 minutes.
/// - **Opening the panel, or the refresh button**, asks at most every 2 minutes. So does a
///   window that has started over since it was read.
/// - **A refusal** stops every ask for 15 minutes, doubling with each refusal in a row up
///   to 2 hours.
/// - **Trying a failed read again** skips the 2-minute floor, but never a refusal's wait.
///
/// Pure: every clock reading and every signal arrives as an argument.
public struct AccountSchedule: Equatable, Codable, Sendable {
    public enum Trigger: Sendable { case timer, opened, manual, retryFailed }

    /// When the account was last asked, whatever came of it.
    public var lastAttempt: Date?
    /// No ask before this moment: the server refused and said, or was guessed, how long.
    public var blockedUntil: Date?
    /// Refusals in a row; the guessed wait doubles with each.
    public var refusals: Int

    static let regular: TimeInterval = 10 * 60
    static let floor: TimeInterval = 2 * 60
    /// With nothing in hand yet, a failure that was not a refusal (offline, signed out).
    static let untilFirstAnswer: TimeInterval = 5 * 60
    static let firstRefusalWait: TimeInterval = 15 * 60
    static let longestRefusalWait: TimeInterval = 2 * 60 * 60

    public init(lastAttempt: Date? = nil, blockedUntil: Date? = nil, refusals: Int = 0) {
        self.lastAttempt = lastAttempt
        self.blockedUntil = blockedUntil
        self.refusals = refusals
    }

    /// Whether to ask now, given the last answer: when it came, and its windows.
    public func isDue(_ trigger: Trigger, now: Date, answeredAt: Date?, limits: [UsageLimit] = []) -> Bool {
        if let blockedUntil, blockedUntil > now { return false }
        if trigger == .retryFailed { return true }
        let since = lastAttempt.map { now.timeIntervalSince($0) } ?? .infinity
        if trigger != .timer || limits.contains(where: { $0.hasRolledOver(by: now) }) { return since >= Self.floor }
        return since >= (answeredAt == nil ? Self.untilFirstAnswer : Self.regular)
    }

    public mutating func recordAttempt(at now: Date) {
        lastAttempt = now
    }

    public mutating func recordSuccess() {
        blockedUntil = nil
        refusals = 0
    }

    /// The provider said "too often"; none says for how long, so the wait grows with each
    /// refusal in a row.
    public mutating func recordRefusal(now: Date) {
        refusals += 1
        let wait = Self.firstRefusalWait * pow(2, Double(refusals - 1))
        blockedUntil = now.addingTimeInterval(min(wait, Self.longestRefusalWait))
    }
}

/// What the app keeps of one agent's account between launches: the last numbers it gave,
/// why the last ask failed, and the schedule. Without it every launch - and a development
/// build launches often - asked straight away, into whatever refusal was still running,
/// and showed nothing until an answer came.
public struct AccountRecord: Equatable, Codable, Sendable {
    public var answer: Reading?
    public var answeredAt: Date?
    public var problem: String?
    public var action: AccountAction?
    public var schedule: AccountSchedule

    public init(answer: Reading? = nil, answeredAt: Date? = nil, problem: String? = nil,
                action: AccountAction? = nil, schedule: AccountSchedule = AccountSchedule()) {
        self.answer = answer
        self.answeredAt = answeredAt
        self.problem = problem
        self.action = action
        self.schedule = schedule
    }
}

/// `accounts.json`: the last numbers and the schedule. No account name is in it.
public struct AccountStore: Sendable {
    public let url: URL

    public init(directory: URL) {
        url = directory.appendingPathComponent("accounts.json")
    }

    public func write(_ records: [Agent: AccountRecord]) throws {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try encoder.encode(records).write(to: url, options: .atomic)
    }

    /// Nothing, rather than a failure, for a file that is missing or no longer understood:
    /// the cost is one early ask.
    public func read() -> [Agent: AccountRecord] {
        guard let data = try? Data(contentsOf: url) else { return [:] }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return (try? decoder.decode([Agent: AccountRecord].self, from: data)) ?? [:]
    }
}
