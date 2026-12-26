import SwiftUI
import IthiriBarKit

/// An agent's mark: its provider's logo, or a system symbol when `Resources/logos` has none.
/// The logos are their owners' trademarks: the app must work without the folder.
struct AgentGlyph: View {
    let agent: Agent
    /// The point size the mark is drawn at.
    var size: CGFloat

    var body: some View {
        Group {
            if let logo = Self.logos[agent] {
                Image(nsImage: logo).renderingMode(.template).resizable().aspectRatio(contentMode: .fit)
            } else {
                Image(systemName: agent.symbol).font(.system(size: size * 0.9, weight: .semibold))
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    /// The same mark for the menu bar, which draws with AppKit.
    static func image(of agent: Agent) -> NSImage? { logos[agent] ?? symbols[agent] }

    private static let logos = images { agent in
        Bundle.main.url(forResource: agent.rawValue, withExtension: "svg", subdirectory: "logos").flatMap(NSImage.init(contentsOf:))
    }
    private static let symbols = images { NSImage(systemSymbolName: $0.symbol, accessibilityDescription: nil) }

    private static func images(_ image: (Agent) -> NSImage?) -> [Agent: NSImage] {
        Dictionary(uniqueKeysWithValues: Agent.allCases.compactMap { agent in image(agent).map { (agent, $0) } })
    }
}
