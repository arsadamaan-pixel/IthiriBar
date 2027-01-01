import AppKit
import SwiftUI
import IthiriBarKit

/// Joins the notch's window, the live sign, the messages and the models behind the cards.
/// Everything here is off, or asks nobody, until its switch is on.
@Observable
final class NotchCoordinator {
    @ObservationIgnored let panel = NotchPanelController()
    @ObservationIgnored private var signs: [NotchSignController] = []
    @ObservationIgnored private let strip = NotchStrip()
    let calendar = CalendarModel()
    let tailscale = TailscaleTool()
    let home = HomeModel()
    let monitor = MonitorTool()
    let windows = WindowTool()
    private(set) var addresses = MacAddresses.choose(from: [], preferred: [])

    @ObservationIgnored private let settings: AppSettings
    @ObservationIgnored private let model: AgentsModel
    @ObservationIgnored private let notifier: Notifier
    @ObservationIgnored private var turns = TurnWatch()
    @ObservationIgnored private var meetings = MeetingWatch()
    @ObservationIgnored private var turn = 0
    @ObservationIgnored private var needsSessions = false
    @ObservationIgnored private var loop: Task<Void, Never>?

    /// Between two looks at the sessions while no panel is open, and between two agents on the sign.
    private static let interval: TimeInterval = 5

