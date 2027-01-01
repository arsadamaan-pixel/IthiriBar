import Foundation
import Observation
import IthiriBarKit

/// The handful of settings v1 has, backed by UserDefaults. Nothing is added here for a
/// feature that "might want" it.
@Observable
final class AppSettings {
    private enum Keys {
        static let gauge = "gaugeEnabled"
        static let gaugeName = "gaugeShowsName"
        /// Stored as exclusions, so an agent added by an update is on until turned off.
        static let disabledAgents = "disabledAgents"
        static let sectionOrder = "sectionOrder"
        static let conversations = "showsConversations"
        static let appearance = "appearance"
        static let panelStyle = "panelStyle"
        static let presence = "presence"
        static let dockClick = "dockClickOpens"
        static let panelOpacity = panelOpacityKey
        static let sampleData = "sampleData"
        /// Shared with `OverviewView`'s `@AppStorage`: clicking a time in the panel flips it too.
        static let resetClock = "showsResetClock"
        static let statusChecks = "statusChecks"
        static let notifiesDown = "notifiesDown"
        static let notifiesBack = "notifiesBack"
        static let alertWindows = "usageAlertWindows"
        static let alertThresholds = "usageAlertThresholds"
        static let notch = "notchEnabled"
        static let hidesMenuBarItem = "hidesMenuBarItem"
        static let notchPointer = "notchOpensByPointer"
        static let notchSign = "notchShowsSign"
        static let notchSignInFullScreen = "notchSignInFullScreen"
        static let notchTakesAppColor = "notchTakesAppColor"
        static let notchAddresses = "notchShowsAddresses"
        static let tellsFinished = "notchTellsFinished"
        static let tellsWaiting = "notchTellsWaiting"
        static let forecast = "showsForecast"
        static let calendar = "calendarEnabled"
        static let hiddenCalendars = "hiddenCalendars"
        static let tools = "notchTools"
        static let homeAddresses = "homeAddresses"
        static let homeMessages = "homeMessages"
        static let shortcut = "panelShortcut"
        static let showsHome = "showsHome"
        static let awakeWithLid = "awakeWithLid"
        static let awakeScreen = "awakeScreen"
        static let awakeHours = "awakeHours"
        static let awakeAtStart = "awakeAtStart"
        static let windowTrigger = "windowTrigger"
        static let windowKeys = "windowKeys"
        static let windowButtons = "windowButtons"
        static let windowGap = "windowGap"
        static let windowWheel = "windowWheel"
        static let windowsFollowPointer = "windowsFollowPointer"
    }

    private let defaults: UserDefaults

    /// The menu bar gauge instead of the symbol. On by default.
    var gaugeEnabled: Bool {
        didSet { defaults.set(gaugeEnabled, forKey: Keys.gauge) }
    }

    /// The provider's name in the menu bar instead of its logo.
    var gaugeShowsName: Bool {
        didSet { defaults.set(gaugeShowsName, forKey: Keys.gaugeName) }
    }

    /// Where the app's own icon goes. One of the two is always on, so there is always a
    /// way back to the app - which is why this is one setting with three values rather
    /// than two switches that could both be off.
    enum Presence: String, CaseIterable {
        case menuBar, dock, both

        var title: String {
            switch self {
            case .menuBar: "The menu bar"
            case .dock: "The Dock"
            case .both: "Both"
            }
        }

        var inMenuBar: Bool { self != .dock }
        var inDock: Bool { self != .menuBar }
    }

    var presence: Presence {
        didSet { defaults.set(presence.rawValue, forKey: Keys.presence) }
    }

    /// In the Dock (alone or with the menu bar).
    var dockEnabled: Bool { presence.inDock }

    /// What a click on the Dock icon opens.
    enum DockClick: String, CaseIterable {
        case popover, window

        var title: String {
            switch self {
            case .popover: "The panel, above the Dock"
            case .window: "A window"
            }
        }
    }

    var dockClickOpens: DockClick {
        didSet { defaults.set(dockClickOpens.rawValue, forKey: Keys.dockClick) }
    }

    /// The agents the popover and the gauge take into account.
    var enabledAgents: Set<Agent> {
        didSet { defaults.set(Self.excluded(from: enabledAgents), forKey: Keys.disabledAgents) }
    }

    private static func excluded(from included: Set<Agent>) -> [String] {
        Agent.allCases.filter { !included.contains($0) }.map(\.rawValue)
    }

