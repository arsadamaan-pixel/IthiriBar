#if DEBUG
import AppKit
import SwiftUI
import IthiriBarKit

/// Draws the panel with sample data, and the app's icon, without a window on screen.
enum Render {
    static func all(to folder: URL) {
        NSApplication.shared.setActivationPolicy(.prohibited)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for scheme in [ColorScheme.dark, .light] {
            let name = scheme == .dark ? "dark" : "light"
            save(panels(.sample), scheme, to: folder.appending(path: "\(name).png"))
            for (state, snapshot) in states {
                save(panels(snapshot, agents: state == "three" ? [.claude, .codex, .geminiApp] : Agent.allCases,
                            retryableAgents: state == "failed" ? [.claude, .codex] : []), scheme,
                     to: folder.appending(path: "\(state)-\(name).png"))
            }
            save(panels(.sample, sections: []), scheme, to: folder.appending(path: "hidden-\(name).png"))
            save(panels(.sample, route: .status(.claude)), scheme, to: folder.appending(path: "status-\(name).png"))
        }
        for (state, extras, snapshot) in notchStates {
            save(notch(extras, snapshot, retryableAgents: state == "failed" ? [.claude, .codex] : []), .dark,
                 to: folder.appending(path: "notch-\(state).png"))
        }
        let full = notchStates.first { $0.0 == "full" }!
        for style in PanelStyleID.allCases {
            for scheme in [ColorScheme.dark, .light] {
                let theme = scheme == .dark ? "dark" : "light"
                save(notchPreview(full.1, full.2, style: style, scheme: scheme, opacity: 0.85), scheme,
                     to: folder.appending(path: "notch-\(style.rawValue)-\(theme).png"))
                for state in ["hard", "failed"] {
                    let sample = notchStates.first { $0.0 == state }!
                    save(notchPreview(sample.1, sample.2, style: style, scheme: scheme, opacity: 0.85,
                                      retryableAgents: state == "failed" ? [.claude, .codex] : []), scheme,
                         to: folder.appending(path: "notch-\(state)-\(style.rawValue)-\(theme).png"))
                }
            }
        }
        save(notchPreview(full.1, full.2, style: .orbit, scheme: .dark, opacity: 0), .dark,
             to: folder.appending(path: "notch-orbit-dark-zero.png"))
        var refused = NotchExtras()
        refused.calendarNeedsPermission = true
        save(notch(refused, .sample), .dark, to: folder.appending(path: "notch-calendar-refused.png"))
        var hidden = NotchExtras()
        hidden.showsAddresses = false
        save(notch(hidden, .sample, sections: []), .dark, to: folder.appending(path: "notch-hidden.png"))
        func session(_ name: String, _ busy: Bool, _ waiting: Bool = false) -> Conversation {
            Conversation(agent: .claude, id: name, name: name, project: name, isBusy: busy, pid: 1, isWaiting: waiting)
        }
        let sessions = [session("ithiribar-website", true), session("notes", false, true), session("shop", false)]
        // The height of their row follows the sessions; without one, Kavulu hears no keys.
        for count in [0, 1, 2, 6] {
            var extras = full.1, snapshot = full.2
            snapshot.conversations = (0..<count).map { session("session \($0 + 1)", true) }
            if count == 0 { extras.tools[1] = .windows(isAllowed: true, isListening: false, buttons: [.leftHalf]) }
            save(notch(extras, snapshot), .dark, to: folder.appending(path: "notch-sessions-\(count).png"))
        }
        let signs: [(String, NotchSignController.Content)] = [
            ("sign", .init(agent: .claude, left: .init(name: "5h", percent: 23, elapsed: 0.06, detail: "4h 41m", agent: .claude),
                           right: .init(name: "7d", percent: 91, elapsed: 0.5, detail: "3d 12h", agent: .claude))),
            ("sign-ends", .init(agent: .codex, left: .init(name: "5h", percent: 0, elapsed: 0, detail: "5h", agent: .codex),
                                right: .init(name: "7d", percent: 100, elapsed: 1, detail: "Wed 14:44", agent: .codex))),
            ("sign-none", .init(agent: .geminiApp, left: .init(name: "5h", percent: 64, elapsed: nil, detail: "22:44", agent: .geminiApp),
                                right: .init(name: "7d", value: "\u{2013}", detail: "no figure", color: .white, line: .pieces([.white.withAlphaComponent(0.2)])))),
            ("sign-session", .session(sessions[0], among: sessions)),
            ("sign-waits", .session(sessions[1], among: sessions)),
        ]
        for (name, content) in signs {
            // 24 is the menu bar of a display without a notch.
            for height in [32, 24] {
                let sign = SignView(frame: NSRect(x: 0, y: 0, width: 325, height: height))
                sign.show(content)
                save(sign, to: folder.appending(path: "notch-\(name)\(height == 24 ? "-low" : "").png"))
            }
            // In full screen, on a display without a notch.
            let clear = SignView(frame: NSRect(x: 0, y: 0, width: 325, height: 30))
            clear.isClear = true
            clear.show(content)
            save(clear, to: folder.appending(path: "notch-\(name)-clear.png"))
        }
        let message = NotchMessage(icon: AnyView(AgentGlyph(agent: .claude, size: 16).foregroundStyle(Palette.agent(.claude, .dark))), title: "Claude is done",
                                   detail: "Build the live session reader", symbol: "checkmark.circle.fill", color: Palette.color(.calm, .dark)) {}
        save(NotchMessageView(message: message, notch: CGSize(width: 185, height: 32)).background(.black, in: NotchShape(radius: 26)), .dark,
             to: folder.appending(path: "notch-message.png"))
        let meeting = NotchMessage(icon: AnyView(Image(systemName: "calendar").font(.system(size: 16)).foregroundStyle(Palette.color(.warm, .dark))),
                                   title: "Meeting in 5 min", detail: "Claude needs you \u{00B7} Design review", symbol: "bell.fill", color: Palette.color(.warm, .dark),
                                   button: ("Join", {})) {}
        save(NotchMessageView(message: meeting, notch: CGSize(width: 185, height: 32)).background(.black, in: NotchShape(radius: 26)), .dark,
             to: folder.appending(path: "notch-meeting-message.png"))
        save(AppIcon(), .dark, to: folder.appending(path: "icon.png"))
        let turns = VStack(alignment: .leading, spacing: 8) {
            ForEach([false, true], id: \.self) { showsName in
                HStack(spacing: 24) {
                    ForEach(0..<3) { turn in
                        if let gauge = MenuBarGauge.make(from: .sample, agents: Agent.allCases, turn: turn, showsName: showsName, now: .now) {
                            Image(nsImage: StatusItemController.gaugeImage(gauge, dark: true, alert: false))
                        }
                    }
                }
            }
        }
        save(turns.padding(12).background(.black), .dark, to: folder.appending(path: "menubar.png"))
    }