    init(settings: AppSettings, model: AgentsModel, notifier: Notifier) {
        self.settings = settings
        self.model = model
        self.notifier = notifier
        panel.onSpaceChanged = { [weak self] in
            // The colour of the app before.
            self?.strip.show(at: nil)
            self?.showSign()
        }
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
             signInFullScreen: settings.notchSignInFullScreen, takesColor: settings.notchTakesAppColor,
             messages: settings.notchTellsFinished || settings.notchTellsWaiting, calendar: settings.calendarEnabled,
             hidden: settings.hiddenCalendars, tools: settings.tools, addresses: settings.homeAddresses, homeMessages: settings.homeMessages)
        } onChange: { [weak self] in
            Task { @MainActor in self?.observe() }
        }
        panel.opensByPointer = wished.pointer
        panel.showsSign = wished.sign
        panel.showsSignInFullScreen = wished.signInFullScreen
        // Without the menu bar item the notch is the only way in, so each display has one.
        panel.drawsMissingNotch = wished.draws
        panel.isEnabled = wished.enabled
        // Nothing shows them without the notch panel, so nothing is asked either.
        calendar.hidden = wished.hidden
        calendar.isEnabled = wished.enabled && wished.calendar
        if !wished.enabled || !wished.tools.contains(.monitor) { monitor.restore() }
        home.addresses = wished.enabled ? wished.addresses : []
        home.announces = wished.homeMessages
        // "Needs you" is said as a notification without the notch panel.
        needsSessions = wished.messages || (wished.enabled && wished.sign)
        let needsLoop = needsSessions || (wished.enabled && wished.calendar)
        if needsLoop, loop == nil { loop = Task { [weak self] in await self?.watch() } }
        if !needsSessions { turns = TurnWatch() }
        if !wished.enabled || !wished.calendar { meetings = MeetingWatch() }
        if !needsLoop {
            loop?.cancel()
            loop = nil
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
        showSign()
    }

    /// Together with the sessions, every 2 seconds.
    func readAddresses() {
        guard settings.notchShowsAddresses else { return }
        let now = MacAddresses.current()
        if now != addresses { addresses = now }
    }

    // MARK: While closed

    private func watch() async {
        while !Task.isCancelled {
            if !AgentsModel.isDisplayAsleep, !settings.showsSampleData {
                if needsSessions {
                    // An open panel reads them itself, more often.
                    if !model.isPopoverVisible { await model.readSessions(brief: true) }
                    guard !Task.isCancelled else { return }
                    for event in turns.observe(model.snapshot.conversations, now: .now) { say(event) }
                    turn += 1
                }
                if calendar.access == .allowed {
                    let now = Date()
                    if !panel.isOpen { calendar.tick(now: now) }
                    for event in meetings.observe(calendar.shownEvents, now: now) { say(event) }
                } else { meetings = MeetingWatch() }
                showSign()
            }
            try? await Task.sleep(for: .seconds(Self.interval))
        }
    }

    private func say(_ event: TurnWatch.Event) {
        let session = event.session, name = session.agent.title
        let icon = AnyView(AgentGlyph(agent: session.agent, size: 16).foregroundStyle(Palette.agent(session.agent, .dark)))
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
            if !said { notifier.post(title: "\(name) needs you", body: "A session waits for your answer.", identifier: "needs-\(session.id)") }
        }
    }

    private func say(_ event: MeetingWatch.Event) {
        let meeting = event.meeting
        let title = "Meeting in \(event.minutesLeft) min"
        let name = meeting.title.isEmpty ? Format.clock(meeting.start, now: .now) : meeting.title
        // First, so that a long title does not push it out: it can still be answered before the meeting.
        let waiting = needsSessions ? WorkingAgents.waitingText(model.snapshot.conversations) : nil
        let detail = [waiting, name].compactMap { $0 }.joined(separator: " \u{00B7} ")
        let color = Palette.color(.warm, .dark)
        let said = panel.say(NotchMessage(icon: AnyView(Image(systemName: "calendar").font(.system(size: 16)).foregroundStyle(color)),
                                          title: title, detail: detail, symbol: "bell.fill", color: color,
                                          button: meeting.link.map { link in ("Join", { NSWorkspace.shared.open(link) }) }) { [weak self] in
            self?.panel.open(pinned: true)
        })
        if !said { notifier.post(title: title, body: waiting ?? "Open IthiriBar to see it.", identifier: "meeting-\(meeting.id)") }
    }

    private func homeChanged(_ transition: HomeWatch.Transition, _ status: HomeStatus) {
        let isDown = transition == .wentDown
        let color = isDown ? Palette.color(.hot, .dark) : Palette.color(.calm, .dark)
        let title = isDown ? "Home is not working" : "Home works again"
        let said = panel.say(NotchMessage(icon: AnyView(Image(systemName: "house.fill").font(.system(size: 14)).foregroundStyle(color)), title: title,
                                          detail: status.cause ?? "", symbol: isDown ? "exclamationmark.triangle.fill" : "checkmark.circle.fill",
                                          color: color) { [weak self] in self?.panel.open(pinned: true) })
        if !said { notifier.post(title: title, body: "Open IthiriBar for the details.", identifier: "home") }
    }

    // MARK: Live sign

    func showSign() {
        guard settings.notchEnabled, settings.notchShowsSign, !panel.isOpen else { return show(nil) }
        let now = Date()
        let turns = WorkingAgents.turns(model.snapshot, order: model.agents)
        guard !turns.isEmpty else { return show(nil) }
        switch turns[turn % turns.count] {
        case .limits(let agent):
            let limits = WorkingAgents.limits(of: agent, in: model.snapshot, at: now)
            show(.init(agent: agent, left: figure("5h", limits.short, agent, now: now), right: figure("7d", limits.weekly, agent, now: now)))
        case .session(let session):
            show(.session(session, among: model.snapshot.conversations))
        }
    }

    /// The same beside each notch.
    private func show(_ content: NotchSignController.Content?) {
        // Nobody works: nothing lies over a film in full screen.
        let isRunning = WorkingAgents.isRunning(model.snapshot, order: model.agents)
        let places = content == nil ? [] : panel.signPlaces.filter { isRunning || !$0.isFullScreen }
        while signs.count < places.count { signs.append(NotchSignController()) }
        strip.show(at: settings.notchTakesAppColor ? places.compactMap(\.strip).first : nil)
        // The user's own switch for movement, as for the logo and the Live line.
        let runs = UserDefaults.standard.object(forKey: OrbitStyle.animatesKey) as? Bool ?? true
        for (index, sign) in signs.enumerated() {
            let place = places.indices.contains(index) ? places[index] : nil
            sign.show(content, at: place?.notch, isClear: place?.isFullScreen ?? false, runs: runs)
        }
    }

    private func figure(_ name: String, _ limit: UsageLimit?, _ agent: Agent, now: Date) -> NotchSignController.Figure {
        guard let limit else {
            return .init(name: name, value: "\u{2013}", detail: "no figure", color: .white, line: .pieces([.white.withAlphaComponent(0.2)]))
        }
        return .init(name: name, percent: limit.percentUsed, elapsed: limit.elapsed(at: now),
                     detail: limit.resetText(at: now, asClock: settings.showsResetClock) ?? "", agent: agent)
    }
}

