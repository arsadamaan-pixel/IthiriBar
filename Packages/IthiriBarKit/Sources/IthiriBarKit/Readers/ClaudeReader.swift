import Foundation

/// Reads Claude Code: its limits as `claude -p "/usage"` prints them, the running sessions
/// in `~/.claude/sessions/<pid>.json`, and each session's transcript in `projects/`.
///
/// The formats are undocumented and Claude Code's to change. Every field is optional on the
/// way in; a shape that is not understood reads as nothing, never as a crash.
public enum ClaudeReader {
    // MARK: Limits

    /// The answer is prose for a person, one line per window:
    /// `Current session: 23% used · 4h 41m of 5h · resets Dec 25 at 7:20pm (Europe/Zurich)`
    static func accountReading(from data: Data, now: Date) -> Result<Reading, AccountUsage.Problem> {
        struct Answer: Decodable { let result: String? }
        guard let text = (try? JSONDecoder().decode(Answer.self, from: data))?.result else {
            return .failure(AccountUsage.problem(from: String(decoding: data, as: UTF8.self)))
        }
        let limits = text.split(whereSeparator: \.isNewline).compactMap { limit(fromLine: String($0), now: now) }
        return limits.isEmpty ? .failure(AccountUsage.problem(from: text)) : .success(Reading(limits: limits.sortedByWindow()))
    }

    private static func limit(fromLine line: String, now: Date) -> UsageLimit? {
        let pattern = /^\s*Current (session|week)(?: \((.+?)\))?: (\d{1,3}(?:\.\d+)?)% used(.*)$/
        guard let match = line.wholeMatch(of: pattern), let used = Double(match.3), used <= 100 else { return nil }
        let length: TimeInterval = match.1 == "session" ? 5 * 3600 : 7 * 86400
        let reset = match.4.firstMatch(of: /resets (.+?) \(([A-Za-z_\/+\-0-9]+)\)/).flatMap { found in
            TimeZone(identifier: String(found.2)).flatMap { ResetTime.parse(String(found.1), zone: $0, now: now, within: length) }
        }
        // A reset time that is given but not to come: the figure is of a window already over.
        if match.4.contains("resets"), reset == nil { return nil }
        if match.1 == "session" {
            return UsageLimit(agent: .claude, title: "5h", percentUsed: used, resetsAt: reset, windowLength: length)
        }
        return UsageLimit(agent: .claude, title: "Weekly \u{00B7} \(match.2 ?? "all models")", percentUsed: used,
                          resetsAt: reset, windowLength: length)
    }

    // MARK: Conversations

    struct SessionFile: Decodable {
        let pid: Int?
        let sessionId: String?
        let cwd: String?
        let name: String?
        let status: String?
        /// Epoch milliseconds; the agent rewrites these as the session moves.
        let updatedAt: Double?
        let statusUpdatedAt: Double?
    }

    /// `sessions/<pid>.json`: one file per running session, with whether it is working right
    /// now. A file is left behind when a session dies, so the process has to still be there.
    static func runningSessions(in root: URL, isRunning: (Int) -> Bool) -> [(file: SessionFile, pid: Int)] {
        let folder = root.appendingPathComponent("sessions")
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        return names.filter { $0.hasSuffix(".json") }.compactMap { name in
            guard let data = try? Data(contentsOf: folder.appendingPathComponent(name)),
                  let file = try? JSONDecoder().decode(SessionFile.self, from: data),
                  let pid = file.pid, isRunning(pid) else { return nil }
            return (file, pid)
        }
    }

    /// The session's transcript, found by its id. The folder is named after the directory
    /// the session began in, by rules that are Claude Code's own, so it is not worked out.
    static func transcript(of session: String, in root: URL) -> URL? {
        let projects = root.appendingPathComponent("projects")
        let folders = (try? FileManager.default.contentsOfDirectory(atPath: projects.path)) ?? []
        return folders.lazy.map { projects.appendingPathComponent("\($0)/\(session).jsonl") }
            .first { FileManager.default.fileExists(atPath: $0.path) }
    }