    static func panels(_ snapshot: Snapshot, agents: [Agent] = Agent.allCases, sections: [PanelSection]? = nil,
                               route: PanelRoute = .overview, retryableAgents: Set<Agent> = [],
                       statuses: [Agent: ServiceStatus] = ServiceStatus.sampleAll()) -> some View {
        HStack(alignment: .top, spacing: 24) {
            ForEach(PanelStyleID.allCases, id: \.self) { style in
                OverviewView(style: style, context: OverviewContext(
                    snapshot: snapshot, agents: agents, sections: sections, statuses: statuses,
                    route: route, retryableAgents: retryableAgents, sessionsReadAt: { .now }, showsForecast: true))
                    .frame(width: PanelStyles.style(style).width)
                    .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
            }
        }
    }

    private static func notch(_ extras: NotchExtras, _ snapshot: Snapshot, sections: [PanelSection]? = nil,
                              retryableAgents: Set<Agent> = []) -> some View {
        NotchOverview(context: OverviewContext(snapshot: snapshot, agents: Agent.allCases, sections: sections, statuses: ServiceStatus.sampleAll(),
                                               retryableAgents: retryableAgents, sessionsReadAt: { .now }, showsForecast: true, lid: LidSwitch()),
                      extras: extras, notch: CGSize(width: 185, height: 32), style: .orbit)
            .frame(width: NotchOverview.width).fixedSize(horizontal: false, vertical: true)
            .background(.black, in: NotchShape(radius: 26))
    }

