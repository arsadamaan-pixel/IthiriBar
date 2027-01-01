import Foundation
import Testing
@testable import IthiriBarKit

@Suite("Providers")
struct ProviderTests {
    let zurich = TimeZone(identifier: "Europe/Zurich")!

    @Test func resetTimesMeanTheNextTimeThatDateComes() {
        let now = ISODate.parse("2026-12-30T12:00:00Z")!
        #expect(ResetTime.parse("Jan 2 at 9am", zone: zurich, now: now) == ISODate.parse("2027-01-02T08:00:00Z"))
        #expect(ResetTime.parse("Dec 30 at 7:20pm", zone: zurich, now: now) == ISODate.parse("2026-12-30T18:20:00Z"))
        // Just closed: still today's, not next year's.
        #expect(ResetTime.parse("Dec 30 at 12:55pm", zone: zurich, now: now) == ISODate.parse("2026-12-30T11:55:00Z"))
        #expect(ResetTime.parse("12:05 AM", zone: zurich, now: now) == ISODate.parse("2026-12-30T23:05:00Z"))
        #expect(ResetTime.parse("13:05 AM", zone: zurich, now: now) == nil)
        // Eleven minutes past: tomorrow's is not this window's.
        #expect(ResetTime.parse("12:49 PM", zone: zurich, now: now, within: 5 * 3600) == nil)
        // As Claude writes a reset that falls in the next year (seen on 2026-12-30).
        #expect(ResetTime.parse("Jan 5, 2027 at 9am", zone: zurich, now: now, within: 7 * 86400) == ISODate.parse("2027-01-05T08:00:00Z"))
        #expect(ResetTime.parse("Jan 5, 2026 at 9am", zone: zurich, now: now) == nil)
        #expect(ResetTime.parse("soon", zone: zurich, now: now) == nil)
    }

    /// The text of gemini.google.com/usage on 25 Dec 2026.
    @Test func theGeminiPageIsReadWholeOrNotAtAll_2026_12_25() throws {
        let now = ISODate.parse("2026-12-25T18:00:00Z")!
        let page = "Usage limits\nPRO\nUpdated just now\nCurrent usage\n2% used\nResets at 8:59\u{202F}PM\nWeekly limit\nResets Dec 29 at 5:59 AM\n0% used"
        let reading = try #require(GeminiAppReader.reading(fromPage: page, zone: zurich, now: now))
        #expect(reading.identity.plan == "Pro")
        #expect(reading.limits.map(\.percentUsed) == [2, 0])
        #expect(reading.limits.map(\.resetsAt) == [ISODate.parse("2026-12-25T19:59:00Z"), ISODate.parse("2026-12-29T04:59:00Z")])
        #expect(GeminiAppReader.reading(fromPage: "Current usage 2% used") == nil)
        #expect(GeminiAppReader.reading(fromPage: "Current usage soon Weekly limit 0% used") == nil)
        #expect(GeminiAppReader.reading(fromPage: "Sign in to continue") == nil)
    }

    @Test func antigravityReportsWhatIsLeftAndTheAppShowsWhatIsUsed_2026_12_25() throws {
        let json = """
        {"command":{"data":{"groups":[
          {"name":"Gemini Models","buckets":[{"id":"gemini-weekly","window":"weekly","remaining_fraction":0.75,"reset_time":"2026-12-29T04:00:00Z"},
                                             {"id":"gemini-5h","window":"5h","remaining_fraction":1}]},
          {"name":"Claude and GPT models","buckets":[{"id":"3p-5h","window":"5h","remaining_fraction":7},
                                                    {"window":"5h","remaining_fraction":1},{"window":"weekly","remaining_fraction":0.5}]}]}}}
        """
        let limits = try AntigravityReader.accountReading(from: Data(json.utf8)).get().limits
        #expect(limits.map(\.title) == ["5h \u{00B7} Gemini", "Weekly \u{00B7} Gemini", "Weekly \u{00B7} Claude/GPT"])
        #expect(limits.map(\.percentUsed) == [0, 25, 50])
        #expect(limits[1].resetsAt == ISODate.parse("2026-12-29T04:00:00Z"))
        #expect(AntigravityReader.accountReading(from: Data("Please login first".utf8)) == .failure(.notSignedIn))
        #expect(AntigravityReader.accountReading(from: Data("{}".utf8)) == .failure(.unreadable))
    }

