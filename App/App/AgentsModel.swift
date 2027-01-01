import AppKit
import Foundation
import Network
import Observation
import OSLog
import IthiriBarKit

/// Owns the snapshot the surfaces draw and the two loops that keep it current.
///
/// - **Sessions**: read from this Mac's files every 2 seconds while a panel is on screen.
/// - **Limits**: asked of each provider as seldom as `AccountSchedule` allows, each on its
///   own, so a slow one holds up neither the others nor the sessions.
@Observable
final class AgentsModel {
    enum Reason { case timer, popoverOpened, manual, failedRetry }

    private(set) var snapshot = Snapshot()
    /// When the sessions were last read, whether or not anything in them had moved.
    private(set) var sessionsReadAt: Date?
    /// From the end of one read of the sessions to the next.
    static let sessionInterval: TimeInterval = 2
    /// The snapshot is the made-up one: nothing in it is announced.
    private(set) var isShowingSample = false
    /// The agents being asked right now.
    private var asking: Set<Agent> = []
    var isRefreshing: Bool { !asking.isEmpty }
    var readingAgents: Set<Agent> { asking }
    var retryableAgents: Set<Agent> {
        guard !showsSampleData, !isOffline else { return [] }
        let now = Date()
        return Set(agents.filter { agent in
            guard let record = records[agent], record.problem != nil, record.action == nil,
                  !asking.contains(agent), agent.isInstalled else { return false }
            return record.schedule.isDue(.retryFailed, now: now, answeredAt: record.answeredAt)
        })
    }

    /// The agents to show, in the user's order.
    var agents: [Agent] = Agent.allCases {
        didSet { if agents != oldValue { publish(); refresh() } }
    }
    var isPopoverVisible = false {
        didSet { if isPopoverVisible != oldValue { watchSessions() } }
    }
    /// Sample data instead of a read, for development.
    var showsSampleData = false {
        didSet { if showsSampleData != oldValue { publish(); refresh() } }
    }

    let gemini = GeminiAppSession()

    @ObservationIgnored private let monitor = SessionMonitor()
    @ObservationIgnored private var sessionLoop: Task<Void, Never>?
    @ObservationIgnored private let store = AccountStore(
        directory: URL.applicationSupportDirectory.appending(path: "IthiriBar"))
    /// The last numbers each account gave and when to ask again, kept between launches so a
    /// relaunch neither shows nothing nor asks into a refusal.
    @ObservationIgnored private lazy var records: [Agent: AccountRecord] = store.read()
    /// The limits a running Codex session wrote with its last answer.
    @ObservationIgnored private var codexFile = Reading()
    @ObservationIgnored private let network = NWPathMonitor()
    /// This Mac has no network at all.
    @ObservationIgnored private var isOffline = false

    func start() {
        gemini.onReading = { [weak self] in self?.take(.success($0), for: .geminiApp) }
        gemini.onDisconnect = { [weak self] in
            self?.records[.geminiApp] = nil
            self?.save()
            self?.refresh(.manual)
        }
        network.pathUpdateHandler = { [weak self] path in
            let isOffline = path.status == .unsatisfied
            // The first answer comes at once, and starts the first read.
            Task { @MainActor in
                guard let self else { return }
                self.isOffline = isOffline
                self.publish()
                self.refresh()
            }
        }
        network.start(queue: .global(qos: .utility))
        publish()
        Task { await readSessions() }
        Task {
            while true {
                try? await Task.sleep(for: .seconds(30))
                // Asking runs the providers' own tools, seconds of work for nobody to see.
                if !Self.isDisplayAsleep { refresh() }
            }
        }
    }

    static var isDisplayAsleep: Bool { CGDisplayIsAsleep(CGMainDisplayID()) != 0 }

    /// Does what the panel's button beside an account's problem offers.
    func perform(_ action: AccountAction, for agent: Agent) {
        switch action {
        case .signInToGemini: gemini.signIn()
        case .signInToTool:
            guard let name = agent.toolName, let tool = CommandLineTool(named: name),
                  let terminal = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.Terminal") else { return }
            // Terminal runs a program that it is asked to open: no permission to control it is needed.
            NSWorkspace.shared.open([tool.url], withApplicationAt: terminal, configuration: NSWorkspace.OpenConfiguration())
        }
    }

    func retry(_ agent: Agent) {
        guard retryableAgents.contains(agent) else { return }
        refresh(.failedRetry, only: agent)
    }

