import Charts
import SwiftUI
import IthiriBarKit

// The panes of what lives at the notch.

struct NotchSettings: View {
    @Environment(AppSettings.self) private var settings

    private var hasNotch: Bool { NSScreen.screens.contains { $0.safeAreaInsets.top > 0 } }

    var body: some View {
        @Bindable var settings = settings
        Section {
            Toggle("Open a panel at the notch", isOn: $settings.notchEnabled)
            Toggle("Open it when the pointer rests on the notch", isOn: $settings.notchOpensByPointer).disabled(!settings.notchEnabled)
            LabeledContent("Keyboard shortcut") {
                ShortcutField(shortcut: settings.shortcut) { AppDependencies.shared.setShortcut($0) }
            }
        } footer: {
            Footnote((hasNotch ? "" : "No display with a notch is in use now. ") + "A click on the notch opens the panel too, and it then stays until you click elsewhere or press Escape. Without a notch the shortcut opens the menu bar panel, unless the menu bar item is hidden.")
        }
        Section {
            Toggle("Hide the menu bar item while the notch panel is available", isOn: $settings.hidesMenuBarItem).disabled(!settings.notchEnabled)
        } footer: {
            Footnote("On a display without a notch IthiriBar then draws one in the middle of the menu bar. While \"Lid closed\" keeps the Mac awake, only its tile in the panel tells so.")
        }
        Section {
            Toggle("Show limits and running sessions beside the notch", isOn: $settings.notchShowsSign).disabled(!settings.notchEnabled)
        } footer: {
            Footnote("The 5-hour limit on the left and the weekly limit on the right, each with its reset. While agents work, their limits and each running session take turns of five seconds. macOS does not tell where the menus of the app in front end, so a very long menu bar can lie under the sign; clicks go through it.")
        }
        Section {
            Toggle("Claude or Codex is done", isOn: $settings.notchTellsFinished)
            Toggle("Claude needs you", isOn: $settings.notchTellsWaiting)
        } header: {
            Text("Messages out of the Notch")
        } footer: {
            Footnote("For work that took ten seconds or more. A click on a message brings that session's app forward.")
        }
        Section {
            Toggle("Say when a limit will not last", isOn: $settings.showsForecast)
        } footer: {
            Footnote("A forecast from the pace of the present window, always marked as one and never mixed with the real figure.")
        }
    }
}

struct CalendarSettings: View {
    @Environment(AppSettings.self) private var settings
    private var calendar: CalendarModel { AppDependencies.shared.notch.calendar }

    var body: some View {
        @Bindable var settings = settings
        Section {
            Toggle("Show my calendar in the notch panel", isOn: $settings.calendarEnabled).disabled(!settings.notchEnabled)
            if calendar.access == .refused {
                LabeledContent {
                    Button("Open Privacy Settings") { CalendarModel.openPrivacy() }.controlSize(.small)
                } label: {
                    Text("macOS does not let IthiriBar read the calendar").foregroundStyle(.secondary)
                }
            }
        } footer: {
            Footnote("Events are only read. They stay on this Mac and are saved nowhere.")
        }
        Section {
            HStack {
                Button("Add Google Calendar\u{2026}") { CalendarModel.openAccounts() }
                Button("Add Apple Calendar\u{2026}") { CalendarModel.openAccounts() }
            }
        } footer: {
            Footnote("Both open Internet Accounts in System Settings. Sign in there and turn Calendars on; IthiriBar never sees the password.")
        }
        if calendar.access == .allowed {
            ForEach(accounts, id: \.self) { account in
                Section(account) {
                    ForEach(calendar.calendars.filter { $0.account == account }) { choice in
                        Toggle(isOn: Binding(get: { !settings.hiddenCalendars.contains(choice.id) },
                                             set: { if $0 { settings.hiddenCalendars.remove(choice.id) } else { settings.hiddenCalendars.insert(choice.id) } })) {
                            HStack(spacing: 8) {
                                RoundedRectangle(cornerRadius: 3).fill(choice.color.map { Color(cgColor: $0) } ?? .secondary).frame(width: 12, height: 12)
                                Text(choice.title)
                            }
                        }
                    }
                }
            }
        }
    }

    private var accounts: [String] { Set(calendar.calendars.map(\.account)).sorted() }
}

/// The window buttons, and the separate app that they need.
struct LoopSettings: View {
    @Environment(AppSettings.self) private var settings
    @State private var isInstalled = WindowTool.isInstalled