    private static func included(excluding key: String, in defaults: UserDefaults) -> Set<Agent> {
        let off = Set(defaults.stringArray(forKey: key) ?? [])
        return Set(Agent.allCases.filter { !off.contains($0.rawValue) })
    }

    /// The order the panel's blocks come in - each agent's group and the conversations
    /// running right now. The panel draws them in this order; the menu bar's bars and the
    /// widget follow the agents' part of it, because both draw a snapshot sorted by it.
    ///
    /// Stored as names rather than positions, so a block added by an update joins the end
    /// of the list instead of being lost or landing somewhere arbitrary.
    var sectionOrder: [PanelSection] {
        didSet { defaults.set(sectionOrder.map(\.rawValue), forKey: Keys.sectionOrder) }
    }

    /// The conversations block. An agent is hidden through `enabledAgents`; this one has
    /// no agent, so it has a switch of its own.
    var showsConversations: Bool {
        didSet { defaults.set(showsConversations, forKey: Keys.conversations) }
    }

    private static func order(in defaults: UserDefaults) -> [PanelSection] {
        let stored = (defaults.stringArray(forKey: Keys.sectionOrder) ?? []).compactMap(PanelSection.init(rawValue:))
        // Anything the stored list does not name - a new block, or a name that no longer
        // exists having been dropped by `compactMap` - keeps its canonical place at the end.
        return stored + PanelSection.all.filter { !stored.contains($0) }
    }

    /// Puts `section` where `other` sits now. Dropping a row onto another takes that row's
    /// place; everything between shuffles up or down to make room.
    func move(_ section: PanelSection, onto other: PanelSection) {
        guard section != other, let to = sectionOrder.firstIndex(of: other) else { return }
        var order = sectionOrder
        order.removeAll { $0 == section }
        order.insert(section, at: min(to, order.count))
        sectionOrder = order
    }

    func isShown(_ section: PanelSection) -> Bool {
        switch section {
        case .agent(let agent): isEnabled(agent)
        case .conversations: showsConversations
        }
    }

    func setShown(_ section: PanelSection, _ shown: Bool) {
        switch section {
        case .agent(let agent): setEnabled(agent, shown)
        case .conversations: showsConversations = shown
        }
    }

    /// The blocks to draw, in the order the user put them.
    var sections: [PanelSection] { sectionOrder.filter { isShown($0) } }

    /// The app windows' appearance; the status item follows the menu bar.
    var appearance: AppAppearance {
        didSet { defaults.set(appearance.rawValue, forKey: Keys.appearance) }
    }

    /// How the panel is drawn (orbit, tiles, …); the appearance picks the variant.
    var panelStyle: PanelStyleID {
        didSet { defaults.set(panelStyle.rawValue, forKey: Keys.panelStyle) }
    }

    /// Shared with the styles' `@AppStorage`, which read the same key.
    static let panelOpacityKey = "panelOpacity"
    static let defaultPanelOpacity = 0.85

    /// The panel ground's opacity; the notch cards and strip stay opaque.
    var panelOpacity: Double {
        didSet { defaults.set(panelOpacity, forKey: Keys.panelOpacity) }
    }

    /// Draw the handoff's sample snapshot instead of what the agents wrote: a way to see
    /// every row of the panel without waiting for the agents to fill them. A development
    /// aid: Release builds neither offer nor honour it.
    var showsSampleData: Bool {
        didSet { defaults.set(showsSampleData, forKey: Keys.sampleData) }
    }

    /// Reset times in the panel as clock times ("14:05") rather than time left ("4h 52m").
    var showsResetClock: Bool {
        didSet { defaults.set(showsResetClock, forKey: Keys.resetClock) }
    }

    /// Read each agent's status page. Off means the panel shows no status at all and no
    /// page is asked - the one switch that turns the whole feature off.
    var checksStatus: Bool {
        didSet { defaults.set(checksStatus, forKey: Keys.statusChecks) }
    }

    /// Say so when a service stops working.
    var notifiesDown: Bool {
        didSet { defaults.set(notifiesDown, forKey: Keys.notifiesDown) }
    }

    /// Say so when it works again. The one this feature is for.
    var notifiesBack: Bool {
        didSet { defaults.set(notifiesBack, forKey: Keys.notifiesBack) }
    }

    /// Whether anything at all is announced. Which agents is not a question of its own:
    /// it is the agents shown, the same list everything else in the app works from.
    var announcesAnything: Bool {
        checksStatus && (notifiesDown || notifiesBack)
    }

