import SwiftUI
import IthiriBarKit

/// The app's settings panes.
nonisolated enum AppSettingsPane: String, SettingsPane {
    case general, appearance, notch, calendar, tools, windows, home, menuBar, agents, alerts, history, status, about

    var id: String { rawValue }

    var title: String {
        switch self {
        case .general: "General"
        case .appearance: "Appearance"
        case .notch: "Notch"
        case .calendar: "Calendar"
        case .tools: "Tools"
        case .windows: "Kavulu"
        case .home: "Home"
        case .history: "History"
        case .menuBar: "Menu Bar"
        case .agents: "Agents"
        case .alerts: "Alerts"
        case .status: "Status"
        case .about: "About"
        }
    }

    var symbol: String {
        switch self {
        case .general: "gearshape"
        case .appearance: "paintbrush"
        case .notch: "rectangle.topthird.inset.filled"
        case .calendar: "calendar"
        case .tools: "wrench.and.screwdriver"
        case .windows: "macwindow"
        case .home: "house"
        case .history: "chart.bar.xaxis"
        case .menuBar: "menubar.rectangle"
        case .agents: "cpu"
        case .alerts: "bell.badge"
        case .status: "waveform.path.ecg"
        case .about: "info.circle"
        }
    }
}

struct SettingsView: View {
    let selection: SettingsPaneSelection
    @Environment(AppSettings.self) private var settings
    @Environment(LoginItemController.self) private var loginItem
    @Environment(AgentsModel.self) private var model
    /// Whether macOS will show a message at all, so a switch that cannot do anything says so.
    @State private var notificationsAllowed = true
    /// The row the pointer is over while something is being dragged.
    @State private var dropTarget: PanelSection?

    var body: some View {
        SettingsShell(selection: selection) { (pane: AppSettingsPane) in
            switch pane {
            case .general: general
            case .appearance: appearance
            case .notch: NotchSettings()
            case .calendar: CalendarSettings()
            case .tools: ToolSettings()
            case .windows: WindowSettings()
            case .home: HomeSettings()
            case .history: HistorySettings()
            case .menuBar: menuBar
            case .agents: agents
            case .alerts: usageAlerts
            case .status: serviceStatus
            case .about: AboutPane()
            }
        }
        .onAppear {
            loginItem.refresh()
            Task { notificationsAllowed = await AppDependencies.shared.notifier.isAllowed() }
        }
    }

    // MARK: Panes

    @ViewBuilder
    private var general: some View {
        @Bindable var settings = settings
        @Bindable var loginItem = loginItem
        Section {
            Toggle("Launch at login", isOn: $loginItem.isEnabled)
            if loginItem.requiresApproval {
                LabeledContent {
                    Button("Open Login Items") { loginItem.openSystemSettings() }
                        .controlSize(.small)
                } label: {
                    Text("Approve IthiriBar in System Settings › Login Items")
                        .foregroundStyle(.secondary)
                }
            }
            if let error = loginItem.lastError {
                Text(error).font(.callout).foregroundStyle(.red)
            }
        } footer: {
            Footnote("Off until you turn it on. IthiriBar reads the limits only while it runs.")
        }
        UpdateSettings()
        Section {
            Picker("Show IthiriBar in", selection: $settings.presence) {
                ForEach(AppSettings.Presence.allCases, id: \.self) { Text($0.title).tag($0) }
            }
            if settings.presence.inDock {
                Picker("Clicking the Dock icon opens", selection: $settings.dockClickOpens) {
                    ForEach(AppSettings.DockClick.allCases, id: \.self) { Text($0.title).tag($0) }
                }
            }
        } footer: {
            Footnote("The menu bar item, an icon in the Dock and ⌘-Tab, or both. Either opens the same panel; Window › IthiriBar (⌘0) opens it in a window.")
        }
    }

    @ViewBuilder
    private var appearance: some View {
        @Bindable var settings = settings
        Section {
            Picker("Theme", selection: $settings.appearance) {
                ForEach(AppAppearance.allCases, id: \.self) { Text($0.displayName).tag($0) }
            }
            .pickerStyle(.segmented)
        } footer: {
            Footnote("For the popover, Dock window, notch panel and this window. The strip beside the notch stays black; the menu bar item follows the menu bar.")
        }
        Section {
            Picker("Style", selection: $settings.panelStyle) {
                ForEach(PanelStyleID.allCases, id: \.self) { id in
                    Text(PanelStyles.style(id).title).tag(id)
                }
            }
        } footer: {
            Footnote("How the popover, Dock window and notch panel are drawn. \(PanelStyles.style(settings.panelStyle).summary) Each style has a light and a dark variant; the strip beside the notch stays black.")
        }
        AnimationSettings()
        Section {
            LabeledContent("Background opacity") {
                HStack(spacing: 10) {
                    Slider(value: $settings.panelOpacity, in: 0...1, step: 0.05)
                        .frame(width: 160)
                    Text(settings.panelOpacity, format: .percent.precision(.fractionLength(0)))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .frame(width: 40, alignment: .trailing)
                }
            }
        } footer: {
            Footnote("The notch panel's ground below its black strip follows this too; its cards stay opaque. At 0%, the popover keeps its own blur.")
        }
        Section {
            Picker("Show resets as", selection: $settings.showsResetClock) {
                Text("Time left").tag(false)
                Text("Clock time").tag(true)
            }
            .pickerStyle(.segmented)
        } header: {
            Text("Windows")
        } footer: {
            Footnote("\"4h 52m\" or \"14:05\". Clicking a time in the panel flips this too.")
        }
    }