extension NotchSignController.Figure {
    /// A limit: the agent's colour while calm, then the warning colours of the panel.
    init(name: String, percent: Double, elapsed: Double?, detail: String, agent: Agent) {
        let level = Palette.level(percent), warning = Palette.nsColor(level, dark: true), isCalm = level == .calm
        self.init(name: name, value: Format.percent(percent), detail: detail, color: isCalm ? .white : warning,
                  line: .meter(percent: percent, elapsed: elapsed, color: isCalm ? Palette.nsColor(agent) : warning))
    }
}

extension NotchSignController.Content {
    /// A running session: its state over its project, and one piece of line for every open session.
    static func session(_ session: Conversation, among all: [Conversation]) -> Self {
        func color(_ one: Conversation) -> NSColor {
            one.isWaiting ? Palette.nsColor(.warm, dark: true) : one.isBusy ? Palette.nsColor(.calm, dark: true) : .white.withAlphaComponent(0.25)
        }
        // Waiting first, then at work, then idle: the pieces keep their places while nothing changes.
        let sorted = all.filter(\.isWaiting) + all.filter { $0.isBusy && !$0.isWaiting } + all.filter { !$0.isBusy && !$0.isWaiting }
        return .init(agent: session.agent,
                     left: .init(name: "", value: session.isWaiting ? "Waits" : "Working", detail: session.project, color: color(session), line: .pieces([color(session)])),
                     right: .init(name: "", value: "\(all.filter(\.isBusy).count) working", detail: "\(all.count) open", color: .white, line: .pieces(sorted.map(color))))
    }
}

/// The page with what the models say now.
struct NotchPage: View {
    let notch: NotchCoordinator
    @Environment(AgentsModel.self) private var model
    @Environment(StatusModel.self) private var status
    @Environment(AppSettings.self) private var settings
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        NotchOverview(context: OverviewContext(
            snapshot: model.snapshot, agents: settings.agents, sections: settings.sections,
            statuses: status.statuses, statusProblems: status.problems,
            isRefreshing: model.isRefreshing || status.isRefreshing,
            readingAgents: model.readingAgents, retryableAgents: model.retryableAgents,
            sessionsReadAt: { model.sessionsReadAt }, showsForecast: settings.showsForecast,
            onRefresh: { model.refresh(.manual); status.refresh(.manual); notch.calendar.refresh() },
            onAccountAction: { agent, action in leave { model.perform(action, for: agent) } },
            onRetry: { model.retry($0) },
            lid: AppDependencies.shared.lid,
            onSettings: { leave { AppDependencies.shared.settingsWindow.show() } },
            onQuit: { NSApp.terminate(nil) }),
            extras: extras, notch: notch.panel.notch?.size ?? CGSize(width: 185, height: 32), style: settings.panelStyle,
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
        extras.showsAddresses = settings.notchShowsAddresses
        extras.showsSign = settings.notchShowsSign
        extras.onSignToggled = { settings.notchShowsSign.toggle() }
        if notch.calendar.access == .allowed {
            let choices = notch.calendar.calendars
            extras.agenda = notch.calendar.agenda
            extras.look = { event in
                let choice = choices.first { $0.id == event.calendarID }
                return (choice?.kind ?? event.account, choice?.color.map { Color(cgColor: $0) } ?? Palette.agent(.geminiApp, scheme))
            }
        } else if notch.calendar.access == .refused {
            extras.calendarNeedsPermission = true
            extras.onCalendarSetUp = { leave { CalendarModel.openPrivacy() } }
        }
        extras.tools = settings.tools.compactMap(tool)
        let home = notch.home
        if settings.showsHome || home.reach != .off {
            extras.tools.append(.home(.init(reach: home.reach, status: home.status,
                                            onOpen: { if let page = home.page { leave { NSWorkspace.shared.open(page) } } },
                                            onSetUp: { leave { AppDependencies.shared.settingsWindow.show(pane: AppSettingsPane.home) } })))
        }
        extras.onSession = { session in leave { SessionWindow.open(session) } }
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
            return .windows(isAllowed: notch.windows.isAllowed, isListening: notch.windows.isListening, buttons: settings.windowButtons,
                            setUp: { leave { AppDependencies.shared.settingsWindow.show(pane: AppSettingsPane.windows) } },
                            retry: { notch.windows.refresh() },
                            perform: { action in leave { notch.windows.perform(action) } })
        case .lid: return .lid
        case .monitor:
            let monitor = notch.monitor
            return .monitor(monitor.displays.map { .init(id: $0.id, name: $0.name, brightness: $0.brightness, isSoftware: $0.isSoftware) }) { monitor.set($1, for: $0) }
        }
    }
}
