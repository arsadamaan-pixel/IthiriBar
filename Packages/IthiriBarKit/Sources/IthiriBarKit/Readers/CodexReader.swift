import Foundation

/// Reads Codex: its limits from `codex app-server`, and its running sessions from the
/// rollouts under `~/.codex/sessions`. A running session also writes the account's limits
/// with every answer, which is how they stay current between two asks.
public enum CodexReader {
    struct RateLimits: Decodable {
        struct Window: Decodable {
            let used_percent: Double?
            let window_minutes: Double?
            let resets_at: Double?
        }
        /// `{"has_credits": false, "unlimited": false, "balance": "0"}` - written whether
        /// or not the account has any, and the balance arrives as a string.
        struct Credits: Decodable {
            let has_credits: Bool?
            let unlimited: Bool?
            let balance: Flexible<Double>?
        }
        /// "codex" for the plan's own limits; another id is one model's.
        let limit_id: String?
        let primary: Window?
        let secondary: Window?
        let credits: Credits?
        let plan_type: String?
    }

    struct Line: Decodable {
        struct Payload: Decodable { let rate_limits: RateLimits? }
        let timestamp: String?
        let payload: Payload?
    }

    // MARK: Limits from the account

    /// One line per message: say hello, then ask.
    static let limitsRequest = Data("""
        {"id":1,"method":"initialize","params":{"clientInfo":{"name":"ithiribar","version":"1.0"}}}
        {"method":"initialized"}
        {"id":2,"method":"account/rateLimits/read"}

        """.utf8)

    private struct Answer: Decodable {
        struct Result: Decodable { let rateLimits: Limits? }
        struct Limits: Decodable {
            struct Window: Decodable {
                let usedPercent: Double?
                let windowDurationMins: Double?
                let resetsAt: Double?
            }
            struct Credits: Decodable {
                let hasCredits: Bool?
                let unlimited: Bool?
                let balance: Flexible<Double>?
            }
            let primary: Window?
            let secondary: Window?
            let credits: Credits?
            let planType: String?
        }
        struct Failure: Decodable { let message: String? }
        let id: Int?
        let result: Result?
        let error: Failure?
    }

    private static func answer(in output: Data) -> Answer? {
        // Only whole lines: the last one may still be arriving.
        guard let end = output.lastIndex(of: UInt8(ascii: "\n")) else { return nil }
        return output[..<end].split(separator: UInt8(ascii: "\n")).lazy
            .compactMap { try? JSONDecoder().decode(Answer.self, from: $0) }
            .first { $0.id == 2 }
    }

    static func hasAnswer(_ output: Data) -> Bool { answer(in: output) != nil }

    static func accountReading(from output: Data) -> Result<Reading, AccountUsage.Problem> {
        guard let answer = answer(in: output) else { return .failure(.unreadable) }
        guard let limits = answer.result?.rateLimits else {
            return .failure(AccountUsage.problem(from: answer.error?.message ?? ""))
        }
        let windows = [limits.primary, limits.secondary].compactMap { window -> UsageLimit? in
            guard let window, let used = window.usedPercent else { return nil }
            return limit(used: used, minutes: window.windowDurationMins, resetsAt: window.resetsAt)
        }
        guard !windows.isEmpty else { return .failure(.unreadable) }
        let held = limits.credits.map {
            RateLimits.Credits(has_credits: $0.hasCredits, unlimited: $0.unlimited, balance: $0.balance)
        }
        return .success(Reading(limits: windows.sortedByWindow(), credits: credits(from: held),
                                identity: Identity(plan: Reading.planName(limits.planType))))
    }

    private static func limit(used: Double, minutes: Double?, resetsAt: Double?) -> UsageLimit {
        UsageLimit(agent: .codex, title: title(minutes: minutes), percentUsed: used,
                   resetsAt: resetsAt.map { Date(timeIntervalSince1970: $0) },
                   windowLength: minutes.flatMap { $0 > 0 ? $0 * 60 : nil })
    }

    // MARK: Limits from the newest session