    var body: some View {
        Section {
            LabeledContent("Loop") {
                Label(isInstalled ? "Installed" : "Not installed", systemImage: isInstalled ? "checkmark.circle.fill" : "xmark.circle")
                    .foregroundStyle(isInstalled ? .green : .secondary)
            }
            LabeledContent("Source code and download") { Link("github.com/MrKai77/Loop", destination: WindowTool.home) }
        } header: {
            Text("The App Loop")
        } footer: {
            Footnote("The window buttons need Loop, a free, open-source app by another author. It is not part of IthiriBar: install it from its own page, open it once and give it the Accessibility permission it asks for. Everything else in IthiriBar works without it.")
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in isInstalled = WindowTool.isInstalled }
        Section {
            Toggle("Show the window buttons in the notch panel", isOn: Binding(get: { settings.tools.contains(.windows) }, set: { settings.setTool(.windows, $0) }))
        } footer: {
            Footnote("Left half, right half, full size and centre, for the window in front.")
        }
    }
}

struct ToolSettings: View {
    @Environment(AppSettings.self) private var settings

    var body: some View {
        Section {
            ForEach(AppSettings.Tool.allCases.filter { $0 != .windows && ($0 != .lid || LidGuard.hasLid) }, id: \.self) { tool in
                Toggle(isOn: Binding(get: { settings.tools.contains(tool) }, set: { settings.setTool(tool, $0) })) {
                    Text(tool.title)
                    Text(says(tool)).font(.footnote).foregroundStyle(.secondary)
                }
            }
        } header: {
            Text("In the Notch Panel's Last Row")
        } footer: {
            Footnote("Each is asked only while the panel is open. The window buttons are under Loop.")
        }
    }

    private func says(_ tool: AppSettings.Tool) -> String {
        switch tool {
        case .tailscale: "Devices, addresses, exit node, connect and disconnect, through Tailscale's own program."
        case .windows: ""
        case .lid: "Keeps the Mac working with its lid closed. It ends at \(LidRule.lowestBattery)% battery, when too hot, and when IthiriBar quits."
        case .monitor: "Brightness of external monitors. One that does not answer is only darkened in software."
        }
    }
}

struct HomeSettings: View {
    @Environment(AppSettings.self) private var settings
    @State private var home = ""
    @State private var away = ""
    @State private var answers: [String: Bool] = [:]
    @State private var isTesting = false

    var body: some View {
        @Bindable var settings = settings
        Section {
            TextField("IP address and port", text: $home, prompt: Text("192.168.1.50:8080"))
            TextField("When away (optional)", text: $away, prompt: Text("100.101.102.103:8080"))
            .onSubmit { Task { await saveAndTest() } }
            HStack {
                Button("Save and test") { Task { await saveAndTest() } }.disabled(isTesting)
                if isTesting { ProgressView().controlSize(.small) }
                ForEach(entered, id: \.self) { address in
                    if let works = answers[address] {
                        Label(works ? "Connected" : "Not connected", systemImage: works ? "checkmark.circle.fill" : "xmark.circle.fill")
                            .foregroundStyle(works ? .green : .red).help(address)
                    }
                }
            }
        } header: {
            Text("Your Smart Home")
        } footer: {
            Footnote("The address you open your smart home with in the browser. The panel then shows whether it is connected, and a click opens its page. Only these addresses are asked, and nothing is changed there.")
        }
        .onAppear {
            home = settings.homeAddresses.first ?? ""
            away = settings.homeAddresses.dropFirst().first ?? ""
        }
        Section {
            Toggle("Offer the smart home in the panel", isOn: $settings.showsHome).disabled(!settings.homeAddresses.isEmpty)
            Toggle("Tell me when the home stops working or works again", isOn: $settings.homeMessages)
        } footer: {
            Footnote("For a server that tells whether the home works. Looked at once a minute, and said after two readings agree; one that is not reached is not reported as a failure.")
        }
    }

    private var entered: [String] { [home, away].map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty } }

    private func saveAndTest() async {
        settings.homeAddresses = entered
        isTesting = true
        answers = [:]
        for address in entered { answers[address] = await AppDependencies.shared.notch.home.test(address) }
        isTesting = false
    }
}

struct HistorySettings: View {
    @Environment(AgentsModel.self) private var model
    @Environment(AppSettings.self) private var settings
    @State private var count = 7

    private var keeper: HistoryKeeper { AppDependencies.shared.history }

