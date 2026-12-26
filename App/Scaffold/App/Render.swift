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
                    route: route, sessionsReadAt: { .now }))
                    .frame(width: PanelStyles.style(style).width)
                    .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
            }
        }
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
