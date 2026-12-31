import AppKit
import SwiftUI
import IthiriBarKit

/// Joins the notch's window, the live sign, the messages and the models behind the cards.
/// Everything here is off, or asks nobody, until its switch is on.
@Observable
final class NotchCoordinator {
    @ObservationIgnored let panel = NotchPanelController()
    @ObservationIgnored private var signs: [NotchSignController] = []
    let calendar = CalendarModel()
    let tailscale = TailscaleTool()
    let home = HomeModel()
    let monitor = MonitorTool()
    let windows = WindowTool()
    let chat = ChatModel()
    private(set) var addresses = MacAddresses.choose(from: [], preferred: [])

    @ObservationIgnored private let settings: AppSettings
    @ObservationIgnored private let model: AgentsModel
    @ObservationIgnored private let notifier: Notifier
    @ObservationIgnored private var turns = TurnWatch()
    @ObservationIgnored private var turn = 0
    @ObservationIgnored private var loop: Task<Void, Never>?

    /// Between two looks at the sessions while no panel is open, and between two agents on the sign.
    private static let interval: TimeInterval = 5

    init(settings: AppSettings, model: AgentsModel, notifier: Notifier) {
        self.settings = settings
        self.model = model
        self.notifier = notifier
        panel.pageWidth = { [chat] in chat.openID.flatMap(chat.view(for:)) == nil ? NotchOverview.width : NotchOverview.chatWidth }
        chat.onNote = { [weak self] in self?.chatArrived($0, $1) }
        home.onTransition = { [weak self] in self?.homeChanged($0, $1) }
    }

    // MARK: Settings

    func start() {
        observe()
        observeWindows()
    }

    /// The keys work without the notch panel too.
    private func observeWindows() {
        let wished = withObservationTracking {
            (isOn: settings.tools.contains(.windows), trigger: settings.windowTrigger, keys: settings.windowKeys,
             gap: settings.windowGap, wheel: settings.windowWheel, follows: settings.windowsFollowPointer)
        } onChange: { [weak self] in
            Task { @MainActor in self?.observeWindows() }
        }
        windows.keys.trigger = wished.trigger
        windows.assigned = wished.keys
        windows.showsWheel = wished.wheel
        windows.mover.gap = wished.gap
        windows.mover.followsPointer = wished.follows
        windows.isEnabled = wished.isOn
    }

    private func observe() {
        let wished = withObservationTracking {
            (enabled: settings.notchEnabled, draws: settings.hidesMenuBarItem, pointer: settings.notchOpensByPointer, sign: settings.notchShowsSign,
             messages: settings.notchTellsFinished || settings.notchTellsWaiting, calendar: settings.calendarEnabled,
             hidden: settings.hiddenCalendars, tools: settings.tools, addresses: settings.homeAddresses, homeMessages: settings.homeMessages)
        } onChange: { [weak self] in
            Task { @MainActor in self?.observe() }
        }
        panel.opensByPointer = wished.pointer
        // Without the menu bar item the notch is the only way in, so each display has one.
        panel.drawsMissingNotch = wished.draws
        panel.isEnabled = wished.enabled
        // Nothing shows them without the notch panel, so nothing is asked either.
        calendar.hidden = wished.hidden
        calendar.isEnabled = wished.enabled && wished.calendar
        if !wished.enabled || !wished.tools.contains(.monitor) { monitor.restore() }
        if wished.enabled { chat.start() } else { chat.stop() }
        home.addresses = wished.enabled ? wished.addresses : []
        home.announces = wished.homeMessages
        let needsLoop = wished.messages || (wished.enabled && wished.sign)
        if needsLoop, loop == nil { loop = Task { [weak self] in await self?.watch() } }
        if !needsLoop {
            loop?.cancel()
            loop = nil
            turns = TurnWatch()
        }
        showSign()
    }

    // MARK: While open

    func opened() {
        home.isPanelVisible = true
        calendar.refresh()
        windows.refresh()
        if settings.tools.contains(.tailscale) { Task { await tailscale.refresh() } }
        if settings.tools.contains(.monitor) {
            monitor.isPanelVisible = true
            monitor.refresh()
        }
        readAddresses()
        showSign()
    }

    func closed() {
        home.isPanelVisible = false
        monitor.isPanelVisible = false
        chat.openID = nil
        showSign()
    }

    /// Together with the sessions, every 2 seconds.
    func readAddresses() {
        let now = MacAddresses.current()
        if now != addresses { addresses = now }
    }

    // MARK: While closed

    private func watch() async {
        while !Task.isCancelled {
            if !AgentsModel.isDisplayAsleep, !settings.showsSampleData {
                // An open panel reads them itself, more often.
                if !model.isPopoverVisible { await model.readSessions(brief: true) }
                guard !Task.isCancelled else { return }
                for event in turns.observe(model.snapshot.conversations, now: .now) { say(event) }
                turn += 1
                calendar.tick(now: .now)
                showSign()
            }
            try? await Task.sleep(for: .seconds(Self.interval))
        }
    }

