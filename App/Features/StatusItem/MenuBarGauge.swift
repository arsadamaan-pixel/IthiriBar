import AppKit
import IthiriBarKit

/// What the menu bar item shows: one provider at a time, its fullest window, taking turns.
enum MenuBarGauge {
    /// nil when no provider has a figure: the item then shows the app's symbol.
    static func make(from snapshot: Snapshot, agents: [Agent], turn: Int, showsName: Bool, now: Date) -> StatusItemGauge? {
        let turns = snapshot.menuBarTurns(showing: agents, at: now)
        guard !turns.isEmpty else { return nil }
        let fullest = turns[turn % turns.count]
        // The tooltip has all of them, so nobody has to wait for a turn.
        let lines = agents.map { agent -> String in
            guard let limit = snapshot.fullest(of: agent, at: now) else { return "\(agent.title): unavailable" }
            let left = limit.resetsAt.map { ", resets in \(Format.short($0.timeIntervalSince(now)))" } ?? ""
            return "\(agent.title) \u{00B7} \(limit.title): \(Format.percent(limit.percentUsed)) used\(left)\(snapshot.isStale(agent, at: now) ? ", stale" : "")"
        }
        let level = Palette.level(fullest.percentUsed)
        let alpha: CGFloat = snapshot.isStale(fullest.agent, at: now) ? 0.5 : 1
        return StatusItemGauge(name: fullest.agent.title, logo: showsName ? nil : AgentGlyph.image(of: fullest.agent),
                               value: Format.percent(fullest.percentUsed),
                               fraction: fullest.percentUsed / 100,
                               dark: Palette.nsColor(level, dark: true).withAlphaComponent(alpha),
                               light: Palette.nsColor(level, dark: false).withAlphaComponent(alpha),
                               summary: (["IthiriBar"] + lines).joined(separator: "\n"))
    }
}