    /// The limits the newest rollout carries, and when they were written.
    public static func read(in root: URL = root) -> Reading {
        guard let file = newestRollout(in: root.appendingPathComponent("sessions")),
              let text = FileTail.read(file) else { return Reading() }
        return reading(fromTranscript: text)
    }

    public static var root: URL { HomeDirectory.url.appendingPathComponent(".codex") }

    /// The parsing on its own, testable without a session file on disk.
    public static func reading(fromTranscript text: String) -> Reading {
        guard let (limits, written) = lastRateLimits(in: text) else { return Reading() }
        let windows = [limits.primary, limits.secondary].compactMap { window -> UsageLimit? in
            guard let window, let used = window.used_percent else { return nil }
            return limit(used: used, minutes: window.window_minutes, resetsAt: window.resets_at)
        }
        return Reading(limits: windows.sortedByWindow(), credits: credits(from: limits.credits),
                       identity: Identity(plan: Reading.planName(limits.plan_type)), written: written)
    }

    static func credits(from reported: RateLimits.Credits?) -> Credits? {
        guard let reported else { return nil }
        let unlimited = reported.unlimited == true
        let balance = reported.balance?.value
        // `has_credits: false` with a zero balance is the account saying it has none.
        guard unlimited || (balance ?? 0) > 0 else { return nil }
        return Credits(balance: balance, isUnlimited: unlimited)
    }

    /// Codex writes the window's length but never its name. The short window is named by
    /// that length, as Codex names it in `/status` ("5h limit"); the longer ones read as
    /// the calendar period they run for.
    static func title(minutes: Double?) -> String {
        guard let minutes, minutes > 0 else { return "Usage" }
        return switch minutes {
        case ..<61: "Hourly"
        // Codex's short window is 5 h. Anything up to 8 h is that window, not a day.
        case ..<(60 * 8 + 1): "5h"
        case ..<(60 * 24 + 1): "Daily"
        case ..<(60 * 24 * 7 + 1): "Weekly"
        default: "Monthly"
        }
    }

    // MARK: Conversations

    struct SessionMeta: Decodable {
        struct Payload: Decodable {
            struct Git: Decodable { let branch: String? }
            let id: String?
            let cwd: String?
            let git: Git?
        }
        let type: String?
        let payload: Payload?
    }

    /// The rollouts a `codex` process holds open: each is a session loaded in it. It is the
    /// link that also works for an editor, whose one process runs every session from "/".
    static func openRollouts(of pid: Int, openFiles: (Int) -> [String]) -> [URL] {
        Set(openFiles(pid).filter { $0.contains("/sessions/") && $0.hasSuffix(".jsonl") })
            .sorted().map { URL(fileURLWithPath: $0) }
    }

    static func meta(of rollout: URL) -> SessionMeta.Payload? {
        guard let line = firstLine(of: rollout),
              let meta = try? JSONDecoder().decode(SessionMeta.self, from: Data(line.utf8)),
              meta.type == "session_meta" else { return nil }
        return meta.payload
    }