    /// Asks the accounts that are due.
    func refresh(_ reason: Reason = .timer, only target: Agent? = nil) {
        guard !showsSampleData, !isOffline else { return }
        let now = Date()
        let trigger: AccountSchedule.Trigger = switch reason {
        case .timer: .timer
        case .popoverOpened: .opened
        case .manual: .manual
        case .failedRetry: .retryFailed
        }
        for agent in agents where (target == nil || agent == target) && !asking.contains(agent) {
            let record = records[agent] ?? AccountRecord()
            // A read that the network failed is made again in 2 minutes, not 10.
            let failedOffline = record.problem == AccountUsage.Problem.offline.description
            guard record.schedule.isDue(failedOffline && trigger != .retryFailed ? .opened : trigger, now: now, answeredAt: record.answeredAt,
                                        limits: record.answer?.limits ?? []) else { continue }
            records[agent, default: AccountRecord()].schedule.recordAttempt(at: now)
            asking.insert(agent)
            Task {
                let result = agent == .geminiApp ? await gemini.read() : await AccountUsage.fetch(agent, now: now)
                asking.remove(agent)
                take(result, for: agent)
            }
        }
    }

    private func take(_ result: Result<Reading, AccountUsage.Problem>, for agent: Agent) {
        let now = Date()
        var record = records[agent] ?? AccountRecord()
        switch result {
        case .success(let reading):
            record.answer = reading
            record.answeredAt = now
            record.problem = nil
            record.action = nil
            record.schedule.recordSuccess()
        case .failure(let problem):
            record.problem = problem.description
            record.action = problem.action(for: agent)
            if problem == .rateLimited { record.schedule.recordRefusal(now: now) }
            Log.app.notice("\(agent.rawValue, privacy: .public) account: \(problem.description, privacy: .public)")
        }
        records[agent] = record
        save()
        publish()
    }

    // MARK: Sessions

    private func watchSessions() {
        sessionLoop?.cancel()
        guard isPopoverVisible else { return }
        sessionLoop = Task {
            while !Task.isCancelled {
                await readSessions()
                try? await Task.sleep(for: .seconds(Self.sessionInterval))
            }
        }
    }

    /// `brief` while no panel is open: then nobody sees tokens or the models used last.
    func readSessions(brief: Bool = false) async {
        guard !showsSampleData else { return }
        let sessions = await monitor.read(agents: Set(agents), brief: brief)
        let lastModels = brief ? snapshot.lastModels : await monitor.lastModels(agents: Set(agents))
        sessionsReadAt = .now
        if !showsSampleData, lastModels != snapshot.lastModels { snapshot.lastModels = lastModels }
        guard !showsSampleData, sessions != snapshot.conversations else { return }
        let codexMoved = sessions.filter { $0.agent == .codex } != snapshot.conversations.filter { $0.agent == .codex }
        snapshot.conversations = sessions
        if codexMoved {
            codexFile = await Task.detached(priority: .utility) { CodexReader.read() }.value
            publish()
        }
    }

    // MARK: Publishing

    private func save() {
        do {
            try store.write(records)
        } catch {
            Log.app.error("account records not written: \(error.localizedDescription, privacy: .public)")
        }
    }

    /// Everything but the sessions, which have a loop of their own.
    private func publish() {
        isShowingSample = showsSampleData
        guard !showsSampleData else {
            snapshot = .sample
            return
        }
        var next = Snapshot(conversations: snapshot.conversations, lastModels: snapshot.lastModels)
        for agent in agents {
            let record = records[agent]
            // Said of every agent at once and kept in no record: it is over when the network is back.
            next.accounts[agent] = isOffline
                ? AccountStatus(fetchedAt: record?.answeredAt, problem: AccountUsage.Problem.offline.description)
                : AccountStatus(fetchedAt: record?.answeredAt, problem: record?.problem, action: record?.action)
            guard var answer = record?.answer else { continue }
            answer.written = record?.answeredAt
            if agent == .codex, let written = codexFile.written, written > answer.written ?? .distantPast {
                codexFile.identity = answer.identity.merged(with: codexFile.identity)
                answer = codexFile
            }
            next.take(answer, for: agent)
        }
        next.readAt = agents.compactMap { records[$0]?.answeredAt }.max() ?? .now
        snapshot = next
    }
}
