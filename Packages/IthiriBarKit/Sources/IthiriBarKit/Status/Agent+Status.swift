import Foundation

/// Where each agent says whether it is working, and which part of it we care about.
///
/// Claude and OpenAI publish a Statuspage-v2-compatible summary, so there is one parser.
public extension Agent {
    /// The page a person opens. Google publishes none for the Gemini app or Antigravity.
    var statusPage: URL? {
        switch self {
        case .claude: URL(string: "https://status.claude.com")
        case .codex: URL(string: "https://status.openai.com")
        case .geminiApp, .antigravity: nil
        }
    }

    /// The machine-readable summary behind that page.
    var statusFeed: URL? { statusPage?.appendingPathComponent("api/v2/summary.json") }

    /// The components this agent runs on, by the names their pages use, matched by prefix.
    /// The rest of the page is listed in the panel but never decides whether the agent is
    /// unwell: claude.ai going down while Claude Code keeps working is not this agent's
    /// outage, and waking someone for it is the mistake this mapping exists to avoid.
    var statusComponents: [String] {
        switch self {
        case .claude: ["Claude Code", "Claude API"]
        case .codex: ["Codex API"]
        case .geminiApp, .antigravity: []
        }
    }
}