    /// The windows whose use is announced as it fills, by `UsageLimit.id`. None by
    /// default: which windows are worth a message is the user's to say, and a message
    /// nobody asked for is the fastest way to have them all turned off.
    var alertWindows: [String] {
        didSet { defaults.set(alertWindows, forKey: Keys.alertWindows) }
    }

    /// The marks those windows are announced at, as percentages, lowest first.
    var alertThresholds: [Int] {
        didSet { defaults.set(alertThresholds, forKey: Keys.alertThresholds) }
    }

    static let defaultAlertThresholds = [80, 90]

    /// Whether any window's use can be announced at all.
    var alertsAnything: Bool { !alertWindows.isEmpty && !alertThresholds.isEmpty }

    func alerts(on window: String) -> Bool { alertWindows.contains(window) }

    func setAlerts(on window: String, _ on: Bool) {
        if on { if !alertWindows.contains(window) { alertWindows.append(window) } } else { alertWindows.removeAll { $0 == window } }
    }

    func setThreshold(_ threshold: Int, _ on: Bool) {
        var marks = Set(alertThresholds)
        if on { marks.insert(threshold) } else { marks.remove(threshold) }
        alertThresholds = marks.sorted()
    }

    // MARK: Notch

    /// The panel that hangs from the notch, beside the menu bar item and the Dock.
    var notchEnabled: Bool { didSet { defaults.set(notchEnabled, forKey: Keys.notch) } }
    var hidesMenuBarItem: Bool { didSet { defaults.set(hidesMenuBarItem, forKey: Keys.hidesMenuBarItem) } }
    /// Resting the pointer on the notch opens it; a click always does.
    var notchOpensByPointer: Bool { didSet { defaults.set(notchOpensByPointer, forKey: Keys.notchPointer) } }
    /// The agent at work and its limits beside the closed notch.
    var notchShowsSign: Bool { didSet { defaults.set(notchShowsSign, forKey: Keys.notchSign) } }
    /// The full-size sign without a background at a real or drawn notch in full screen.
    var notchSignInFullScreen: Bool { didSet { defaults.set(notchSignInFullScreen, forKey: Keys.notchSignInFullScreen) } }
    /// Needs the Screen Recording permission, so it is off at first.
    var notchTakesAppColor: Bool { didSet { defaults.set(notchTakesAppColor, forKey: Keys.notchTakesAppColor) } }
    var notchShowsAddresses: Bool { didSet { defaults.set(notchShowsAddresses, forKey: Keys.notchAddresses) } }
    var notchTellsFinished: Bool { didSet { defaults.set(notchTellsFinished, forKey: Keys.tellsFinished) } }
    var notchTellsWaiting: Bool { didSet { defaults.set(notchTellsWaiting, forKey: Keys.tellsWaiting) } }
    var showsForecast: Bool { didSet { defaults.set(showsForecast, forKey: Keys.forecast) } }

    /// Off until the user turns it on: only then macOS is asked for access.
    var calendarEnabled: Bool { didSet { defaults.set(calendarEnabled, forKey: Keys.calendar) } }
    /// Stored as exclusions, so a new calendar is shown.
    var hiddenCalendars: Set<String> { didSet { defaults.set(Array(hiddenCalendars), forKey: Keys.hiddenCalendars) } }

    enum Tool: String, CaseIterable {
        case tailscale, windows, lid, monitor

        var title: String {
            switch self {
            case .tailscale: "Tailscale"
            case .windows: "Kavulu"
            case .lid: "Keep awake"
            case .monitor: "Monitor brightness"
            }
        }
    }

    /// The tools in the panel's last row, in `Tool`'s order.
    var tools: [Tool] { didSet { defaults.set(tools.map(\.rawValue), forKey: Keys.tools) } }

    func setTool(_ tool: Tool, _ on: Bool) { tools = Tool.allCases.filter { $0 == tool ? on : tools.contains($0) } }

    /// Where the user's home answers: at home, then on the way. Empty ones are left out.
    var homeAddresses: [String] { didSet { defaults.set(homeAddresses, forKey: Keys.homeAddresses) } }
    var homeMessages: Bool { didSet { defaults.set(homeMessages, forKey: Keys.homeMessages) } }

    /// Opens and closes the panel from any app. None until the user chooses one.
    var shortcut: Shortcut? { didSet { defaults.set(shortcut.flatMap { try? JSONEncoder().encode($0) }, forKey: Keys.shortcut) } }

    /// Whether the panel offers a place for the smart home before an address is entered.
    var showsHome: Bool { didSet { defaults.set(showsHome, forKey: Keys.showsHome) } }

