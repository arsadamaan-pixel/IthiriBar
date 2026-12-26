import Foundation

/// Reads Antigravity: its limits as `agy usage --json` prints them, and its running
/// conversations from the databases it keeps under `~/.gemini`.
public enum AntigravityReader {
    // MARK: Limits

    private struct UsageAnswer: Decodable {
        struct Command: Decodable { let data: Payload? }
        struct Payload: Decodable { let groups: [Group]? }
        struct Group: Decodable {
            let name: String?
            let buckets: [Bucket]?
        }
        struct Bucket: Decodable {
            let window: String?
            /// What is **left**, 0...1; the app shows what is used.
            let remaining_fraction: Double?
            let reset_time: String?
        }
        let command: Command?
    }

    static func accountReading(from data: Data) -> Result<Reading, AccountUsage.Problem> {
        guard let answer = try? JSONDecoder().decode(UsageAnswer.self, from: data) else {
            return .failure(AccountUsage.problem(from: String(decoding: data, as: UTF8.self)))
        }
        let limits = (answer.command?.data?.groups ?? []).flatMap { group -> [UsageLimit] in
            guard let name = group.name else { return [] }
            let models = name.hasPrefix("Gemini") ? "Gemini" : name.hasPrefix("Claude") ? "Claude/GPT" : name
            return (group.buckets ?? []).compactMap { bucket in
                guard let left = bucket.remaining_fraction, (0...1).contains(left),
                      let window = bucket.window else { return nil }
                // The limit for other makers' models is only of interest to someone who uses them.
                guard models == "Gemini" || left < 0.995 else { return nil }
                let length: TimeInterval? = ["5h": 5 * 3600, "weekly": 7 * 86400][window]
                return UsageLimit(agent: .antigravity,
                                  title: "\(window == "weekly" ? "Weekly" : window) \u{00B7} \(models)",
                                  percentUsed: (1 - left) * 100, resetsAt: ISODate.parse(bucket.reset_time),
                                  windowLength: length, fullName: name)
            }
        }
        return limits.isEmpty ? .failure(.unreadable) : .success(Reading(limits: limits.sortedByWindow()))
    }

    // MARK: Conversations

    struct Summary: Equatable {
        let title: String
        let project: String
        let isBusy: Bool
    }

    /// One row of the list Antigravity keeps of its conversations in `root`.
    static func summary(of id: String, in root: URL) -> Summary? {
        guard let db = SQLiteReader(reading: root.appendingPathComponent("conversation_summaries.db")) else { return nil }
        defer { db.close() }
        guard let row = db.rows("""
            select title, workspace_uris, killed = 0 and (not_fully_idle = 1 or status in \
            ('CASCADE_RUN_STATUS_RUNNING', 'CASCADE_RUN_STATUS_BUSY', 'CASCADE_RUN_STATUS_CANCELING')) \
            from conversation_summaries where conversation_id = ?
            """, arguments: [id]).first else { return nil }
        let text = row.map { String(decoding: $0, as: UTF8.self) }
        let folder = text[1].firstMatch(of: /file:\/\/[^"\],\s]+/)
            .flatMap { URL(string: String($0.0))?.lastPathComponent }
        return Summary(title: Prose.oneLine(text[0]), project: folder ?? "", isBusy: text[2] == "1")
    }

    /// What each answer of one conversation cost, kept so that only new answers are read.
    struct Usage: Equatable {
        private var answers: [Int: SessionTokens] = [:]
        /// What the newest answer was given to read.
        private(set) var context: Int?
        /// What gave the newest answer, and how hard it was told to think.
        private(set) var model: String?
        private(set) var effort: String?
        /// The Gemini app keeps its agent conversations in the same place and form.
        private(set) var isGeminiApp = false

        /// `gen_metadata` holds one protobuf per answer. Field 1.4 is its usage: 2 input,
        /// 3 output (thinking included), 5 cache read. Field 1.21 names the model that gave
        /// it, "Gemini Helium (Medium)". Matched against what
        /// `agy -p --output-format json` reported for the same conversation on 25 Dec 2026.
        /// The labels in 1.20 are key (1) and value (2); one says which app asked.
        /// False when the file could not be read, so that it is read again.
        mutating func update(from database: URL) -> Bool {
            guard let db = SQLiteReader(reading: database) else { return false }
            defer { db.close() }
            // The newest answer may still have been growing when it was last read.
            let from = answers.keys.max() ?? 0
            let rows = db.rows("select idx, data from gen_metadata where idx >= \(from) order by idx")
            // The newest known answer is asked for again, so nothing at all is a failure, or a conversation not used yet.
            guard !rows.isEmpty else { return false }
            for row in rows {
                guard let index = Int(String(decoding: row[0], as: UTF8.self)),
                      let answer = Protobuf(row[1])?.message(1), let usage = answer.message(4) else { continue }
                let fresh = usage.number(2) ?? 0, cached = usage.number(5) ?? 0
                guard fresh + cached > 0 else { continue }
                answers[index] = SessionTokens(total: fresh + cached + (usage.number(3) ?? 0), cached: cached)
                context = fresh + cached
                if let name = answer.text(21), !name.isEmpty { (model, effort) = Self.split(name) }
                if let source = answer.all(20).first(where: { $0.text(1) == "trajectory_source" })?.text(2) {
                    isGeminiApp = source == "CORTEX_TRAJECTORY_SOURCE_GEMINI_APP"
                }
            }
            return true
        }

        static func split(_ name: String) -> (model: String, effort: String?) {
            guard let match = name.wholeMatch(of: /(.+?) \((\w+)\)/) else { return (name, nil) }
            return (String(match.1), match.2.lowercased())
        }

        var tokens: SessionTokens? {
            answers.isEmpty ? nil : answers.values.reduce(SessionTokens(), +)
        }
    }
}