    private static func notchPreview(_ extras: NotchExtras, _ snapshot: Snapshot, style: PanelStyleID,
                                     scheme: ColorScheme, opacity: Double, retryableAgents: Set<Agent> = []) -> some View {
        NotchOverview(context: OverviewContext(snapshot: snapshot, agents: Agent.allCases, statuses: ServiceStatus.sampleAll(),
                                               retryableAgents: retryableAgents, sessionsReadAt: { .now }, showsForecast: true, lid: LidSwitch()),
                      extras: extras, notch: CGSize(width: 185, height: 32), style: style, opacityOverride: opacity)
            .environment(\.colorScheme, scheme)
            .frame(width: NotchOverview.width).fixedSize(horizontal: false, vertical: true)
            .clipShape(NotchShape(radius: 26))
            .padding(20)
            .background(LinearGradient(colors: [.purple, .orange, .cyan], startPoint: .topLeading, endPoint: .bottomTrailing))
    }

    /// The notch panel with nothing turned on, with everything, and with all of it failing.
    static var notchStates: [(String, NotchExtras, Snapshot)] {
        let now = Date()
        var plain = NotchExtras(addresses: .choose(from: [("en0", "192.168.100.124"), ("utun4", "100.101.102.103")], preferred: ["en0"]))
        func event(_ title: String, _ hours: Double, _ length: Double, _ account: String, allDay: Bool = false, link: String? = nil) -> AgendaEvent {
            let start = now.addingTimeInterval(hours * 3600)
            return AgendaEvent(id: title, title: title, start: start, end: start.addingTimeInterval(length * 3600), isAllDay: allDay,
                               account: account, calendarID: account, link: link.flatMap(URL.init(string:)))
        }
        func decode<T: Decodable>(_ json: String) -> T { try! JSONDecoder().decode(T.self, from: Data(json.utf8)) }
        var full = plain
        full.agenda = Agenda(events: [event("Design review", 0.41, 0.75, "Google", link: "https://meet.google.com/abc"), event("Weekly planning", 3, 1, "Google"),
                                      event("Family dinner", 26, 2, "Apple"), event("Holiday", 48, 24, "Apple", allDay: true), event("Dentist", 60, 1, "Google")],
                             now: now, calendar: .current)
        full.look = { ($0.account, $0.account == "Google" ? Palette.agent(.geminiApp, .dark) : .purple) }
        let home = HomeTile.Content(reach: .reached, status: decode("{\"verdict\":{\"state\":\"ok\",\"cause\":\"Everything answers.\"},\"parts\":{}}"))
        let status = TailscaleStatus(data: Data("{\"BackendState\":\"Running\",\"Self\":{\"HostName\":\"mac\",\"Online\":true},\"Peer\":{\"a\":{\"HostName\":\"server\",\"Online\":true},\"b\":{\"HostName\":\"phone\",\"Online\":true}}}".utf8))!
        full.tools = [.tailscale(.init(state: .ready(status), problem: nil)), .windows(isAllowed: true, isListening: true, buttons: [.leftHalf, .rightHalf, .maximize, .center]), .lid,
                      .monitor([.init(id: 1, name: "Monitor", brightness: 0.7, isSoftware: false)]) { _, _ in }, .home(home)]
        var broken = NotchExtras()
        broken.agenda = Agenda(events: [], now: now, calendar: .current)
        broken.tools = [.tailscale(.init(state: .missing, problem: nil)), .windows(isAllowed: false, isListening: false, buttons: [.leftHalf]), .monitor([]) { _, _ in }, .home(.init(reach: .notReached, status: nil))]
        plain.tools = [.home(.init(reach: .off, status: nil))]
        return [("plain", plain, .sample), ("full", full, .sample), ("broken", broken, states.first { $0.0 == "signedout" }!.1),
                ("hard", plain, states.first { $0.0 == "hard" }!.1), ("failed", plain, states.first { $0.0 == "failed" }!.1)]
    }