    /// The transcripts of the agents a session started, kept in a folder beside its own.
    static func subagentTranscripts(of transcript: URL) -> [URL] {
        let folder = transcript.deletingPathExtension().appendingPathComponent("subagents")
        let files = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: nil)
        return (files?.allObjects as? [URL] ?? []).filter { $0.pathExtension == "jsonl" }
    }

    /// Adds up a transcript's tokens, reading only what was added since the last time.
    struct TokenCounter {
        private var offset: UInt64 = 0
        /// By answer: Claude Code writes one line per block of an answer, each repeating the
        /// whole answer's usage.
        private var answers: [String: SessionTokens] = [:]

        private struct Line: Decodable {
            struct Message: Decodable {
                struct Usage: Decodable {
                    let input_tokens: Int?
                    let output_tokens: Int?
                    let cache_read_input_tokens: Int?
                    let cache_creation_input_tokens: Int?
                }
                let id: String?
                let usage: Usage?
            }
            let message: Message?
        }

        mutating func update(from url: URL) {
            guard let handle = try? FileHandle(forReadingFrom: url) else { return }
            defer { try? handle.close() }
            // Shorter than before: another file under the same name.
            if let size = try? handle.seekToEnd(), size < offset { self = TokenCounter() }
            try? handle.seek(toOffset: offset)
            var pending = Data()
            while let chunk = try? handle.read(upToCount: 4 * 1024 * 1024), !chunk.isEmpty {
                pending.append(chunk)
                // The last line may still be being written; it is read again next time.
                guard let end = pending.lastIndex(of: UInt8(ascii: "\n")) else { continue }
                pending[..<end].split(separator: UInt8(ascii: "\n")).forEach { add($0) }
                offset += UInt64(end + 1 - pending.startIndex)
                pending = Data(pending[(end + 1)...])
            }
        }

        private mutating func add(_ line: Data) {
            guard line.range(of: Data("\"usage\"".utf8)) != nil,
                  let message = (try? JSONDecoder().decode(Line.self, from: line))?.message,
                  let id = message.id, let usage = message.usage else { return }
            let cached = usage.cache_read_input_tokens ?? 0
            answers[id] = SessionTokens(
                total: (usage.input_tokens ?? 0) + (usage.cache_creation_input_tokens ?? 0) + cached + (usage.output_tokens ?? 0),
                cached: cached)
        }

        var tokens: SessionTokens? { answers.isEmpty ? nil : answers.values.reduce(SessionTokens(), +) }
    }

    // MARK: Context

    public struct ContextUse: Equatable, Sendable {
        /// nil when the limit cannot be known; then `tokens` is what there is to show.
        public let percent: Double?
        public let tokens: Int
        public let model: String?
        public let effort: String?
        public let branch: String?
        public let lastSaid: String?
    }

    struct TranscriptLine: Decodable {
        struct Block: Decodable {
            let type: String?
            let text: String?
        }
        struct Message: Decodable {
            struct Usage: Decodable {
                let input_tokens: Int?
                let cache_read_input_tokens: Int?
                let cache_creation_input_tokens: Int?
            }
            let model: String?
            let usage: Usage?
            /// Only the text blocks matter here; a tool call has nothing to read.
            let content: [FailableDecodable<Block>]?
        }
        let type: String?
        let message: Message?
        let effort: String?
        let gitBranch: String?
    }

    /// How full a session's context is, read from the tail of its own transcript: the last
    /// answer's input plus both cache figures is what the model is carrying.
    ///
    /// **The limit is not reliably written anywhere.** `message.model` says `claude-opus-5`
    /// whether the session is the 200K or the 1M one; a fresh session names neither. So the
    /// percentage is offered only when the limit is actually known - a `[1m]` marker in the
    /// model's name, or a context already past 200K, which can only be a 1M one (a Fable
    /// session was watched compacting at 997K: the 1M window is real). Otherwise the tokens
    /// are reported and the caller shows those instead of inventing a denominator - so a
    /// freshly compacted session shows tokens until it grows past 200K again.
    public static func contextUse(fromTranscript text: String) -> ContextUse? {
        var tokens: Int?
        var model: String?
        var effort: String?
        var branch: String?
        var lastSaid: String?
        for line in text.split(separator: "\n", omittingEmptySubsequences: true).reversed() {
            guard let decoded = try? JSONDecoder().decode(TranscriptLine.self, from: Data(line.utf8)) else { continue }
            // "HEAD" is what Claude Code writes where there is no branch.
            if branch == nil, let found = decoded.gitBranch, !found.isEmpty, found != "HEAD" { branch = found }
            // The most recent thing actually said - a turn made only of tool calls has
            // nothing to show, so the scan keeps going back until it finds words.
            if lastSaid == nil, decoded.type == "assistant" || decoded.type == "user",
               let blocks = decoded.message?.content {
                let said = blocks.compactMap(\.value).last { $0.type == "text" && !($0.text ?? "").isEmpty }?.text
                lastSaid = said.map { Prose.oneLine($0) }
            }
            // The newest answer carries the token figures, but a working session's last
            // turns are often tool calls with nothing said in them - so the scan keeps
            // going back for the words even once the numbers are in hand.
            if tokens == nil, let usage = decoded.message?.usage {
                tokens = (usage.input_tokens ?? 0) + (usage.cache_read_input_tokens ?? 0)
                    + (usage.cache_creation_input_tokens ?? 0)
                model = decoded.message?.model
                effort = decoded.effort
            }
            if tokens != nil, lastSaid != nil, branch != nil { break }
        }
        guard let tokens, tokens > 0 else { return nil }

        let isMillion = (model?.contains("[1m]") ?? false) || tokens > 200_000
        let percent = isMillion ? min(100, Double(tokens) / 1_000_000 * 100) : nil
        return ContextUse(percent: percent, tokens: tokens, model: model.map(Prose.modelName),
                          effort: effort, branch: branch, lastSaid: lastSaid)
    }

    /// One picture or tool answer can be longer than the usual tail; then it looks further.
    static func contextUse(at url: URL) -> ContextUse? {
        [256 * 1024, 8 * 1024 * 1024].lazy.compactMap { FileTail.read(url, bytes: $0).flatMap(contextUse(fromTranscript:)) }.first
    }
}
