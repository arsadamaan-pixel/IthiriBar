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
                save(panels(snapshot, agents: state == "three" ? [.claude, .codex, .geminiApp] : Agent.allCases), scheme,
                     to: folder.appending(path: "\(state)-\(name).png"))
            }
            save(panels(.sample, route: .status(.claude)), scheme, to: folder.appending(path: "status-\(name).png"))
        }
        for (state, extras, snapshot) in notchStates {
            save(notch(extras, snapshot), .dark, to: folder.appending(path: "notch-\(state).png"))
        }
        let sign = SignView(frame: NSRect(x: 0, y: 0, width: 353, height: 32))
        sign.show(.agent(.claude, left: .init(name: "5h", value: "23%", detail: "4h 41m", color: .white),
                         right: .init(name: "Week", value: "91%", detail: "3d 12h", color: Palette.nsColor(.hot, dark: true))))
        save(sign, to: folder.appending(path: "notch-sign.png"))
        let session = SignView(frame: sign.frame)
        session.show(.agent(.claude, left: .init(name: "", value: "Working", detail: "ithiribar-website", color: Palette.nsColor(.calm, dark: true)),
                            right: .init(name: "", value: "2 working", detail: "3 open", color: .white)))
        save(session, to: folder.appending(path: "notch-sign-session.png"))
        let message = NotchMessage(icon: AnyView(AgentGlyph(agent: .claude, size: 20).foregroundStyle(Palette.agent(.claude, .dark))), title: "Claude is done",
                                   detail: "Build the live session reader", symbol: "checkmark.circle.fill", color: Palette.color(.calm, .dark)) {}
        save(NotchMessageView(message: message, notch: CGSize(width: 185, height: 32)).background(.black, in: NotchShape(radius: 26)), .dark,
             to: folder.appending(path: "notch-message.png"))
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

    private static func panels(_ snapshot: Snapshot, agents: [Agent] = Agent.allCases, route: PanelRoute = .overview) -> some View {
        HStack(alignment: .top, spacing: 24) {
            ForEach(PanelStyleID.allCases, id: \.self) { style in
                OverviewView(style: style, context: OverviewContext(
                    snapshot: snapshot, agents: agents, statuses: ServiceStatus.sampleAll(),
                    route: route, sessionsReadAt: { .now }, showsForecast: true))
                    .frame(width: PanelStyles.style(style).width)
                    .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
            }
        }
    }

    private static func notch(_ extras: NotchExtras, _ snapshot: Snapshot) -> some View {
        NotchOverview(context: OverviewContext(snapshot: snapshot, agents: Agent.allCases, statuses: ServiceStatus.sampleAll(), sessionsReadAt: { .now }, showsForecast: true, lid: LidSwitch()),
                      extras: extras, notch: CGSize(width: 185, height: 32))
            .frame(width: NotchOverview.width).fixedSize(horizontal: false, vertical: true)
            .background(.black, in: NotchShape(radius: 26))
    }

    /// The notch panel with nothing turned on, with everything, and with all of it failing.
    private static var notchStates: [(String, NotchExtras, Snapshot)] {
        let now = Date()
        var plain = NotchExtras(addresses: .choose(from: [("en0", "192.168.1.24"), ("utun4", "100.101.102.103")], preferred: ["en0"]))
        plain.chat = .init(accounts: [], lines: [])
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
        let work = UUID(), own = UUID()
        full.chat = .init(accounts: [.init(id: work, name: "Work", state: .ready, unread: 2), .init(id: own, name: "Private", state: .ready, unread: nil)],
                          lines: [.init(id: UUID(), account: work, title: "Maya", text: "Can you look at the draft?", at: now.addingTimeInterval(-300)),
                                  .init(id: UUID(), account: own, title: "Sam", text: "Thanks, see you Friday", at: now.addingTimeInterval(-2400))])
        let rooms = [("Bedroom", 0, 0, 60, 60), ("Office", 126, 0, 60, 60), ("Kitchen", 60, 0, 66, 50), ("Living", 60, 50, 66, 70), ("Bath", 0, 60, 60, 60), ("Hall", 126, 60, 60, 60)]
            .map { "{\"name\":\"\($0.0)\",\"x\":\($0.1),\"y\":\($0.2),\"width\":\($0.3),\"depth\":\($0.4),\"lights\":[\"\($0.0)\"]}" }.joined(separator: ",")
        let week = [100, 100, 100, 100, 0, 14, 100].enumerated().map { "{\"date\":\"2026-01-0\($0 + 1)\",\"pct\":\($1)}" }.joined(separator: ",")
        full.home = .init(reach: .reached, status: decode("{\"verdict\":{\"state\":\"ok\",\"cause\":\"Everything answers.\"},\"parts\":{}}"),
                          lights: decode("{\"on\":[\"Kitchen\",\"Hall\"],\"fan\":1}"), week: decode("{\"days\":[\(week)],\"uptimePercent\":73}"), rooms: decode("[\(rooms)]"))
        let status = TailscaleStatus(data: Data("{\"BackendState\":\"Running\",\"Self\":{\"HostName\":\"mac\",\"Online\":true},\"Peer\":{\"a\":{\"HostName\":\"server\",\"Online\":true},\"b\":{\"HostName\":\"phone\",\"Online\":true}}}".utf8))!
        full.tools = [.tailscale(.init(state: .ready(status), problem: nil)), .windows(isInstalled: true) { _ in }, .lid,
                      .monitor([.init(id: 1, name: "Monitor", brightness: 0.7, isSoftware: false)]) { _, _ in }]
        var broken = NotchExtras()
        broken.agenda = Agenda(events: [], now: now, calendar: .current)
        broken.chat = .init(accounts: [.init(id: work, name: "Work", state: .signedOut, unread: nil), .init(id: own, name: "Private", state: .unavailable, unread: nil)], lines: [])
        broken.home = .init(reach: .notReached, status: nil, lights: nil, week: nil, rooms: nil)
        broken.tools = [.tailscale(.init(state: .missing, problem: nil)), .windows(isInstalled: false) { _ in }, .monitor([]) { _, _ in }]
        return [("plain", plain, .sample), ("full", full, .sample), ("broken", broken, states.first { $0.0 == "signedout" }!.1), ("hard", plain, states.first { $0.0 == "hard" }!.1)]
    }

    /// What the sample does not show: old figures, no figures, fewer providers, and limits
    /// that are hard to lay out.
    private static var states: [(String, Snapshot)] {
        let now = Date()
        var stale = Snapshot.sample
        for agent in Agent.allCases { stale.lastWritten[agent] = now.addingTimeInterval(-47 * 60) }
        stale.accounts[.claude] = AccountStatus(problem: "Offline")
        stale.credits[.codex] = Credits(balance: 12.4)

        var signedOut = Snapshot.sample
        signedOut.limits.removeAll { $0.agent == .geminiApp || $0.agent == .antigravity }
        signedOut.accounts[.geminiApp] = AccountStatus(problem: "Signed out", action: .signInToGemini)
        signedOut.accounts[.antigravity] = AccountStatus(problem: "agy did not answer")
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
            limit(.antigravity, "5h \u{00B7} Claude/GPT", 7, 5),
        ]
        hard.lastModels[.geminiApp] = "Gemini 3.5 Pro Thinking Experimental \u{00B7} high"
        return [("stale", stale), ("signedout", signedOut), ("three", .sample), ("hard", hard)]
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
