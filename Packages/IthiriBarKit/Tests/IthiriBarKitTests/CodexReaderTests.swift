import Foundation
import Testing
@testable import IthiriBarKit

/// Fixtures are the exact shapes seen on 2 Sep 2026 (Codex rollout v1).
@Suite("CodexReader")
struct CodexReaderTests {
    @Test func rateLimitsComeFromTheLastTokenCount_2026_09_02() throws {
        // Two token_count events: the later one wins, and the earlier is ignored.
        let transcript = """
        {"timestamp":"2026-08-05T22:24:03.000Z","type":"event_msg","payload":{"type":"token_count","rate_limits":{"primary":{"used_percent":10.0,"window_minutes":10080,"resets_at":1786290000}}}}
        {"timestamp":"2026-08-05T22:30:00.000Z","type":"event_msg","payload":{"type":"agent_message"}}
        {"timestamp":"2026-08-05T22:31:24.115Z","type":"event_msg","payload":{"type":"token_count","rate_limits":{"limit_id":"codex","primary":{"used_percent":96.0,"window_minutes":10080,"resets_at":1786290599},"secondary":null,"plan_type":"plus"}}}
        """
        let reading = CodexReader.reading(fromTranscript: transcript)
        let limits = reading.limits
        // The plan rides along in the same event, so it costs nothing to read.
        #expect(reading.identity.plan == "Plus")
        #expect(limits.count == 1)
        let weekly = try #require(limits.first)
        #expect(weekly.agent == .codex)
        #expect(weekly.title == "Weekly")
        #expect(weekly.percentUsed == 96)
        #expect(weekly.resetsAt == Date(timeIntervalSince1970: 1786290599))
        let week: TimeInterval = 10080 * 60
        #expect(weekly.windowLength == week)
    }

    /// Codex writes the length and never the name. Its short window runs 5 h - calling
    /// that "Daily" would name it after a period four times its own.
    @Test func windowsAreNamedForTheirLength() {
        func title(_ minutes: Double) -> String? {
            CodexReader.reading(fromTranscript:
                #"{"payload":{"type":"token_count","rate_limits":{"primary":{"used_percent":4.0,"window_minutes":\#(minutes),"resets_at":1}}}}"#).limits.first?.title
        }
        #expect(title(60) == "Hourly")
        #expect(title(300) == "5h")
        #expect(title(1440) == "Daily")
        #expect(title(10080) == "Weekly")
        #expect(title(43200) == "Monthly")
        #expect(CodexReader.title(minutes: nil) == "Usage")
        #expect(CodexReader.title(minutes: 0) == "Usage")
    }

    @Test func bothWindowsAreReportedWhenPresent() {
        let both = #"{"payload":{"type":"token_count","rate_limits":{"primary":{"used_percent":30,"window_minutes":300,"resets_at":10},"secondary":{"used_percent":70,"window_minutes":10080,"resets_at":20}}}}"#
        let limits = CodexReader.reading(fromTranscript: both).limits
        #expect(limits.map(\.title) == ["5h", "Weekly"])
        #expect(limits.map(\.percentUsed) == [30, 70])
    }

    /// The rollout carries the account's credit balance beside its windows, and writes it
    /// as a string. Nothing has to be asked of the account to read it.
    @Test func creditsRideAlongWithTheWindows_2026_09_03() {
        let none = #"{"payload":{"type":"token_count","rate_limits":{"primary":{"used_percent":2,"window_minutes":10080,"resets_at":1},"credits":{"has_credits":false,"unlimited":false,"balance":"0"}}}}"#
        #expect(CodexReader.reading(fromTranscript: none).credits == nil)

        let held = #"{"payload":{"type":"token_count","rate_limits":{"primary":{"used_percent":2,"window_minutes":10080,"resets_at":1},"credits":{"has_credits":true,"unlimited":false,"balance":"12.4"}}}}"#
        let credits = CodexReader.reading(fromTranscript: held).credits
        #expect(credits == Credits(balance: 12.4))
        #expect(credits?.caption == "$12.40 credits")

        let unlimited = #"{"payload":{"type":"token_count","rate_limits":{"primary":{"used_percent":2,"window_minutes":10080,"resets_at":1},"credits":{"has_credits":true,"unlimited":true,"balance":null}}}}"#
        #expect(CodexReader.reading(fromTranscript: unlimited).credits?.caption == "unlimited credits")
    }

    @Test func aTranscriptWithNoLimitsSaysNothing() {
        #expect(CodexReader.reading(fromTranscript: #"{"payload":{"type":"message"}}"#).isEmpty)
        #expect(CodexReader.reading(fromTranscript: "rate_limits but not json").isEmpty)
        #expect(CodexReader.reading(fromTranscript: #"{"payload":{"rate_limits":{}}}"#).isEmpty)
        #expect(CodexReader.reading(fromTranscript: "").isEmpty)
    }

    /// A session begun on an earlier day and still in use comes before one begun later.
    @Test func newestRolloutIsTheOneWrittenToLast() throws {
        let root = try TemporaryDirectory()
        for (path, age) in [("2026/09/01/rollout-a.jsonl", 10.0), ("2026/09/02/rollout-b.jsonl", 9000), ("2026/09/02/notes.jsonl", 0)] {
            let file = root.url.appendingPathComponent(path)
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try "x".write(to: file, atomically: true, encoding: .utf8)
            try FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSinceNow: -age)], ofItemAtPath: file.path)
        }
        #expect(CodexReader.newestRollout(in: root.url)?.lastPathComponent == "rollout-a.jsonl")
        #expect(CodexReader.newestRollout(in: root.url.appendingPathComponent("missing")) == nil)
    }
}