    @Test func aToolsMessageNamesTheRightProblem() {
        // What the tools really print, 26 Dec 2026.
        let offline = "failed to fetch codex rate limits: error sending request for url (https://chatgpt.com/backend-api/wham/usage)"
        #expect(AccountUsage.problem(from: offline) == .offline)
        #expect(AccountUsage.problem(from: "failed to get load code assist response: dial tcp 1.2.3.4:443: connect: no route") == .offline)
        #expect(AccountUsage.problem(from: "failed to fetch codex rate limits: 429 Too Many Requests") == .rateLimited)
        #expect(AccountUsage.problem(from: "failed to fetch codex rate limits: 500") == .unreadable)
        #expect(AccountUsage.problem(from: "Please log in") == .notSignedIn)
        #expect(AccountUsage.problem(from: "Error: Please sign in to view account usage. Launch the CLI without arguments to sign in.") == .notSignedIn)
        for agent in [Agent.antigravity, .claude, .codex] {
            #expect(AccountUsage.Problem.notSignedIn.action(for: agent) == .signInToTool)
        }
        #expect(AccountUsage.Problem.notSignedIn.action(for: .geminiApp) == nil)
        #expect(AccountUsage.Problem.offline.action(for: .antigravity) == nil)
        #expect(AccountAction.signInToTool.rawValue == "signInToAntigravity")
        #expect((try? JSONDecoder().decode(AccountAction.self, from: Data(#""signInToAntigravity""#.utf8))) == .signInToTool)
        #expect(AccountAction.signInToTool.explanation(for: .claude).contains("/login"))
    }

    @Test func claudeCheckAcceptsAnyHTTPAnswerButRejectsTransportFailure() async {
        let reachable = URLSessionConfiguration.ephemeral
        reachable.protocolClasses = [ClaudeStatusStub.self]
        #expect(await AccountUsage.claudeOnline(session: URLSession(configuration: reachable)))
        let offline = URLSessionConfiguration.ephemeral
        offline.protocolClasses = [ClaudeOfflineStub.self]
        #expect(!(await AccountUsage.claudeOnline(session: URLSession(configuration: offline))))
    }

    @Test func protobufReadsNumbersAndNestedMessagesAndRefusesRubbish() {
        // 1: { 4: { 2: 27168, 3: 23 } }, the shape of one answer's usage.
        let usage: [UInt8] = [0x10, 0xA0, 0xD4, 0x01, 0x18, 23]
        let nested = [0x22, UInt8(usage.count)] + usage
        let message = Protobuf(Data([0x0A, UInt8(nested.count)] + nested))?.message(1)?.message(4)
        #expect(message?.number(2) == 27168)
        #expect(message?.number(3) == 23)
        #expect(Protobuf(Data([0x0A, 0x7F, 1])) == nil)
        #expect(Protobuf(Data([UInt8](repeating: 0xFF, count: 12))) == nil)
    }

    @Test func aToolIsReadAndAHungOneIsStopped() async throws {
        let shell = CommandLineTool(url: URL(fileURLWithPath: "/bin/sh"))
        #expect(try await shell.run(["-c", "read line; echo \"got $line\""], input: Data("hi\n".utf8)) == Data("got hi\n".utf8))
        let started = Date()
        await #expect(throws: CommandLineTool.Failure.timedOut) { _ = try await shell.run(["-c", "sleep 30"], timeout: 0.5) }
        // A server that never quits is left as soon as its answer is in.
        _ = try await shell.run(["-c", "echo ready; sleep 30"], until: { !$0.isEmpty })
        #expect(Date().timeIntervalSince(started) < 10)
        // A helper it started goes with it.
        let output = try await shell.run(["-c", "sleep 30 & echo $!; wait"], until: { $0.contains(10) })
        let helper = try #require(Int(String(decoding: output, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)))
        for _ in 0..<40 where ProcessTree.isRunning(helper) { try await Task.sleep(for: .milliseconds(50)) }
        #expect(!ProcessTree.isRunning(helper))
        await #expect(throws: CommandLineTool.Failure.failed("429\n")) { _ = try await shell.run(["-c", "echo 429 >&2; exit 1"]) }
    }
}