    @ViewBuilder
    private var menuBar: some View {
        @Bindable var settings = settings
        Section {
            Picker("Show", selection: $settings.gaugeEnabled) {
                Text("The IthiriBar symbol").tag(false)
                Text("Each provider in turn").tag(true)
            }
            if settings.gaugeEnabled {
                Picker("Show each provider as", selection: $settings.gaugeShowsName) {
                    Text("Logo").tag(false)
                    Text("Name").tag(true)
                }
                .pickerStyle(.segmented)
                // Which logo is whose.
                LabeledContent("Logos") {
                    HStack(spacing: 14) {
                        ForEach(Agent.allCases, id: \.self) { agent in
                            HStack(spacing: 5) { AgentGlyph(agent: agent, size: 13); Text(agent.title) }
                        }
                    }
                }
            }
        } footer: {
            Footnote("Codex, Claude, the Gemini app and Antigravity take turns of three seconds, each with its fullest window. Resting on it lists them all.")
        }
    }

    @ViewBuilder
    private var agents: some View {
        @Bindable var settings = settings
        Section {
            ForEach(settings.sectionOrder) { section in
                sectionRow(section)
            }
        } footer: {
            Footnote("What the panel draws, and the order it draws it in. Drag a row by its handle to move it. The rings follow the agents' order too.")
        }
        Section {
            LabeledContent("Google sign-in") {
                HStack {
                    if model.gemini.isConnected { Button("Disconnect") { model.gemini.disconnect() } }
                    Button(model.gemini.isConnected ? "Open page" : "Sign in\u{2026}") { model.gemini.signIn() }
                }
                .controlSize(.small)
            }
        } header: {
            Text("Gemini app")
        } footer: {
            Footnote("Its limits are only on Google's own page, which IthiriBar opens in a private browser of its own. Disconnect deletes everything that browser stored.")
        }
        if Agent.antigravity.isInstalled {
            let isSignedOut = model.snapshot.accounts[.antigravity]?.action == .signInToTool
            Section {
                LabeledContent(isSignedOut ? "Signed out" : "Sign-in") {
                    Button(isSignedOut ? "Sign in\u{2026}" : "Open its tool") { model.perform(.signInToTool, for: .antigravity) }.controlSize(.small)
                }
            } header: {
                Text("Antigravity")
            } footer: {
                Footnote("Its own tool, agy, does the signing in, in a Terminal window. IthiriBar never sees your password. Refresh the panel afterwards.")
            }
        }
        #if DEBUG
        // A development aid, kept out of what users see.
        Section {
            Toggle("Preview with sample data", isOn: $settings.showsSampleData)
        } footer: {
            Footnote("Shows made-up windows and conversations in the panel and the menu bar, so every row can be seen without waiting for the agents. Nothing is read while it is on.")
        }
        #endif
    }

