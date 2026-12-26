import Foundation
import Testing
@testable import IthiriBarKit

/// The agents' files are undocumented and theirs to change. These fixtures are the exact
/// shapes seen on the day in each test's name; if one of these fails, the format moved
/// and the reader has to follow it.
@Suite("ClaudeReader")
struct ClaudeReaderTests {
    /// The answer of `claude -p "/usage" --output-format json` on 25 Dec 2026.
    @Test func limitsAreReadFromTheUsageCommand_2026_12_25() throws {
        let now = try #require(ISODate.parse("2026-12-25T13:40:00Z"))
        let result = #"Current session: 23% used \u00b7 4h 41m of 5h \u00b7 resets Dec 25 at 7:20pm (Europe/Zurich)\nCurrent week (all models): 13% used \u00b7 day 4 of 7 \u00b7 resets Dec 29 at 9am (Europe/Zurich)\nCurrent week (Fable): 2.5% used"#
        let reading = try ClaudeReader.accountReading(from: Data(#"{"type":"result","result":"\#(result)"}"#.utf8), now: now).get()
        #expect(reading.limits.map(\.title) == ["5h", "Weekly \u{00B7} all models", "Weekly \u{00B7} Fable"])
        #expect(reading.limits.map(\.percentUsed) == [23, 13, 2.5])
        #expect(reading.limits.map(\.resetsAt) == [ISODate.parse("2026-12-25T18:20:00Z"), ISODate.parse("2026-12-29T08:00:00Z"), nil])
    }

    @Test func wordsThatAreNotLimitsAreAProblemNotANumber() {
        func problem(_ json: String) -> AccountUsage.Problem? {
            if case .failure(let problem) = ClaudeReader.accountReading(from: Data(json.utf8), now: .now) { return problem }
            return nil
        }
        #expect(problem(#"{"result":"Not logged in. Please run /login"}"#) == .notSignedIn)
        #expect(problem(#"{"result":"You are using your subscription"}"#) == .unreadable)
        #expect(problem(#"{"result":"Current session: 230% used"}"#) == .unreadable)
        #expect(problem("") == .unreadable)
    }

    @Test func tokensAreCountedOncePerAnswerAndOnlyFromNewLines() throws {
        let root = try TemporaryDirectory()
        let file = root.url.appendingPathComponent("t.jsonl")
        func line(_ id: String, _ output: Int) -> String {
            #"{"message":{"id":"\#(id)","usage":{"input_tokens":2,"cache_creation_input_tokens":10,"cache_read_input_tokens":100,"output_tokens":\#(output)}}}"#
        }
        // One answer in two blocks, one line each; then half a line.
        try "\(line("a", 5))\n\(line("a", 5))\n{\"usage\"\n\(line("b", 1).prefix(20))".write(to: file, atomically: false, encoding: .utf8)
        var counter = ClaudeReader.TokenCounter()
        counter.update(from: file)
        #expect(counter.tokens == SessionTokens(total: 117, cached: 100))
        let handle = try FileHandle(forWritingTo: file)
        try handle.seekToEnd()
        try handle.write(contentsOf: Data("\(line("b", 1).dropFirst(20))\n".utf8))
        counter.update(from: file)
        #expect(counter.tokens == SessionTokens(total: 230, cached: 200))
        // A shorter file under the same name starts the count again.
        try "\(line("c", 0))\n".write(to: file, atomically: false, encoding: .utf8)
        counter.update(from: file)
        #expect(counter.tokens == SessionTokens(total: 112, cached: 100))
    }

    @Test func contextComesFromTheNewestAnswerAndTheLastWords_2026_09_02() throws {
        let transcript = """
        {"type":"user","gitBranch":"main","message":{"role":"user","content":[{"type":"text","text":"Please **fix** the `Makefile`"}]}}
        {"type":"assistant","gitBranch":"main","effort":"high","message":{"model":"claude-opus-5","usage":{"input_tokens":1000,"cache_read_input_tokens":50000,"cache_creation_input_tokens":2000},"content":[{"type":"text","text":"On it."}]}}
        {"type":"assistant","gitBranch":"main","effort":"high","message":{"model":"claude-opus-5","usage":{"input_tokens":1200,"cache_read_input_tokens":60000,"cache_creation_input_tokens":3000},"content":[{"type":"tool_use","name":"Bash","input":{}}]}}
        {"type":"progress","data":{}}
        """
        let context = try #require(ClaudeReader.contextUse(fromTranscript: transcript))
        // The newest answer's figures, even though it said nothing.
        #expect(context.tokens == 64_200)
        // 200K or 1M cannot be told apart here, so no percentage is invented.
        #expect(context.percent == nil)
        #expect(context.model == "Opus 5")
        #expect(context.effort == "high")
        #expect(context.branch == "main")
        #expect(ClaudeReader.contextUse(fromTranscript: transcript.replacingOccurrences(of: "\"main\"", with: "\"HEAD\""))?.branch == nil)
        // The scan goes back past the tool call for the last thing actually said, flattened.
        #expect(context.lastSaid == "On it.")
    }

    @Test func aMillionContextIsOnlyClaimedWhenKnown() throws {
        let marked = """
        {"type":"assistant","message":{"model":"claude-opus-5[1m]","usage":{"input_tokens":300000},"content":[{"type":"text","text":"x"}]}}
        """
        let byMarker = try #require(ClaudeReader.contextUse(fromTranscript: marked))
        #expect(byMarker.percent == 30)
        let big = """
        {"type":"assistant","message":{"model":"claude-opus-5","usage":{"input_tokens":250000},"content":[]}}
        """
        let bySize = try #require(ClaudeReader.contextUse(fromTranscript: big))
        #expect(bySize.percent == 25)
        let small = """
        {"type":"assistant","message":{"model":"claude-opus-5","usage":{"input_tokens":150000},"content":[]}}
        """
        #expect(try #require(ClaudeReader.contextUse(fromTranscript: small)).percent == nil)
        let empty = """
        {"type":"assistant","message":{"model":"claude-opus-5","usage":{"input_tokens":0},"content":[]}}
        """
        #expect(ClaudeReader.contextUse(fromTranscript: empty) == nil)
    }
}