private class ClaudeStatusStub: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        precondition(request.httpMethod == "HEAD" && request.timeoutInterval == 8 && !request.httpShouldHandleCookies)
        client?.urlProtocol(self, didReceive: HTTPURLResponse(url: request.url!, statusCode: 500, httpVersion: nil, headerFields: nil)!, cacheStoragePolicy: .notAllowed)
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}

private final class ClaudeOfflineStub: ClaudeStatusStub {
    override func startLoading() { client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet)) }
}

@Suite("SessionMonitor")
struct SessionMonitorTests {
    @Test func runningSessionsOfAllThreeAreFoundWithTheirTokens() async throws {
        let home = try TemporaryDirectory()
        func write(_ text: String, _ path: String) throws -> String {
            let url = home.url.appendingPathComponent(path)
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try text.write(to: url, atomically: true, encoding: .utf8)
            return url.path
        }
        // The folder name has the space of "demo app" flattened, which no rule here knows.
        _ = try write(#"{"pid":101,"sessionId":"s1","cwd":"/Users/me/demo app","status":"busy","updatedAt":1798200000000}"#, ".claude/sessions/101.json")
        _ = try write(#"{"pid":103,"sessionId":"s3","cwd":"/x","status":"idle"}"#, ".claude/sessions/103.json")
        _ = try write(#"{"type":"assistant","message":{"id":"m1","model":"claude-opus-5","usage":{"input_tokens":5,"cache_read_input_tokens":90,"output_tokens":5},"content":[{"type":"text","text":"Done."}]}}"# + "\n",
                      ".claude/projects/-Users-me-demo-app/s1.jsonl")
        _ = try write(#"{"message":{"id":"m2","usage":{"input_tokens":10,"output_tokens":1}}}"# + "\n",
                      ".claude/projects/-Users-me-demo-app/s1/subagents/agent-a.jsonl")
        // The turn began further back than the usual tail reaches.
        let rollout = try write("""
            {"type":"session_meta","payload":{"id":"c1","cwd":"/Users/me/site","git":{"branch":"main"}}}
            {"type":"turn_context","payload":{"model":"gpt-6.1-terra","effort":"low"}}
            {"type":"other","payload":{"filler":"\(String(repeating: "x", count: 300_000))"}}
            {"type":"event_msg","payload":{"type":"task_started"}}
            {"type":"event_msg","payload":{"type":"token_count","info":{"model_context_window":1000,"last_token_usage":{"input_tokens":90,"output_tokens":10},"total_token_usage":{"input_tokens":400,"cached_input_tokens":300,"output_tokens":50,"total_tokens":450}}}}

            """, ".codex/sessions/2026/12/20/rollout-c1.jsonl")

        let monitor = SessionMonitor(
            home: home.url,
            // An editor's one process, working in "/".
            processes: { [.init(pid: 201, path: "/ext/bin/codex", cwd: "/"), .init(pid: 202, path: "/ext/bin/codex", cwd: "/")] },
            openFiles: { _ in [rollout, "/dev/null"] },
            isRunning: { $0 != 103 && $0 != 202 }, owner: { $0 + 1000 })
        let found = await monitor.read(agents: [.claude, .codex])
        #expect(found.count == 2)
        let claude = try #require(found.first { $0.agent == .claude })
        #expect(claude.name == "Done.")
        #expect(claude.project == "demo app")
        #expect(claude.isBusy)
        #expect(claude.contextTokens == 95)
        // The session's own answer and its subagent's.
        #expect(claude.tokens == SessionTokens(total: 111, cached: 90))
        let codex = try #require(found.first { $0.agent == .codex })
        #expect(codex.project == "site")
        #expect(codex.isBusy)
        #expect(codex.contextPercent == 10)
        #expect(codex.model == "gpt-6.1-terra")
        // It is still known when the session has written more.
        let handle = try #require(FileHandle(forWritingAtPath: rollout))
        try handle.seekToEnd()
        try handle.write(contentsOf: Data((#"{"type":"event_msg","payload":{"type":"task_complete"}}"# + "\n").utf8))
        try handle.close()
        let later = try #require(await monitor.read(agents: [.codex]).first)
        #expect(!later.isBusy)
        #expect(later.model == "gpt-6.1-terra" && later.effort == "low")
        #expect(codex.tokens == SessionTokens(total: 450, cached: 300))
        #expect(codex.appPID == 1201)
        #expect(await monitor.read(agents: [.claude]).count == 1)
        // As Claude Code writes it while it asks for permission (seen on 2026-12-30).
        _ = try write(#"{"pid":101,"sessionId":"s1","cwd":"/Users/me/demo app","status":"waiting","waitingFor":"permission prompt"}"#, ".claude/sessions/101.json")
        let waiting = try #require(await monitor.read(agents: [.claude]).first)
        #expect(waiting.isWaiting && !waiting.isBusy && waiting.folder == "/Users/me/demo app")
        _ = try write(#"{"pid":101,"sessionId":"s1","status":"something new"}"#, ".claude/sessions/101.json")
        #expect(await monitor.read(agents: [.claude]).first?.isWaiting == false)
        // Briefly: at work, nothing new is read; stopped, its last words are; tokens wait for a full reading.
        let transcript = ".claude/projects/-Users-me-demo-app/s1.jsonl", busy = #"{"pid":101,"sessionId":"s1","status":"busy"}"#
        _ = try write(busy, ".claude/sessions/101.json")
        let grown = try #require(FileHandle(forWritingAtPath: home.url.appendingPathComponent(transcript).path))
        try grown.seekToEnd()
        try grown.write(contentsOf: Data((#"{"type":"assistant","message":{"id":"m2","model":"claude-opus-5","usage":{"input_tokens":50,"output_tokens":5},"content":[{"type":"text","text":"Ready."}]}}"# + "\n").utf8))
        try grown.close()
        let atWork = try #require(await monitor.read(agents: [.claude], brief: true).first)
        #expect(atWork.isBusy && atWork.name == "Done." && atWork.tokens?.total == 111)
        _ = try write(#"{"pid":101,"sessionId":"s1","status":"idle"}"#, ".claude/sessions/101.json")
        let stopped = try #require(await monitor.read(agents: [.claude], brief: true).first)
        #expect(!stopped.isBusy && stopped.name == "Ready." && stopped.tokens?.total == 111)
        #expect(await monitor.read(agents: [.claude]).first?.tokens?.total == 166)
    }

    @Test func theLastModelIsTheNewestRecordsOwnAndGeminiAppConversationsAreItsOwn() async throws {
        let home = try TemporaryDirectory()
        func folder(_ path: String) throws -> URL {
            let url = home.url.appendingPathComponent(path)
            try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
            return url
        }
        try #"{"type":"turn_context","payload":{"model":"gpt-6.1-terra","effort":"low"}}"#
            .write(to: folder(".codex/sessions/2026/12/25").appendingPathComponent("rollout-1.jsonl"), atomically: true, encoding: .utf8)
        func field(_ number: UInt8, _ bytes: [UInt8]) -> [UInt8] {
            let key = number < 16 ? [number << 3 | 2] : [(number << 3 | 2) | 0x80, number >> 4]
            return key + (bytes.count < 128 ? [UInt8(bytes.count)] : [UInt8(bytes.count & 127) | 0x80, UInt8(bytes.count >> 7)]) + bytes
        }
        func label(_ key: String, _ value: String) -> [UInt8] { field(20, field(1, Array(key.utf8)) + field(2, Array(value.utf8))) }
        func conversation(_ name: String, source: String, model: String, age: TimeInterval) async throws -> String {
            let file = try folder(".gemini/antigravity/conversations").appendingPathComponent("\(name).db")
            let answer = field(1, field(4, [0x10, 9, 0x18, 1]) + label("trajectory_source", "CORTEX_TRAJECTORY_SOURCE_\(source)")
                + label("used_claude", "false") + field(21, Array(model.utf8)))
            let hex = answer.map { String(format: "%02x", $0) }.joined()
            _ = try await CommandLineTool(url: URL(fileURLWithPath: "/usr/bin/sqlite3"))
                .run([file.path, "create table gen_metadata(idx integer, data blob); insert into gen_metadata values(0, x'\(hex)');"])
            try FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSinceNow: -age)], ofItemAtPath: file.path)
            return file.path
        }
        let old = try await conversation("old", source: "GEMINI_APP", model: "Gemini Neon (High)", age: 300)
        let app = try await conversation("app", source: "GEMINI_APP", model: "Gemini Helium (Medium)", age: 200)
        let cli = try await conversation("cli", source: "CLI", model: "Gemini Carbon (Low)", age: 100)
        let monitor = SessionMonitor(home: home.url, processes: { [.init(pid: 1, path: "/x/agy", cwd: "/")] },
                                     openFiles: { _ in [old, app, cli] }, isRunning: { _ in true }, owner: { _ in nil })
        #expect(await monitor.lastModels(agents: [.codex, .geminiApp])
            == [.codex: "gpt-6.1-terra \u{00B7} low", .geminiApp: "Gemini Helium \u{00B7} medium"])
        #expect(await monitor.lastModels(agents: [.claude]).isEmpty)
        let running = await monitor.read(agents: [.geminiApp, .antigravity])
        #expect(running.filter { $0.agent == .geminiApp }.map(\.id).sorted() == ["app", "old"])
        #expect(running.filter { $0.agent == .antigravity }.map(\.id) == ["cli"])
        #expect(await monitor.read(agents: [.antigravity]).map(\.id) == ["cli"])
    }

    /// The model was changed while nobody looked, and a long answer has followed since.
    @Test func aNewCodexModelIsSeenBehindALongTurn() async throws {
        let home = try TemporaryDirectory()
        let folder = home.url.appendingPathComponent(".codex/sessions/2026/12/26")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let file = folder.appendingPathComponent("rollout-1.jsonl")
        let count = #"{"type":"event_msg","payload":{"type":"token_count","info":{"total_token_usage":{"total_tokens":50}}}}"# + "\n"
        func turn(_ model: String) -> String { #"{"type":"turn_context","payload":{"model":"\#(model)"}}"# + "\n" }
        let start = #"{"type":"session_meta","payload":{"id":"s","cwd":"/p"}}"# + "\n" + turn("old") + count
        try start.write(to: file, atomically: true, encoding: .utf8)
        let monitor = SessionMonitor(home: home.url, processes: { [.init(pid: 1, path: "/x/codex", cwd: "/")] },
                                     openFiles: { _ in [file.path] }, isRunning: { _ in true }, owner: { _ in nil })
        #expect(await monitor.read(agents: [.codex]).first?.model == "old")
        let long = #"{"type":"\#(String(repeating: "a", count: 300_000))"}"# + "\n"
        try (start + turn("new") + long + count).write(to: file, atomically: true, encoding: .utf8)
        #expect(await monitor.read(agents: [.codex]).first?.model == "new")

        // A turn that began before the end of the file is still running after a long answer.
        let began = #"{"type":"event_msg","payload":{"type":"task_started"}}"# + "\n"
        for text in [start + began, start + began + long + count] {
            try text.write(to: file, atomically: true, encoding: .utf8)
            #expect(await monitor.read(agents: [.codex]).first?.isBusy == true)
        }
        let late = SessionMonitor(home: home.url, processes: { [.init(pid: 1, path: "/x/codex", cwd: "/")] },
                                  openFiles: { _ in [file.path] }, isRunning: { _ in true }, owner: { _ in nil })
        try (start + began + turn("new") + long + turn("new") + count).write(to: file, atomically: true, encoding: .utf8)
        #expect(await late.read(agents: [.codex]).first?.isBusy == true)
    }
}