    // MARK: Keep awake

    /// What the switch does when it is turned on by hand.
    var awakeWithLid: Bool { didSet { defaults.set(awakeWithLid, forKey: Keys.awakeWithLid) } }
    var awakeScreen: Bool { didSet { defaults.set(awakeScreen, forKey: Keys.awakeScreen) } }
    /// It turns itself off after so many hours; 0 is never.
    var awakeHours: Int { didSet { defaults.set(awakeHours, forKey: Keys.awakeHours) } }

    /// The lid is a choice of its own here: a Mac that starts so stays on in a bag.
    enum AwakeAtStart: String, CaseIterable {
        case off, awake, lid

        var title: String {
            switch self {
            case .off: "Leave it off"
            case .awake: "Turn it on, but sleep when the lid closes"
            case .lid: "Turn it on, also with the lid closed"
            }
        }
        var withLid: Bool? { self == .off ? nil : self == .lid }
    }
    var awakeAtStart: AwakeAtStart { didSet { defaults.set(awakeAtStart.rawValue, forKey: Keys.awakeAtStart) } }

    // MARK: Windows

    /// Held down, it shows the wheel and gives the keys below their meaning.
    var windowTrigger: WindowTrigger { didSet { defaults.set(windowTrigger.rawValue, forKey: Keys.windowTrigger) } }
    var windowKeys: [WindowAction: WindowKey] {
        didSet {
            let named = Dictionary(uniqueKeysWithValues: windowKeys.map { ($0.key.rawValue, $0.value) })
            defaults.set(try? JSONEncoder().encode(named), forKey: Keys.windowKeys)
        }
    }
    /// The buttons in the notch panel, in `WindowAction`'s order.
    var windowButtons: [WindowAction] { didSet { defaults.set(windowButtons.map(\.rawValue), forKey: Keys.windowButtons) } }
    var windowGap: Double { didSet { defaults.set(windowGap, forKey: Keys.windowGap) } }
    var windowWheel: Bool { didSet { defaults.set(windowWheel, forKey: Keys.windowWheel) } }
    var windowsFollowPointer: Bool { didSet { defaults.set(windowsFollowPointer, forKey: Keys.windowsFollowPointer) } }

    /// A key means one thing: the action that had it loses it.
    func setWindowKey(_ key: WindowKey?, for action: WindowAction) {
        var keys = windowKeys.filter { $0.value.code != key?.code }
        keys[action] = key
        windowKeys = keys
    }

    func setWindowButton(_ action: WindowAction, _ on: Bool) {
        windowButtons = WindowAction.allCases.filter { $0 == action ? on : windowButtons.contains($0) }
    }

    static let defaultWindowButtons: [WindowAction] = [.leftHalf, .rightHalf, .maximize, .center]
    static let defaultWindowKeys: [WindowAction: WindowKey] = [
        .leftHalf: .init(code: 123, label: "\u{2190}"), .rightHalf: .init(code: 124, label: "\u{2192}"),
        .fullScreen: .init(code: 126, label: "\u{2191}"), .minimizeOthers: .init(code: 125, label: "\u{2193}"),
        .topLeft: .init(code: 89, label: "Keypad 7"), .topRight: .init(code: 92, label: "Keypad 9"),
        .bottomLeft: .init(code: 83, label: "Keypad 1"), .bottomRight: .init(code: 85, label: "Keypad 3"),
        .maximize: .init(code: 36, label: "Return"),
    ]