    /// What the sample does not show: old figures, no figures, fewer providers, and limits
    /// that are hard to lay out.
    private static var states: [(String, Snapshot)] {
        let now = Date()
        var stale = Snapshot.sample
        for agent in Agent.allCases { stale.lastWritten[agent] = now.addingTimeInterval(-47 * 60) }
        stale.accounts[.claude] = AccountStatus(problem: "Offline")
        stale.credits[.codex] = Credits(balance: 12.4)

        var failed = Snapshot.sample
        failed.limits.removeAll { $0.agent == .claude }
        failed.accounts[.claude] = AccountStatus(problem: "no answer")
        failed.accounts[.codex] = AccountStatus(problem: "unavailable")
        failed.lastWritten[.codex] = now.addingTimeInterval(-47 * 60)

        var signedOut = Snapshot.sample
        signedOut.limits.removeAll { $0.agent == .geminiApp || $0.agent == .antigravity }
        signedOut.accounts[.geminiApp] = AccountStatus(problem: "Signed out", action: .signInToGemini)
        signedOut.accounts[.antigravity] = AccountStatus(problem: "sign in again", action: .signInToTool)
        signedOut.conversations = []

        func limit(_ agent: Agent, _ title: String, _ used: Double, _ hours: Double?) -> UsageLimit {
            UsageLimit(agent: agent, title: title, percentUsed: used, resetsAt: hours.map { now.addingTimeInterval($0 * 3600) })
        }
        var hard = Snapshot.sample
        hard.limits = [
            limit(.codex, "5h", 100, 0.05), limit(.codex, "Weekly", 0, 168),
            limit(.claude, "5h", 80, -0.1), limit(.claude, "Weekly \u{00B7} all models", 45, 23.9), limit(.claude, "Weekly \u{00B7} Fable", 44, 130),
            limit(.geminiApp, "Current", 50, -1), limit(.geminiApp, "Weekly", 60, -1),
            limit(.antigravity, "5h \u{00B7} Gemini", 12, 3), limit(.antigravity, "Weekly \u{00B7} Gemini", 99, nil),
            limit(.antigravity, "5h \u{00B7} Claude/GPT", 7, 5), limit(.antigravity, "Weekly \u{00B7} Claude/GPT", 25, 120),
        ]
        hard.lastModels[.geminiApp] = "Gemini 3.5 Pro Thinking Experimental \u{00B7} high"
        return [("stale", stale), ("signedout", signedOut), ("three", .sample), ("hard", hard), ("failed", failed)]
    }

    private static func save(_ view: NSView, to file: URL) {
        guard let picture = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
        view.cacheDisplay(in: view.bounds, to: picture)
        try? picture.representation(using: .png, properties: [:])?.write(to: file)
    }

    private static func save(_ view: some View, _ scheme: ColorScheme, to file: URL) {
        let host = NSHostingView(rootView: view)
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: host.fittingSize), styleMask: .borderless,
                              backing: .buffered, defer: false)
        window.isOpaque = false
        window.backgroundColor = .clear
        window.appearance = NSAppearance(named: scheme == .dark ? .darkAqua : .aqua)
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: .now + 0.5)
        // The panel settles on its height once it has been measured.
        window.setContentSize(host.fittingSize)
        RunLoop.main.run(until: .now + 0.2)
        guard let picture = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { return }
        host.cacheDisplay(in: host.bounds, to: picture)
        try? picture.representation(using: .png, properties: [:])?.write(to: file)
    }
}

/// The icon on macOS's 1024 grid, at half size for a Retina render.
private struct AppIcon: View {
    var body: some View {
        MarkView(size: 236)
            .foregroundStyle(Color(red: 0.290, green: 0.835, blue: 0.773))
            .frame(width: 412, height: 412)
            .background(Color(red: 0.05, green: 0.065, blue: 0.10), in: RoundedRectangle(cornerRadius: 92, style: .continuous))
            .frame(width: 512, height: 512)
    }
}
#endif
