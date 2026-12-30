import Foundation

/// The sessions running on this Mac right now, with the tokens each has used. Made to be
/// asked every couple of seconds: a file that has not changed is not read again.
public actor SessionMonitor {
    /// What one file last said, and what the file looked like then.
    private struct Cached<Value> {
        var stamp: FileStamp
        var value: Value
    }

    private struct ClaudeTranscript {
        var counter = ClaudeReader.TokenCounter()
        var context: ClaudeReader.ContextUse?
    }

    private struct CodexSession {
        let meta: CodexReader.SessionMeta.Payload
        var state: CodexReader.SessionState
    }

    private var claudeFiles: [String: URL] = [:]
    private var claude: [URL: Cached<ClaudeTranscript>] = [:]
    private var claudeWords: [URL: Cached<ClaudeReader.ContextUse?>] = [:]
    private var codex: [URL: Cached<CodexSession>] = [:]
    private var antigravity: [URL: Cached<AntigravityReader.Usage>] = [:]
    /// For `lastModels`: the newest Codex session's, and each Gemini app conversation's.
    private var lastCodex: (file: URL, model: Cached<String?>)?
    private var geminiApp: [URL: Cached<AntigravityReader.Usage>] = [:]

    private let home: URL
    private let processes: @Sendable () -> [ProcessTree.RunningProcess]
    private let openFiles: @Sendable (Int) -> [String]
    private let isRunning: @Sendable (Int) -> Bool
    private let owner: @Sendable (Int) -> Int?

    public init() {
        self.init(home: HomeDirectory.url)
    }

    init(home: URL,
         processes: @escaping @Sendable () -> [ProcessTree.RunningProcess] = { ProcessTree.processes { $0 == "codex" || isAntigravity($0) } },
         openFiles: @escaping @Sendable (Int) -> [String] = ProcessTree.openFiles,
         isRunning: @escaping @Sendable (Int) -> Bool = { ProcessTree.isRunning($0) && !ProcessTree.isOwnChild($0) },
         owner: @escaping @Sendable (Int) -> Int? = ProcessTree.owningApplicationPID) {
        self.home = home
        self.processes = processes
        self.openFiles = openFiles
        self.isRunning = isRunning
        self.owner = owner
    }

    /// `brief` is for while no panel is open: who works and who waits. A Claude session at work
    /// keeps what was last read of it, and its tokens are not counted.
    public func read(agents: Set<Agent>, brief: Bool = false, now: Date = .now) -> [Conversation] {
        var found: [Conversation] = []
        if agents.contains(.claude) { found += claudeSessions(brief: brief) }
        if !agents.isDisjoint(with: [.codex, .geminiApp, .antigravity]) {
            let running = processes()
            if agents.contains(.codex) { found += codexSessions(running) }
            if !agents.isDisjoint(with: [.geminiApp, .antigravity]) {
                found += antigravitySessions(running, now: now).filter { agents.contains($0.agent) }
            }
        }
        return found.sortedByActivity()
    }

    // MARK: Last used

    /// The model and effort Codex and the Gemini app were last used with, as their newest
    /// record on this Mac states it: what there is to show while no session of theirs runs.
    public func lastModels(agents: Set<Agent>) -> [Agent: String] {
        var found: [Agent: String] = [:]
        if agents.contains(.codex) { found[.codex] = lastCodexModel() }
        if agents.contains(.geminiApp) { found[.geminiApp] = lastGeminiAppModel() }
        return found
    }

    private func lastCodexModel() -> String? {
        guard let file = CodexReader.newestRollout(in: home.appendingPathComponent(".codex/sessions")),
              let stamp = FileStamp(file) else { return nil }
        if let lastCodex, lastCodex.file == file, lastCodex.model.stamp == stamp { return lastCodex.model.value }
        let state = [256 * 1024, 8 * 1024 * 1024].lazy
            .compactMap { FileTail.read(file, bytes: $0).map(CodexReader.SessionState.init(fromTranscript:)) }
            .first { $0.model != nil }
        let model = Conversation.modelLine(state?.model, state?.effort)
        lastCodex = (file, Cached(stamp: stamp, value: model))
        return model
    }

    /// Ordinary Gemini chats leave no model on this Mac; the app's agent conversations do.
    private func lastGeminiAppModel() -> String? {
        let folder = home.appendingPathComponent(".gemini/antigravity/conversations")
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        let files = names.filter { $0.hasSuffix(".db") }.compactMap { name -> (url: URL, stamp: FileStamp)? in
            let url = folder.appendingPathComponent(name)
            return Self.stamp(ofDatabase: url).map { (url, $0) }
        }
        geminiApp = geminiApp.filter { entry in files.contains { $0.url == entry.key } }
        for (url, stamp) in files.sorted(by: { $0.stamp.modified > $1.stamp.modified }) {
            if geminiApp[url]?.stamp != stamp {
                var usage = geminiApp[url]?.value ?? AntigravityReader.Usage()
                if usage.update(from: url) { geminiApp[url] = Cached(stamp: stamp, value: usage) }
            }
            if let usage = geminiApp[url]?.value, usage.isGeminiApp,
               let model = Conversation.modelLine(usage.model, usage.effort) { return model }
        }
        return nil
    }

    /// New answers land in the write-ahead log first.
    private static func stamp(ofDatabase url: URL) -> FileStamp? {
        guard let file = FileStamp(url) else { return nil }
        return FileStamp(URL(fileURLWithPath: url.path + "-wal")).flatMap { $0.size > 0 ? $0 : nil } ?? file
    }

    // MARK: Claude

    private func claudeSessions(brief: Bool) -> [Conversation] {
        let root = home.appendingPathComponent(".claude")
        var seen: Set<URL> = []
        defer {
            claude = claude.filter { seen.contains($0.key) }
            claudeWords = claudeWords.filter { seen.contains($0.key) }
            claudeFiles = claudeFiles.filter { seen.contains($0.value) }
        }
        return ClaudeReader.runningSessions(in: root, isRunning: isRunning).map { file, pid in
            let project = file.cwd.map { URL(fileURLWithPath: $0).lastPathComponent } ?? ""
            var context: ClaudeReader.ContextUse?, tokens: SessionTokens?
            if let session = file.sessionId {
                if claudeFiles[session] == nil { claudeFiles[session] = ClaudeReader.transcript(of: session, in: root) }
                if let main = claudeFiles[session] {
                    let all = [main] + ClaudeReader.subagentTranscripts(of: main)
                    seen.formUnion(all)
                    if brief {
                        context = file.status == "busy" ? claude[main]?.value.context : lastWords(of: main)
                    } else {
                        context = read(main, withContext: true)?.context
                        all.dropFirst().forEach { _ = read($0, withContext: false) }
                    }
                    let counts = all.compactMap { claude[$0]?.value.counter.tokens }
                    tokens = counts.isEmpty ? nil : counts.reduce(SessionTokens(), +)
                }
            }
            let name = context?.lastSaid ?? file.name.flatMap { $0.isEmpty ? nil : $0 } ?? project
            return Conversation(agent: .claude, id: file.sessionId ?? "\(pid)", name: name, project: project,
                                isBusy: file.status == "busy", pid: pid,
                                contextPercent: context?.percent, contextTokens: context?.tokens, tokens: tokens,
                                model: context?.model, effort: context?.effort, branch: context?.branch,
                                appPID: owner(pid),
                                lastActivity: [file.updatedAt, file.statusUpdatedAt].compactMap { $0 }.max()
                                    .map { Date(timeIntervalSince1970: $0 / 1000) },
                                isWaiting: file.status == "waiting", folder: file.cwd)
        }
    }

    /// What a session that has stopped said last, without counting its tokens. The stamp stays
    /// as it was, so the next full reading counts them.
    private func lastWords(of url: URL) -> ClaudeReader.ContextUse? {
        guard let stamp = FileStamp(url) else { return nil }
        if let words = claudeWords[url], words.stamp == stamp { return words.value }
        let context = ClaudeReader.contextUse(at: url) ?? claude[url]?.value.context
        claudeWords[url] = Cached(stamp: stamp, value: context)
        return context
    }

    private func read(_ url: URL, withContext: Bool) -> ClaudeTranscript? {
        guard let stamp = FileStamp(url) else { return nil }
        var entry = claude[url] ?? Cached(stamp: stamp, value: ClaudeTranscript())
        if claude[url] == nil || entry.stamp != stamp {
            entry.stamp = stamp
            entry.value.counter.update(from: url)
            if withContext {
                entry.value.context = ClaudeReader.contextUse(at: url) ?? entry.value.context
            }
            claude[url] = entry
        }
        return entry.value
    }

    // MARK: Codex

    private func codexSessions(_ running: [ProcessTree.RunningProcess]) -> [Conversation] {
        var seen: Set<URL> = []
        defer { codex = codex.filter { seen.contains($0.key) } }
        return running.filter { $0.path.hasSuffix("/codex") && isRunning($0.pid) }.flatMap { process in
            CodexReader.openRollouts(of: process.pid, openFiles: openFiles).compactMap { url -> Conversation? in
                guard seen.insert(url).inserted, let stamp = FileStamp(url) else { return nil }
                if codex[url]?.stamp != stamp {
                    guard let meta = codex[url]?.value.meta ?? CodexReader.meta(of: url) else { return nil }
                    let known = codex[url]?.value.state
                    // A turn names its model once, at its start, so all that is new is read.
                    let new = max(0, stamp.size - (codex[url]?.stamp.size ?? stamp.size))
                    let tail = UInt64(256 * 1024 + new), most: UInt64 = 8 * 1024 * 1024
                    var state = CodexReader.SessionState(fromTranscript: FileTail.read(url, bytes: min(tail, most)) ?? "")
                    if state.tokens == nil || (known == nil && (state.model == nil || !state.sawTurnEvent)) {
                        state = CodexReader.SessionState(fromTranscript: FileTail.read(url, bytes: most) ?? "")
                    }
                    // With more than that unread, the model may have changed: then none is named.
                    if state.model == nil, tail <= most { (state.model, state.effort) = (known?.model, known?.effort) }
                    // Nothing new said that the turn ended or began.
                    // shortcut: with over 8 MB written between two reads this may be out of date until the turn ends, read it all if that is ever seen.
                    if !state.sawTurnEvent {
                        state.isBusy = known?.isBusy ?? false
                        state.wasAborted = known?.wasAborted ?? false
                    }
                    codex[url] = Cached(stamp: stamp, value: CodexSession(meta: meta, state: state))
                }
                guard let session = codex[url]?.value else { return nil }
                let state = session.state
                let project = URL(fileURLWithPath: session.meta.cwd ?? process.cwd).lastPathComponent
                return Conversation(agent: .codex, id: session.meta.id ?? url.lastPathComponent,
                                    name: state.lastSaid ?? project, project: project,
                                    isBusy: state.isBusy, pid: process.pid,
                                    contextPercent: state.contextPercent, contextTokens: state.contextTokens,
                                    tokens: state.tokens, model: state.model, effort: state.effort,
                                    branch: session.meta.git?.branch, appPID: owner(process.pid),
                                    lastActivity: stamp.modified, wasAborted: state.wasAborted, folder: session.meta.cwd)
            }
        }
    }

    // MARK: Antigravity

    /// The desktop app keeps every conversation it has shown open, so an idle one counts
    /// as running only for a while. A terminal session runs until its `agy` quits;
    /// the Gemini app has an `agy` of its own, which has no terminal.
    static let idleAfter: TimeInterval = 30 * 60

    private static func isAntigravity(_ tool: Substring) -> Bool { tool == "agy" || tool.hasPrefix("language_server") }

    private func antigravitySessions(_ running: [ProcessTree.RunningProcess], now: Date) -> [Conversation] {
        var seen: Set<URL> = []
        defer { antigravity = antigravity.filter { seen.contains($0.key) } }
        let hosts = running.filter { process in
            Self.isAntigravity(process.path.split(separator: "/").last ?? "") && isRunning(process.pid)
        }
        return hosts.flatMap { process in
            let isTerminal = ProcessTree.hasTerminal(process.pid)
            return Set(openFiles(process.pid)).filter { $0.contains("/conversations/") && $0.hasSuffix(".db") }
                .sorted().compactMap { path -> Conversation? in
                    let url = URL(fileURLWithPath: path)
                    guard seen.insert(url).inserted, let stamp = Self.stamp(ofDatabase: url) else { return nil }
                    let id = url.deletingPathExtension().lastPathComponent
                    let root = url.deletingLastPathComponent().deletingLastPathComponent()
                    let summary = AntigravityReader.summary(of: id, in: root)
                    let isBusy = summary?.isBusy ?? false
                    guard isBusy || isTerminal || now.timeIntervalSince(stamp.modified) < Self.idleAfter else { return nil }
                    if antigravity[url]?.stamp != stamp {
                        var usage = antigravity[url]?.value ?? AntigravityReader.Usage()
                        if usage.update(from: url) { antigravity[url] = Cached(stamp: stamp, value: usage) }
                    }
                    let usage = antigravity[url]?.value
                    // Opened and never used: nothing has been said in it yet.
                    guard isBusy || usage?.tokens != nil else { return nil }
                    let title = summary?.title ?? ""
                    let agent: Agent = usage?.isGeminiApp == true ? .geminiApp : .antigravity
                    return Conversation(agent: agent, id: id,
                                        name: title.isEmpty ? "\(agent.title) conversation" : title,
                                        project: summary?.project ?? "", isBusy: isBusy, pid: process.pid,
                                        contextTokens: usage?.context, tokens: usage?.tokens,
                                        model: usage?.model, effort: usage?.effort,
                                        appPID: owner(process.pid), lastActivity: stamp.modified)
                }
        }
    }
}