extension CodexReaderTests {
    /// What `codex app-server` prints: other messages come in between.
    @Test func limitsAreReadFromTheAppServer_2026_12_25() throws {
        let output = """
        {"id":1,"result":{"userAgent":"x"}}
        {"method":"some/notification","params":{}}
        {"id":2,"result":{"rateLimits":{"limitId":"codex","primary":{"usedPercent":12,"windowDurationMins":300,"resetsAt":1798230000},"secondary":{"usedPercent":40,"windowDurationMins":10080,"resetsAt":1798600000},"credits":{"hasCredits":false,"unlimited":false,"balance":"0"},"planType":"plus"}}}

        """
        #expect(CodexReader.hasAnswer(Data(output.utf8)))
        #expect(!CodexReader.hasAnswer(Data(output.dropLast(10).utf8)))
        let reading = try CodexReader.accountReading(from: Data(output.utf8)).get()
        #expect(reading.limits.map(\.title) == ["5h", "Weekly"])
        #expect(reading.limits.map(\.percentUsed) == [12, 40])
        #expect(reading.limits.first?.resetsAt == Date(timeIntervalSince1970: 1798230000))
        #expect(reading.identity.plan == "Plus")
        #expect(reading.credits == nil)
        let refused = "{\"id\":2,\"error\":{\"code\":-1,\"message\":\"authentication required\"}}\n"
        #expect(CodexReader.accountReading(from: Data(refused.utf8)) == .failure(.notSignedIn))
    }

    @Test func anotherModelsLimitsAreNotThePlans() {
        let text = """
        {"timestamp":"2026-12-25T18:00:00.000Z","payload":{"rate_limits":{"limit_id":"codex","primary":{"used_percent":7,"window_minutes":300}}}}
        {"timestamp":"2026-12-25T18:01:00.000Z","payload":{"rate_limits":{"limit_id":"codex_spark","primary":{"used_percent":99,"window_minutes":300}}}}
        """
        let reading = CodexReader.reading(fromTranscript: text)
        #expect(reading.limits.map(\.percentUsed) == [7])
        #expect(reading.written == ISODate.parse("2026-12-25T18:00:00Z"))
    }

    @Test func aTurnInProgressIsBusy() {
        let text = """
        {"type":"event_msg","payload":{"type":"task_complete","turn_id":"t1"}}
        {"type":"response_item","payload":{"type":"message","role":"user","content":[{"type":"input_text","text":"fix it"}]}}
        {"type":"event_msg","payload":{"type":"task_started","turn_id":"t2"}}
        """
        let state = CodexReader.SessionState(fromTranscript: text)
        #expect(state.isBusy)
        #expect(state.lastSaid == "fix it")
        #expect(state.contextTokens == nil)
        #expect(CodexReader.SessionState(fromTranscript: "").isBusy == false)
    }
}

@Test func abortedTurnIsDistinctFromCompletion() {
    let aborted = CodexReader.SessionState(fromTranscript: #"{"type":"event_msg","payload":{"type":"turn_aborted"}}"#)
    let complete = CodexReader.SessionState(fromTranscript: #"{"type":"event_msg","payload":{"type":"task_complete"}}"#)
    #expect(!aborted.isBusy && aborted.wasAborted)
    #expect(!complete.isBusy && !complete.wasAborted)
}
