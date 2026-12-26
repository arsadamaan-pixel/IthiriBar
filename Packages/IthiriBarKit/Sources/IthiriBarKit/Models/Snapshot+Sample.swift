import Foundation

/// A made-up snapshot with something in every row, for looking at the panel without
/// waiting for the agents to be in exactly that state. Nothing in it is anyone's usage.
extension Snapshot {
    public static var sample: Snapshot {
        let now = Date()
        func limit(_ agent: Agent, _ title: String, _ used: Double, hours: Double, of length: Double) -> UsageLimit {
            UsageLimit(agent: agent, title: title, percentUsed: used,
                       resetsAt: now.addingTimeInterval(hours * 3600), windowLength: length * 3600)
        }
        return Snapshot(
            limits: [
                limit(.codex, "5h", 46, hours: 2, of: 5),
                limit(.codex, "Weekly", 91, hours: 96, of: 168),
                limit(.claude, "5h", 23, hours: 4.7, of: 5),
                limit(.claude, "Weekly \u{00B7} all models", 13, hours: 85, of: 168),
                limit(.geminiApp, "Current", 2, hours: 1.6, of: 5),
                limit(.geminiApp, "Weekly", 0, hours: 82, of: 168),
                limit(.antigravity, "5h \u{00B7} Gemini", 34, hours: 3.2, of: 5),
                limit(.antigravity, "Weekly \u{00B7} Gemini", 68, hours: 50, of: 168),
            ],
            conversations: [
                Conversation(agent: .claude, id: "1", name: "Build the live session reader and pin the file shapes",
                             project: "ithiribar", isBusy: true, pid: 1, contextPercent: 41, contextTokens: 410_000,
                             tokens: SessionTokens(total: 18_423_917, cached: 17_120_400),
                             model: "Opus 5", effort: "high", branch: "main", lastActivity: now),
                Conversation(agent: .codex, id: "2", name: "Verify the limit parser against the real output",
                             project: "ithiribar", isBusy: true, pid: 2, contextPercent: 18, contextTokens: 85_122,
                             tokens: SessionTokens(total: 2_706_129, cached: 2_610_506),
                             model: "gpt-5.6", effort: "medium", branch: "main", lastActivity: now.addingTimeInterval(-60)),
                Conversation(agent: .antigravity, id: "3", name: "Rename the settings pane",
                             project: "website", isBusy: false, pid: 3, contextTokens: 162_170,
                             tokens: SessionTokens(total: 1_204_310, cached: 960_120), model: "Gemini Helium", effort: "medium",
                             lastActivity: now.addingTimeInterval(-600)),
            ],
            lastWritten: Dictionary(uniqueKeysWithValues: Agent.allCases.map { ($0, now) }),
            readAt: now,
            accounts: Dictionary(uniqueKeysWithValues: Agent.allCases.map { ($0, AccountStatus(fetchedAt: now)) }),
            identities: [.claude: Identity(plan: "Max"), .codex: Identity(plan: "Plus"), .geminiApp: Identity(plan: "Pro")],
            lastModels: [.geminiApp: "Gemini Neon \u{00B7} high"])
    }
}
