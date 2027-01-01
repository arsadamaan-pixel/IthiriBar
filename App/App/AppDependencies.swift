import OSLog
import AppKit
import SwiftUI
import IthiriBarKit

/// Composition root. Created in `applicationWillFinishLaunching`, before any scene exists.
final class AppDependencies {
    private(set) static var shared: AppDependencies!

    let settings: AppSettings
    let model: AgentsModel
    /// What the agents' own status pages say. Its own model: it asks public pages on a
    /// cadence of its own and must keep asking with nothing on screen.
    let status: StatusModel
    let notifier = Notifier()
    let lid = LidSwitch()
    let updater = Updater()
    let notch: NotchCoordinator
    let history = HistoryKeeper()
    private let hotKey = HotKey()
    /// Which marks each window has been announced at; kept across launches.
    let usageAlerts = UsageAlerts()
    /// Where each panel is: the popover and the Dock window keep their own place, so
    /// opening one does not move the other.
    let popoverNavigation = PanelNavigation()
    let windowNavigation = PanelNavigation()
    let statusItem: StatusItemController
    let loginItem = LoginItemController()
    let settingsWindow: SettingsWindowController
    /// The Dock presence: the popover off the Dock icon, and the same panel in a window.
    let dockWindow: PanelWindowController
    let dockAnchor = DockIconAnchor()
    private var notificationsObserved = false
    /// Whose turn it is in the menu bar.
    private var turn = 0

    private init() {
        settings = AppSettings()
        model = AgentsModel()
        status = StatusModel()
        statusItem = StatusItemController()
        notch = NotchCoordinator(settings: settings, model: model, notifier: notifier)
        let settings = settings, loginItem = loginItem, model = model, status = status
        let windowNavigation = windowNavigation
        dockWindow = PanelWindowController(title: "IthiriBar", minimumSize: NSSize(width: 330, height: 300)) {
            AnyView(DockWindowView().environment(model).environment(status).environment(windowNavigation)
                .environment(settings))
        }
        settingsWindow = SettingsWindowController(
            size: SettingsShell<AppSettingsPane, EmptyView>.size,
            minimumSize: SettingsShell<AppSettingsPane, EmptyView>.minimumSize,
            initialPane: AppSettingsPane.general
        ) { selection in
            AnyView(SettingsView(selection: selection).environment(settings).environment(loginItem).environment(model))
        }
        wire()
    }

    static func bootstrap() {
        guard shared == nil else { return }
        shared = AppDependencies()
    }

    private func wire() {
        observeNotifications()
        let model = model
        let settings = settings
        let status = status
        let popoverNavigation = popoverNavigation
        statusItem.panelRoot = {
            AnyView(PopoverView().environment(model).environment(status).environment(popoverNavigation)
                .environment(settings))
        }
        notifier.onOpen = { [weak self] in self?.showPanel() }
        status.onTransition = { [weak self] agent, transition, reading in
            self?.announce(transition, for: agent, status: reading)
        }
        statusItem.onOpenSettings = { [weak self] in self?.settingsWindow.show() }
        lid.onStopped = { [weak self] in self?.notifier.post(title: "Keep awake", body: $0, identifier: "lid") }
        statusItem.onQuit = { NSApp.terminate(nil) }
        statusItem.onPanelOpened = { [weak self] in
            self?.panelVisibilityChanged()
            model.refresh(.popoverOpened)
            status.refresh(.popoverOpened)
        }
        let notch = notch
        notch.panel.root = {
            AnyView(NotchPage(notch: notch).environment(model).environment(status).environment(settings))
        }
        notch.panel.onNotchChanged = { [weak self] in
            self?.updateStatusItem()
            self?.notch.showSign()
        }
        notch.panel.onOpened = { [weak self] in
            self?.panelVisibilityChanged()
            notch.opened()
            model.refresh(.popoverOpened)
            status.refresh(.popoverOpened)
        }
        notch.panel.onClosed = { [weak self] in
            self?.panelVisibilityChanged()
            notch.closed()
        }
        statusItem.onPanelClosed = { [weak self] in
            self?.dockAnchor.release()
            self?.panelVisibilityChanged()
            // A menu bar panel opens on the thing it is for, not on wherever you were.
            self?.popoverNavigation.reset()
        }
        dockWindow.onVisibilityChange = { [weak self] visible in
            self?.panelVisibilityChanged()
            if !visible { self?.windowNavigation.reset() }
            if visible {
                model.refresh(.popoverOpened)
                status.refresh(.popoverOpened)
            }
        }
    }

    /// One settled change of state, filtered by what the user asked to hear about. The
    /// model decides *that* something changed; this decides whether to say it. Which
    /// agents is already settled: the model only watches the ones the panel shows.
    private func announce(_ transition: StatusWatch.Transition, for agent: Agent, status reading: ServiceStatus) {
        switch transition {
        case .wentDown: guard settings.notifiesDown else { return }
        case .cameBack: guard settings.notifiesBack else { return }
        }
        notifier.post(transition, for: agent, status: reading)
    }

