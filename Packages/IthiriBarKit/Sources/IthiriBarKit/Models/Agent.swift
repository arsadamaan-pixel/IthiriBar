import Foundation

/// A coding agent whose usage the app can show. Adding one means a folder, a way to read
/// its limits, and nothing else: the views draw whatever comes back.
public enum Agent: String, CaseIterable, Identifiable, Codable, Sendable, CodingKeyRepresentable {
    case codex, claude, geminiApp, antigravity

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .codex: "Codex"
        case .claude: "Claude"
        case .geminiApp: "Gemini app"
        case .antigravity: "Antigravity"
        }
    }

    /// SF Symbol the agent is drawn with.
    public var symbol: String {
        switch self {
        case .codex: "terminal"
        case .claude: "asterisk"
        case .geminiApp: "sparkle"
        case .antigravity: "arrow.up.circle.dotted"
        }
    }

    /// The provider's command line tool; the Gemini app has none, only a web page.
    public var toolName: String? {
        switch self {
        case .codex: "codex"
        case .claude: "claude"
        case .geminiApp: nil
        case .antigravity: "agy"
        }
    }

    /// Where the agent's own account shows its usage.
    public var usagePage: URL {
        switch self {
        case .codex: URL(string: "https://chatgpt.com/codex/settings/usage")!
        case .claude: URL(string: "https://claude.ai/settings/usage")!
        case .geminiApp: URL(string: "https://gemini.google.com/usage?hl=en")!
        case .antigravity: URL(string: "https://antigravity.google")!
        }
    }

    /// Whether the agent can be asked on this Mac. A web page always can.
    public var isInstalled: Bool { toolName.map { CommandLineTool(named: $0) != nil } ?? true }
}