    /// One block of the panel: its place in the order, whether it is shown, and - for an
    /// agent - whether it is on this Mac at all. The handle is drawn rather than left to
    /// be discovered: a row that can be dragged and does not say so is a row nobody drags.
    @ViewBuilder
    private func sectionRow(_ section: PanelSection) -> some View {
        let installed = section.agent.map(\.isInstalled) ?? true
        Toggle(isOn: Binding(get: { settings.isShown(section) }, set: { settings.setShown(section, $0) })) {
            LabeledContent {
                if !installed {
                    Text("not installed").foregroundStyle(.tertiary)
                }
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "line.3.horizontal")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.tertiary)
                    Text(section.title)
                }
            }
        }
        .disabled(!installed)
        // The row under the pointer lights up: it says where the one being carried will
        // land before it lands there.
        .padding(.vertical, 1)
        .background(dropTarget == section ? Color.accentColor.opacity(0.16) : .clear,
                    in: RoundedRectangle(cornerRadius: 5, style: .continuous))
        .draggable(section.rawValue) {
            Text(section.title).padding(.horizontal, 8).padding(.vertical, 4)
        }
        .dropDestination(for: String.self) { items, _ in
            dropTarget = nil
            guard let moved = items.first.flatMap(PanelSection.init(rawValue:)) else { return false }
            withAnimation(.easeOut(duration: 0.18)) { settings.move(moved, onto: section) }
            return true
        } isTargeted: { targeted in
            if targeted {
                dropTarget = section
            } else if dropTarget == section {
                dropTarget = nil
            }
        }
    }

    /// Which windows are announced as they fill, and at which marks. Its own pane: it is
    /// about the user's quota, where the Status pane is about the services behind it.
    @ViewBuilder
    private var usageAlerts: some View {
        @Bindable var settings = settings
        let windows = model.snapshot.limits.filter { settings.agents.contains($0.agent) }
        let reporting = settings.agents.filter { agent in windows.contains { $0.agent == agent } }
        Section {
            LabeledContent("Tell me at") {
                HStack(spacing: 4) {
                    ForEach(Self.alertSteps, id: \.self) { step in
                        Toggle(isOn: Binding(get: { settings.alertThresholds.contains(step) },
                                             set: { settings.setThreshold(step, $0) })) {
                            Text("\(step)%").monospacedDigit()
                        }
                        .toggleStyle(.button)
                        .controlSize(.small)
                    }
                }
            }
            if !notificationsAllowed, settings.alertsAnything {
                LabeledContent {
                    Button("Open Notification Settings") { AppDependencies.shared.notifier.openSystemSettings() }
                        .controlSize(.small)
                } label: {
                    Text("macOS is not showing IthiriBar's notifications")
                        .foregroundStyle(.secondary)
                }
            }
        } header: {
            Text("Usage Alerts")
        } footer: {
            Footnote("Once for each mark, per window: at 80%, then again at 90%, and not on every read in between. A window that starts over is watched from the start again.")
        }
        if windows.isEmpty {
            Section {
                Text("Windows appear here once an agent reports them.")
                    .foregroundStyle(.secondary)
            }
        }
        ForEach(reporting, id: \.self) { agent in
            Section {
                ForEach(windows.filter { $0.agent == agent }) { window in
                    Toggle(isOn: Binding(get: { settings.alerts(on: window.id) },
                                         set: { settings.setAlerts(on: window.id, $0) })) {
                        LabeledContent(window.title) {
                            Text(window.hasRolledOver(by: .now) ? "new window" : "\(Format.percent(window.percentUsed)) used\(model.snapshot.isStale(agent, at: .now) ? ", stale" : "")")
                                .monospacedDigit()
                                .foregroundStyle(.tertiary)
                        }
                    }
                }
            } header: {
                HStack(spacing: 5) { AgentGlyph(agent: agent, size: 12); Text(agent.title) }
            } footer: {
                if agent == reporting.last {
                    Footnote("Only the windows turned on here are announced. Clicking a message opens the panel.")
                }
            }
        }
    }

    /// The marks offered: every ten to begin with, closer together near the top, where a
    /// window is nearly full and the difference matters.
    static let alertSteps = [50, 60, 70, 75, 80, 85, 90, 95, 100]

    /// Whether the agents' status pages are read, and who gets told when one changes.
    /// Its own pane: it is about the services behind the agents, not about which agents
    /// the panel draws, and the two together made one pane about two subjects.
    @ViewBuilder
    private var serviceStatus: some View {
        @Bindable var settings = settings
        Section {
            Toggle("Check service status", isOn: $settings.checksStatus)
        } footer: {
            Footnote("Each agent's own status page, read every five minutes and every minute while something is wrong. IthiriBar reads the parts you run on (\(Self.watched)), so an outage elsewhere on the page does not raise an alarm. These pages are public: no account is involved and nothing about you is sent.")
        }
        if settings.checksStatus {
            Section {
                Toggle("A service stops working", isOn: $settings.notifiesDown)
                Toggle("It works again", isOn: $settings.notifiesBack)
                if !notificationsAllowed, settings.announcesAnything {
                    LabeledContent {
                        Button("Open Notification Settings") { AppDependencies.shared.notifier.openSystemSettings() }
                            .controlSize(.small)
                    } label: {
                        Text("macOS is not showing IthiriBar's notifications")
                            .foregroundStyle(.secondary)
                    }
                }
            } header: {
                Text("Tell Me When")
            } footer: {
                Footnote("For every agent shown above. A change is announced once two readings agree, so a moment's flap says nothing; a page that cannot be reached is never reported as an outage; and an outage already under way when IthiriBar starts is not announced at all.")
            }
        }
    }

    /// The components each agent is read from, said once in the footer above. What the app
    /// watches should be checkable against the page by reading it.
    private static var watched: String {
        Agent.allCases.filter { $0.statusPage != nil }.map { "\($0.title): \($0.statusComponents.joined(separator: ", "))" }
            .joined(separator: "; ")
    }
}