    var body: some View {
        Section {
            Picker("Show", selection: $count) {
                Text("7 days").tag(7)
                Text("30 days").tag(30)
            }
            .pickerStyle(.segmented)
        } footer: {
            Footnote(keeper.history.since.map { "The highest percentage read on each day, kept since \($0.formatted(date: .abbreviated, time: .omitted)). A day without a bar was not read." }
                ?? "The highest percentage read on each day is kept from now on, for 30 days.")
        }
        ForEach(settings.agents, id: \.self) { agent in
            let limits = model.snapshot.limits(for: agent)
            if !limits.isEmpty {
                Section {
                    ForEach(limits) { limit in chart(limit, agent) }
                } header: {
                    HStack(spacing: 5) { AgentGlyph(agent: agent, size: 12); Text(agent.title) }
                }
            }
        }
        Section {
            Button("Clear history", role: .destructive) { keeper.clear() }.disabled(keeper.history.since == nil)
        } footer: {
            Footnote("It holds only the limit, the day and the percentage, and never leaves this Mac.")
        }
    }

    private func chart(_ limit: UsageLimit, _ agent: Agent) -> some View {
        let days = keeper.history.days(count, of: limit.id, now: .now, calendar: .current)
        return VStack(alignment: .leading, spacing: 6) {
            Text(limit.title).font(.callout)
            Chart(days, id: \.day) { item in
                if let percent = item.percent {
                    BarMark(x: .value("Day", item.day, unit: .day), y: .value("Used", percent), width: .ratio(0.6))
                        .foregroundStyle(Color(nsColor: Palette.nsColor(agent)))
                        .cornerRadius(3)
                        .accessibilityLabel(item.day.formatted(date: .abbreviated, time: .omitted))
                        .accessibilityValue(Format.percent(percent))
                }
            }
            .chartYScale(domain: 0...100)
            .chartXScale(domain: (days.first?.day ?? .now)...(Calendar.current.date(byAdding: .day, value: 1, to: days.last?.day ?? .now) ?? .now))
            .chartYAxis { AxisMarks(values: [0, 50, 100]) { AxisGridLine(); AxisValueLabel(format: Decimal.FormatStyle.Percent.percent.scale(1)) } }
            .chartXAxis {
                AxisMarks(values: .stride(by: .day, count: count == 7 ? 1 : 7)) {
                    AxisValueLabel(format: count == 7 ? .dateTime.weekday(.abbreviated) : .dateTime.day().month(.abbreviated), centered: count == 7)
                }
            }
            .frame(height: 90)
        }
        .padding(.vertical, 4)
    }
}

struct ChatSettings: View {
    private var chat: ChatModel { AppDependencies.shared.notch.chat }
    @Environment(AppSettings.self) private var settings
    @State private var name = ""

    var body: some View {
        @Bindable var settings = settings
        Section {
            ForEach(chat.accounts) { account in
                LabeledContent {
                    HStack {
                        Text(words(chat.state(of: account.id))).foregroundStyle(.secondary)
                        Button(chat.state(of: account.id) == .signedOut ? "Sign in\u{2026}" : "Open page") { chat.signIn(account.id) }
                        Button("Remove", role: .destructive) { chat.remove(account.id) }
                    }
                    .controlSize(.small)
                } label: {
                    TextField("Name", text: Binding { account.name } set: { chat.rename(account.id, name: $0) }).labelsHidden()
                }
            }
            HStack {
                TextField("Name", text: $name, prompt: Text("E-mail address (not required)")).labelsHidden()
                Button("Add Google account\u{2026}") {
                    chat.addAndSignIn(name: name)
                    name = ""
                }
            }
        } header: {
            Text("Google Chat Accounts")
        } footer: {
            Footnote("The panel shows the accounts that are signed in here. Each signs in on Google's own page, in a private browser of its own that stays open out of sight; that takes memory for every account. IthiriBar never sees the password. Removing an account deletes everything its browser stored. Named by its e-mail address, an account also opens as itself in your browser.")
        }
        Section {
            Toggle("Show new messages at the notch", isOn: $settings.chatMessages)
            Toggle("Hide names and text there", isOn: $settings.chatHidesText).disabled(!settings.chatMessages)
        } footer: {
            Footnote("Hiding them helps while you share your screen.")
        }
    }

    private func words(_ state: ChatModel.State) -> String {
        switch state {
        case .loading: "Loading\u{2026}"
        case .signedOut: "Signed out"
        case .ready: "Signed in"
        case .unavailable: "Unavailable"
        }
    }
}