    private func say(_ event: TurnWatch.Event) {
        let session = event.session, name = session.agent.title
        let icon = AnyView(AgentGlyph(agent: session.agent, size: 20).foregroundStyle(Palette.agent(session.agent, .dark)))
        switch event.kind {
        case .finished:
            guard settings.notchTellsFinished else { return }
            panel.say(NotchMessage(icon: icon, title: "\(name) is done", detail: session.name, symbol: "checkmark.circle.fill",
                                   color: Palette.color(.calm, .dark)) { SessionWindow.open(session) })
        case .needsYou:
            guard settings.notchTellsWaiting else { return }
            let said = panel.say(NotchMessage(icon: icon, title: "\(name) needs you", detail: session.name, symbol: "hand.raised.fill",
                                              color: Palette.color(.warm, .dark)) { SessionWindow.open(session) })
            // An answer is waited for: without a notch it is still said.
            if !said { notifier.post(title: "\(name) needs you", body: session.name, identifier: "needs-\(session.id)") }
        }
    }

    private func homeChanged(_ transition: HomeWatch.Transition, _ status: HomeStatus) {
        let isDown = transition == .wentDown
        let color = isDown ? Palette.color(.hot, .dark) : Palette.color(.calm, .dark)
        let title = isDown ? "Home is not working" : "Home works again"
        let said = panel.say(NotchMessage(icon: AnyView(Image(systemName: "house.fill").font(.system(size: 18)).foregroundStyle(color)), title: title,
                                          detail: status.cause ?? "", symbol: isDown ? "exclamationmark.triangle.fill" : "checkmark.circle.fill",
                                          color: color) { [weak self] in self?.panel.open(pinned: true) })
        if !said { notifier.post(title: title, body: status.cause ?? "", identifier: "home") }
    }

    private func chatArrived(_ account: ChatModel.Account, _ note: ChatNote) {
        guard settings.chatMessages else { return }
        let hides = settings.chatHidesText
        let icon = AnyView(Image(systemName: "bubble.left.fill").font(.system(size: 17)).foregroundStyle(Palette.color(.calm, .dark)))
        panel.say(NotchMessage(icon: icon, title: hides ? account.name : "\(note.title) \u{00B7} \(account.name)", detail: hides ? "New message" : note.text,
                               symbol: "arrowshape.turn.up.left.fill", color: .white.opacity(0.7)) { [weak self] in
            self?.panel.open(pinned: true)
            self?.openChat(account.id)
            self?.chat.choose(note, of: account.id)
        })
    }

    /// Shows an account's chats in the panel, which then stays: a half-written answer must
    /// not go away with the pointer.
    func openChat(_ id: UUID) {
        chat.openID = id
        chat.markRead(id)
        panel.pin()
    }

    // MARK: Live sign

    private func showSign() {
        guard settings.notchEnabled, settings.notchShowsSign, !panel.isOpen else { return show(nil) }
        let now = Date()
        if let next = calendar.agenda.next, calendar.access == .allowed, (0...600).contains(next.start.timeIntervalSince(now)) {
            return show(.meeting("in \(max(1, Int((next.start.timeIntervalSince(now) / 60).rounded(.up)))) min"))
        }
        let turns = WorkingAgents.turns(model.snapshot, order: model.agents)
        guard !turns.isEmpty else { return show(nil) }
        switch turns[turn % turns.count] {
        case .limits(let agent):
            let limits = WorkingAgents.limits(of: agent, in: model.snapshot, at: now)
            show(.agent(agent, left: figure("5h", limits.short, now: now), right: figure("Week", limits.weekly, now: now)))
        case .session(let session):
            let sessions = model.snapshot.conversations, working = sessions.filter(\.isBusy).count
            show(.agent(session.agent,
                        left: .init(name: "", value: session.isWaiting ? "Waits" : "Working", detail: session.project,
                                    color: Palette.nsColor(session.isWaiting ? .warm : .calm, dark: true)),
                        right: .init(name: "", value: "\(working) working", detail: "\(sessions.count) open", color: .white)))
        }
    }

    /// The same beside each notch.
    private func show(_ content: NotchSignController.Content?) {
        let notches = content == nil ? [] : panel.notches
        while signs.count < notches.count { signs.append(NotchSignController()) }
        for (index, sign) in signs.enumerated() { sign.show(content, at: notches.indices.contains(index) ? notches[index] : nil) }
    }

    private func figure(_ name: String, _ limit: UsageLimit?, now: Date) -> NotchSignController.Figure {
        guard let limit else { return .init(name: name, value: "\u{2013}", detail: "no figure", color: .white) }
        let level = Palette.level(limit.percentUsed)
        return .init(name: name, value: Format.percent(limit.percentUsed), detail: limit.resetText(at: now, asClock: settings.showsResetClock) ?? "",
                     color: level == .calm ? .white : Palette.nsColor(level, dark: true))
    }
}