    /// The panel is "on screen" while the popover, the Dock window or the notch shows it; the
    /// model reads faster then.
    private func panelVisibilityChanged() {
        model.isPopoverVisible = statusItem.isPopoverShown || dockWindow.isVisible || notch.panel.isOpen
    }

    /// A click on the app's icon in the Dock: the popover, hanging off that icon, as the
    /// menu bar icon opens it. A second click closes it. When the pointer says the click
    /// did not come from the Dock (Finder, Spotlight), the panel opens as `showPanel` does.
    func showPanelFromDock() {
        // Not in the Dock, yet clicked there: the icon is one the user pinned ("Keep in
        // Dock"). That is a launch, so the panel opens where the app lives - the menu bar.
        guard settings.presence.inDock else {
            showPanel()
            return
        }
        guard settings.dockClickOpens == .popover else {
            dockWindow.show()
            return
        }
        showPopoverFromDock()
    }

    /// The popover off the Dock icon whatever the click setting says; toggles when it is
    /// already up. Falls back to `showPanel()` when the pointer is not on the Dock.
    func showPopoverFromDock() {
        if statusItem.isPopoverShown {
            statusItem.closePopover()
            return
        }
        guard let anchor = dockAnchor.dockIconUnderPointer() else {
            showPanel()
            return
        }
        statusItem.showPopover(from: anchor.view, edge: anchor.edge)
    }

    /// What `ithiribar://open` and the Window menu open: the window when the app is in the
    /// Dock, the popover off the menu bar item otherwise.
    func showPanel() {
        if hidesStatusItem {
            notch.panel.open(pinned: true)
        } else if settings.dockEnabled || !statusItem.isInstalled {
            dockWindow.show()
        } else {
            statusItem.showPopover()
        }
    }

    func start() {
        observeSettings()
        observeDock()
        observeGauge()
        rotateGauge()
        observeUsageAlerts()
        observeAppearance()
        observeLid()
        loginItem.refresh()
        observeAwake()
        lid.start(withLid: settings.awakeAtStart.withLid)
        notch.start()
        hotKey.onPress = { [weak self] in self?.togglePanel() }
        if !hotKey.set(settings.shortcut) { Log.app.notice("the shortcut is taken by another app") }
        model.start()
        status.start()
        updater.canRestart = { [weak self] in self?.isIdle ?? false }
        updater.start()
        if let version = updater.newVersion() {
            let color = Palette.color(.calm, .dark)
            notch.panel.say(NotchMessage(icon: AnyView(Image(systemName: "arrow.down.circle").font(.system(size: 16)).foregroundStyle(color)),
                                         title: "Updated to \(version)", detail: "IthiriBar", symbol: "checkmark.circle.fill", color: color) { [weak self] in
                self?.showPanel()
            })
        }
        Log.app.notice("IthiriBar started")
    }

    /// Nothing of the app is open, and a restart would not end "Keep awake".
    private var isIdle: Bool {
        !notch.panel.isOpen && !statusItem.isPopoverShown
            && !NSApp.windows.contains { $0.isVisible && $0.styleMask.contains(.titled) }
            && LidRule.outlivesRestart(isOn: lid.isOn, holdsLid: lid.holdsLid, hasEnd: lid.endsAt != nil,
                                       startsWithLid: settings.awakeAtStart.withLid, isLidShut: LidGuard.isLidShut)
    }

    /// False when macOS refuses it; the old one then stays.
    func setShortcut(_ shortcut: Shortcut?) -> Bool {
        guard hotKey.set(shortcut) else { return false }
        settings.shortcut = shortcut
        return true
    }

    private func togglePanel() {
        if notch.panel.notch != nil { return notch.panel.toggle() }
        if statusItem.isInstalled { statusItem.togglePopover() } else { showPanel() }
    }

    private func observeAwake() {
        let (withLid, screen, hours) = withObservationTracking {
            (settings.awakeWithLid, settings.awakeScreen, settings.awakeHours)
        } onChange: { [weak self] in
            Task { @MainActor in self?.observeAwake() }
        }
        lid.wantsLid = withLid
        lid.wantsScreen = screen
        lid.hours = hours
    }

    /// That the Mac will not sleep must be seen without opening anything.
    private func observeLid() {
        statusItem.keepsAwake = withObservationTracking {
            lid.isOn
        } onChange: { [weak self] in
            Task { @MainActor in self?.observeLid() }
        }
    }

    /// Settings flow into the model; the model never reads UserDefaults itself.
    private func observeSettings() {
        let (agents, sample, checksStatus) = withObservationTracking {
            (settings.agents, settings.showsSampleData, settings.checksStatus)
        } onChange: { [weak self] in
            Task { @MainActor in self?.observeSettings() }
        }
        model.agents = agents
        model.showsSampleData = sample
        status.agents = agents.filter { $0.statusPage != nil }
        status.isEnabled = checksStatus
        status.showsSampleData = sample
    }