    init(defaults: UserDefaults = .standard) {
        windowTrigger = defaults.string(forKey: Keys.windowTrigger).flatMap(WindowTrigger.init(rawValue:)) ?? .leftOption
        let keys = defaults.data(forKey: Keys.windowKeys).flatMap { try? JSONDecoder().decode([String: WindowKey].self, from: $0) }
        windowKeys = keys.map { Dictionary(uniqueKeysWithValues: $0.compactMap { name, key in WindowAction(rawValue: name).map { ($0, key) } }) } ?? Self.defaultWindowKeys
        windowButtons = defaults.stringArray(forKey: Keys.windowButtons)?.compactMap(WindowAction.init(rawValue:)) ?? Self.defaultWindowButtons
        windowGap = defaults.double(forKey: Keys.windowGap)
        windowWheel = defaults.object(forKey: Keys.windowWheel) as? Bool ?? true
        windowsFollowPointer = defaults.object(forKey: Keys.windowsFollowPointer) as? Bool ?? true
        awakeWithLid = defaults.object(forKey: Keys.awakeWithLid) as? Bool ?? true
        awakeScreen = defaults.bool(forKey: Keys.awakeScreen)
        awakeHours = max(0, defaults.integer(forKey: Keys.awakeHours))
        awakeAtStart = defaults.string(forKey: Keys.awakeAtStart).flatMap(AwakeAtStart.init(rawValue:)) ?? .off
        self.defaults = defaults
        notchEnabled = defaults.object(forKey: Keys.notch) as? Bool ?? true
        hidesMenuBarItem = defaults.bool(forKey: Keys.hidesMenuBarItem)
        notchOpensByPointer = defaults.object(forKey: Keys.notchPointer) as? Bool ?? false
        notchShowsSign = defaults.bool(forKey: Keys.notchSign)
        notchSignInFullScreen = defaults.object(forKey: Keys.notchSignInFullScreen) as? Bool ?? true
        notchTakesAppColor = defaults.bool(forKey: Keys.notchTakesAppColor)
        notchShowsAddresses = defaults.object(forKey: Keys.notchAddresses) as? Bool ?? true
        notchTellsFinished = defaults.object(forKey: Keys.tellsFinished) as? Bool ?? true
        notchTellsWaiting = defaults.object(forKey: Keys.tellsWaiting) as? Bool ?? true
        showsForecast = defaults.object(forKey: Keys.forecast) as? Bool ?? true
        calendarEnabled = defaults.bool(forKey: Keys.calendar)
        hiddenCalendars = Set(defaults.stringArray(forKey: Keys.hiddenCalendars) ?? [])
        tools = (defaults.stringArray(forKey: Keys.tools) ?? []).compactMap(Tool.init(rawValue:))
        homeAddresses = defaults.stringArray(forKey: Keys.homeAddresses) ?? []
        shortcut = defaults.data(forKey: Keys.shortcut).flatMap { try? JSONDecoder().decode(Shortcut.self, from: $0) }
        showsHome = defaults.object(forKey: Keys.showsHome) as? Bool ?? true
        homeMessages = defaults.object(forKey: Keys.homeMessages) as? Bool ?? true
        gaugeEnabled = defaults.object(forKey: Keys.gauge) as? Bool ?? true
        gaugeShowsName = defaults.bool(forKey: Keys.gaugeName)
        presence = defaults.string(forKey: Keys.presence).flatMap(Presence.init(rawValue:)) ?? .menuBar
        dockClickOpens = defaults.string(forKey: Keys.dockClick).flatMap(DockClick.init(rawValue:)) ?? .popover
        enabledAgents = Self.included(excluding: Keys.disabledAgents, in: defaults)
        sectionOrder = Self.order(in: defaults)
        showsConversations = defaults.object(forKey: Keys.conversations) as? Bool ?? true
        // Dark by default: both styles were designed dark-first.
        appearance = defaults.string(forKey: Keys.appearance).flatMap(AppAppearance.init(rawValue:)) ?? .dark
        panelStyle = defaults.string(forKey: Keys.panelStyle).flatMap(PanelStyleID.init(rawValue:)) ?? .orbit
        panelOpacity = defaults.object(forKey: Keys.panelOpacity) as? Double ?? Self.defaultPanelOpacity
        #if DEBUG
        showsSampleData = defaults.bool(forKey: Keys.sampleData)
        #else
        showsSampleData = false
        #endif
        showsResetClock = defaults.bool(forKey: Keys.resetClock)
        // The status of a service you depend on is not an opt-in curiosity, and the pages
        // are public: on by default, both directions.
        checksStatus = defaults.object(forKey: Keys.statusChecks) as? Bool ?? true
        notifiesDown = defaults.object(forKey: Keys.notifiesDown) as? Bool ?? true
        notifiesBack = defaults.object(forKey: Keys.notifiesBack) as? Bool ?? true
        alertWindows = defaults.stringArray(forKey: Keys.alertWindows) ?? []
        alertThresholds = (defaults.array(forKey: Keys.alertThresholds) as? [Int]) ?? Self.defaultAlertThresholds
    }

    /// The agents to show, in the order the user put them.
    var agents: [Agent] { sectionOrder.compactMap(\.agent).filter { enabledAgents.contains($0) } }

    func isEnabled(_ agent: Agent) -> Bool { enabledAgents.contains(agent) }

    func setEnabled(_ agent: Agent, _ enabled: Bool) {
        if enabled { enabledAgents.insert(agent) } else { enabledAgents.remove(agent) }
    }

}