    /// The first line, read in chunks until its newline: `session_meta` carries the whole
    /// system prompt and runs to tens of kilobytes.
    private static func firstLine(of url: URL) -> String? {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }
        var data = Data()
        while data.count < 4 * 1024 * 1024 {
            guard let chunk = try? handle.read(upToCount: 64 * 1024), !chunk.isEmpty else { break }
            data.append(chunk)
            if let newline = data.firstIndex(of: UInt8(ascii: "\n")) {
                return String(data: data[..<newline], encoding: .utf8)
            }
        }
        return String(data: data, encoding: .utf8)
    }

    /// What the tail of a rollout says about the session right now.
    public struct SessionState: Equatable, Sendable {
        public var isBusy = false
        public var wasAborted = false
        /// Whether the text says at all if a turn is running.
        private(set) var sawTurnEvent = false
        public var lastSaid: String?
        public var model: String?
        public var effort: String?
        public var contextPercent: Double?
        public var contextTokens: Int?
        public var tokens: SessionTokens?

        struct Line: Decodable {
            struct Payload: Decodable {
                struct Content: Decodable {
                    let type: String?
                    let text: String?
                }
                struct Info: Decodable {
                    struct Usage: Decodable {
                        let input_tokens: Int?
                        let cached_input_tokens: Int?
                        let output_tokens: Int?
                        let total_tokens: Int?
                    }
                    let model_context_window: Int?
                    let last_token_usage: Usage?
                    /// The whole session so far; its input already includes the cached part.
                    let total_token_usage: Usage?
                }
                let type: String?
                let role: String?
                let content: [FailableDecodable<Content>]?
                let model: String?
                let effort: String?
                let info: Info?
            }
            let type: String?
            let payload: Payload?
        }

        /// Scans back from the end: the newest token count gives the context, the newest
        /// turn event says whether a turn is running, the newest words name the session.
        public init(fromTranscript text: String) {
            for line in text.split(separator: "\n", omittingEmptySubsequences: true).reversed() {
                guard let decoded = try? JSONDecoder().decode(Line.self, from: Data(line.utf8)),
                      let payload = decoded.payload else { continue }
                switch (decoded.type, payload.type) {
                case ("event_msg", "task_started") where !sawTurnEvent:
                    isBusy = true; sawTurnEvent = true
                case ("event_msg", "task_complete") where !sawTurnEvent, ("event_msg", "turn_aborted") where !sawTurnEvent:
                    isBusy = false; wasAborted = payload.type == "turn_aborted"; sawTurnEvent = true
                case ("event_msg", "token_count"):
                    if tokens == nil, let total = payload.info?.total_token_usage, let count = total.total_tokens {
                        tokens = SessionTokens(total: count, cached: total.cached_input_tokens ?? 0)
                    }
                    if contextTokens == nil, let usage = payload.info?.last_token_usage,
                       let carried = usage.input_tokens, carried > 0 {
                        contextTokens = carried + (usage.output_tokens ?? 0)
                        if let window = payload.info?.model_context_window, window > 0 {
                            contextPercent = min(100, Double(contextTokens!) / Double(window) * 100)
                        }
                    }
                case ("turn_context", _):
                    if model == nil { model = payload.model; effort = payload.effort }
                case ("response_item", "message"):
                    // The last thing actually said by a person or the agent; the harness's own
                    // <environment_context> and developer notes are not conversation.
                    if lastSaid == nil, payload.role == "user" || payload.role == "assistant",
                       let said = payload.content?.compactMap(\.value)
                        .last(where: { ($0.type == "input_text" || $0.type == "output_text") && !($0.text ?? "").isEmpty })?.text,
                       !said.hasPrefix("<") {
                        lastSaid = Prose.oneLine(said)
                    }
                default: break
                }
                if tokens != nil, contextTokens != nil, lastSaid != nil, model != nil, sawTurnEvent { break }
            }
        }
    }

    /// The `rollout-*.jsonl` written to last: a session begun days ago may be the one in use.
    public static func newestRollout(in sessions: URL) -> URL? {
        let files = FileManager.default.enumerator(at: sessions, includingPropertiesForKeys: [.contentModificationDateKey])
        return files?.lazy.compactMap { $0 as? URL }.filter { $0.lastPathComponent.hasPrefix("rollout-") && $0.pathExtension == "jsonl" }
            .map { (url: $0, modified: FileTail.modificationDate(of: $0) ?? .distantPast) }
            .max { $0.modified < $1.modified }?.url
    }

    private static func lastRateLimits(in text: String) -> (RateLimits, Date?)? {
        for line in text.split(separator: "\n", omittingEmptySubsequences: true).reversed() {
            guard line.contains("rate_limits"),
                  let decoded = try? JSONDecoder().decode(Line.self, from: Data(line.utf8)),
                  let limits = decoded.payload?.rate_limits,
                  limits.limit_id == nil || limits.limit_id == "codex",
                  limits.primary != nil || limits.secondary != nil else { continue }
            return (limits, ISODate.parse(decoded.timestamp))
        }
        return nil
    }
}