/// The page with what the models say now.
struct NotchPage: View {
    let notch: NotchCoordinator
    @Environment(AgentsModel.self) private var model
    @Environment(StatusModel.self) private var status
    @Environment(AppSettings.self) private var settings

    var body: some View {
        NotchOverview(context: OverviewContext(
            snapshot: model.snapshot, agents: settings.agents, sections: settings.sections,
            statuses: status.statuses, statusProblems: status.problems,
            isRefreshing: model.isRefreshing || status.isRefreshing,
            sessionsReadAt: { model.sessionsReadAt }, showsForecast: settings.showsForecast,
            onRefresh: { model.refresh(.manual); status.refresh(.manual); notch.calendar.refresh() },
            onAccountAction: { _, action in leave { model.perform(action) } },
            lid: AppDependencies.shared.lid,
            onSettings: { leave { AppDependencies.shared.settingsWindow.show() } },
            onQuit: { NSApp.terminate(nil) }),
            extras: extras, notch: notch.panel.notch?.size ?? CGSize(width: 185, height: 32),
            onNotchClicked: { notch.panel.clicked() })
            .task {
                while !Task.isCancelled {
                    notch.readAddresses()
                    notch.calendar.tick(now: .now)
                    try? await Task.sleep(for: .seconds(AgentsModel.sessionInterval))
                }
            }
    }

    /// Goes to a window of its own: the panel makes room for it.
    private func leave(_ action: () -> Void) {
        notch.panel.close()
        action()
    }

    private var extras: NotchExtras {
        var extras = NotchExtras(addresses: notch.addresses)
        if notch.calendar.access == .allowed {
            let choices = notch.calendar.calendars
            extras.agenda = notch.calendar.agenda
            extras.look = { event in
                let choice = choices.first { $0.id == event.calendarID }
                return (choice?.kind ?? event.account, choice?.color.map { Color(cgColor: $0) } ?? Palette.agent(.geminiApp, .dark))
            }
        }
        let chat = notch.chat
        // Signing in is a matter of Settings alone: an account that is signed out is not shown here.
        let signedIn = chat.accounts.filter { chat.state(of: $0.id) != .signedOut }
        if !signedIn.isEmpty {
            extras.chat = ChatCard.Content(
                accounts: signedIn.map { account in
                    let state: ChatCard.Account.State = switch chat.state(of: account.id) {
                    case .loading, .signedOut: .loading
                    case .ready: .ready
                    case .unavailable: .unavailable
                    }
                    return .init(id: account.id, name: account.name, state: state, unread: chat.unread(of: account.id))
                },
                lines: signedIn.flatMap { account in
                    chat.notes[account.id, default: []].map { .init(id: $0.id, account: account.id, title: $0.title, text: $0.text, at: $0.at) }
                },
                onOpen: { id, note in
                    if let note = chat.notes[id, default: []].first(where: { $0.id == note }) { chat.choose(note, of: id) }
                    notch.openChat(id)
                }, onBrowser: { id in leave { chat.openInBrowser(id) } })
            if let id = chat.openID, let account = chat.accounts.first(where: { $0.id == id }), let page = chat.view(for: id) {
                extras.page = AnyView(ChatPageView(name: account.name, page: page, notch: notch.panel.notch?.size ?? .zero, onBack: { chat.openID = nil }, onBrowser: { leave { chat.openInBrowser(id) } }))
            }
        }
        extras.tools = settings.tools.compactMap(tool)
        let home = notch.home
        if settings.showsHome || home.reach != .off {
            extras.tools.append(.home(.init(reach: home.reach, status: home.status,
                                            onOpen: { if let page = home.page { leave { NSWorkspace.shared.open(page) } } },
                                            onSetUp: { leave { AppDependencies.shared.settingsWindow.show(pane: AppSettingsPane.home) } })))
        }
        extras.onSession = { session in leave { SessionWindow.open(session) } }
        extras.onHistory = { leave { AppDependencies.shared.settingsWindow.show(pane: AppSettingsPane.history) } }
        return extras
    }

    private func tool(_ kind: AppSettings.Tool) -> NotchTool? {
        let tailscale = notch.tailscale
        switch kind {
        case .tailscale:
            return .tailscale(.init(state: tailscale.state, problem: tailscale.problem, isTurning: tailscale.isTurning,
                                    turn: { on in Task { await tailscale.turn(on: on) } },
                                    setExitNode: { address in Task { await tailscale.setExitNode(address) } },
                                    openApp: { leave { TailscaleTool.openApp() } }))
        case .windows:
            return .windows(isAllowed: notch.windows.isAllowed, buttons: settings.windowButtons,
                            setUp: { leave { AppDependencies.shared.settingsWindow.show(pane: AppSettingsPane.windows) } },
                            perform: { action in leave { notch.windows.perform(action) } })
        case .lid: return .lid
        case .monitor:
            let monitor = notch.monitor
            return .monitor(monitor.displays.map { .init(id: $0.id, name: $0.name, brightness: $0.brightness, isSoftware: $0.isSoftware) }) { monitor.set($1, for: $0) }
        }
    }
}