    /// macOS is asked for permission the first time the user asks to be told something,
    /// not at launch: a menu bar app that wants notifications before it has anything to
    /// say is asking about a feature the user has not met yet.
    private func observeNotifications() {
        let announces = withObservationTracking {
            settings.announcesAnything || settings.alertsAnything
        } onChange: { [weak self] in
            Task { @MainActor in self?.observeNotifications() }
        }
        // The first pass only starts the observation. The defaults have every switch on,
        // and asking because of a default is asking at launch by another name; permission
        // is asked when the user turns one on, and otherwise when there is a first message
        // to show, which is when the request explains itself.
        guard notificationsObserved else { notificationsObserved = true; return }
        guard announces else { return }
        Task { await notifier.requestAuthorization() }
    }

    /// The user's appearance choice goes to the app's windows, never through
    /// `NSApp.appearance`: that would drag the status item along and draw a black glyph on a
    /// dark menu bar.
    private func observeAppearance() {
        let appearance = withObservationTracking {
            settings.appearance
        } onChange: { [weak self] in
            Task { @MainActor in self?.observeAppearance() }
        }
        statusItem.appearance = appearance.nsAppearance
        settingsWindow.appearance = appearance.nsAppearance
        dockWindow.appearance = appearance.nsAppearance
        notch.panel.appearance = appearance.nsAppearance
    }

    /// Where the app's icon goes: the menu bar, the Dock, or both. One is always on.
    private func observeDock() {
        let presence = withObservationTracking {
            _ = (settings.hidesMenuBarItem, settings.notchEnabled)
            return settings.presence
        } onChange: { [weak self] in
            Task { @MainActor in self?.observeDock() }
        }
        DockPresence.set(presence.inDock)
        updateStatusItem()
        if !presence.inDock, dockWindow.isVisible { dockWindow.close() }
    }

    /// Also while "Keep awake" is on: its tile in the panel tells so.
    private var hidesStatusItem: Bool {
        settings.presence.inMenuBar && settings.hidesMenuBarItem && settings.notchEnabled && notch.panel.notch != nil
    }

    private func updateStatusItem() {
        if settings.presence.inMenuBar && !hidesStatusItem {
            let wasInstalled = statusItem.isInstalled
            statusItem.install()
            if !wasInstalled { refreshGauge() }
        } else {
            statusItem.remove()
        }
    }

    /// Each new snapshot is held against the marks the user chose, and what it crosses is
    /// said once. Sample data is not anyone's usage and is never announced.
    private func observeUsageAlerts() {
        let (snapshot, sample, windows, thresholds) = withObservationTracking {
            (model.snapshot, model.isShowingSample, settings.alertWindows, settings.alertThresholds)
        } onChange: { [weak self] in
            Task { @MainActor in self?.observeUsageAlerts() }
        }
        guard !sample else { return }
        let now = Date()
        history.record(snapshot.limits.filter { !snapshot.isStale($0.agent, at: now) })
        for alert in usageAlerts.observe(snapshot.limits.filter { !snapshot.isStale($0.agent, at: now) }, watching: Set(windows), thresholds: thresholds, now: now) {
            notifier.post(alert, now: now)
        }
    }

    /// The status item gives each provider a turn of three seconds, or shows the symbol when
    /// the gauge is off. A turn only draws what is already known; it asks nobody.
    private func observeGauge() {
        withObservationTracking {
            _ = (model.snapshot, settings.gaugeEnabled, settings.gaugeShowsName, model.agents, status.failing)
        } onChange: { [weak self] in
            Task { @MainActor in self?.observeGauge() }
        }
        refreshGauge()
    }

    private func refreshGauge() {
        guard statusItem.isInstalled else { return }
        let failing = status.failing
        statusItem.gauge = settings.gaugeEnabled ? MenuBarGauge.make(from: model.snapshot, agents: model.agents, turn: turn, showsName: settings.gaugeShowsName, now: .now) : nil
        statusItem.alert = !failing.isEmpty
        let unwell = failing.map(\.title).joined(separator: ", ")
        statusItem.summary = failing.isEmpty ? "IthiriBar"
            : "IthiriBar: \(unwell) \(failing.count == 1 ? "is" : "are") down"
    }

    private func rotateGauge() {
        Task {
            while true {
                try? await Task.sleep(for: .seconds(3))
                guard statusItem.isInstalled, settings.gaugeEnabled, !AgentsModel.isDisplayAsleep else { continue }
                turn += 1
                statusItem.gauge = MenuBarGauge.make(from: model.snapshot, agents: model.agents, turn: turn,
                                                     showsName: settings.gaugeShowsName, now: .now)
            }
        }
    }
}
