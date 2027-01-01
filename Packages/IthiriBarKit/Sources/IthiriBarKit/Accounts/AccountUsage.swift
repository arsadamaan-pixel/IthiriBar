import Foundation

/// Asks each provider how much of each window is used, through the provider's own command
/// line tool. No token, password store or browser data is read here.
public enum AccountUsage {
    public enum Problem: Error, Equatable, Sendable {
        case toolMissing(String)
        case notSignedIn
        /// The Gemini app's usage page needs the user to sign in, in the app's own window.
        case needsGoogleSignIn
        case timedOut
        case offline
        case rateLimited
        case unreadable

        /// A few words for the panel.
        public var description: String {
            switch self {
            case .toolMissing(let name): "\(name) not found"
            case .notSignedIn: "sign in again"
            case .needsGoogleSignIn: "not signed in"
            case .timedOut: "no answer"
            case .offline: "offline"
            case .rateLimited: "asked too often"
            case .unreadable: "unavailable"
            }
        }

        /// What a person can do about it from the panel, when there is something.
        public func action(for agent: Agent) -> AccountAction? {
            switch (self, agent) {
            case (.needsGoogleSignIn, _): .signInToGemini
            case (.notSignedIn, .claude), (.notSignedIn, .codex), (.notSignedIn, .antigravity): .signInToTool
            default: nil
            }
        }
    }

    /// What the provider reports, or why it could not be asked. The Gemini app has no tool;
    /// the app target reads its usage page.
    public static func fetch(_ agent: Agent, now: Date = .now) async -> Result<Reading, Problem> {
        guard let name = agent.toolName else { return .failure(.needsGoogleSignIn) }
        guard let tool = CommandLineTool(named: name) else { return .failure(.toolMissing(name)) }
        do {
            switch agent {
            case .codex:
                let output = try await tool.run(["app-server"], input: CodexReader.limitsRequest,
                                                until: CodexReader.hasAnswer)
                return CodexReader.accountReading(from: output)
            case .claude:
                guard await claudeOnline() else { return .failure(.offline) }
                let output = try await tool.run(["-p", "/usage", "--output-format", "json", "--no-session-persistence"])
                return ClaudeReader.accountReading(from: output, now: now)
            case .antigravity:
                return AntigravityReader.accountReading(from: try await tool.run(["usage", "--json"]))
            case .geminiApp:
                return .failure(.needsGoogleSignIn)
            }
        } catch CommandLineTool.Failure.timedOut {
            return .failure(.timedOut)
        } catch CommandLineTool.Failure.failed(let message) {
            return .failure(problem(from: message))
        } catch {
            return .failure(.unreadable)
        }
    }

    /// Whether the internet really answers. Without it `claude` repeats its last figure as if it
    /// were new. Any answer will do, an error page too.
    static func claudeOnline(session: URLSession = .shared) async -> Bool {
        guard let page = URL(string: "https://api.anthropic.com") else { return false }
        var request = URLRequest(url: page)
        request.httpMethod = "HEAD"
        request.timeoutInterval = 8
        request.httpShouldHandleCookies = false
        // An answer kept from before says nothing about now.
        request.cachePolicy = .reloadIgnoringLocalCacheData
        do {
            _ = try await session.data(for: request)
            return true
        } catch {
            return false
        }
    }

    /// The problem behind a tool's own error message. The message itself is never kept: it
    /// may name the account.
    static func problem(from message: String) -> Problem {
        let words = message.lowercased()
        // Not "rate limit" alone: Codex says "failed to fetch codex rate limits" of any failure.
        if ["429", "rate limited", "rate limit exceeded", "too many requests"].contains(where: words.contains) {
            return .rateLimited
        }
        if ["error sending request", "dial tcp", "no such host", "network is unreachable", "enotfound"]
            .contains(where: words.contains) { return .offline }
        if ["log in", "login", "logged in", "sign in", "authenticat", "unauthorized"].contains(where: words.contains) {
            return .notSignedIn
        }
        return .unreadable
    }
}

/// What the panel offers to do about an account that did not answer.
public enum AccountAction: String, Codable, Sendable {
    case signInToGemini
    // Keep the stored value so existing account records still decode.
    case signInToTool = "signInToAntigravity"

    public var title: String { "Sign in" }

    public func explanation(for agent: Agent) -> String {
        switch self {
        case .signInToGemini:
            "The Gemini app shows its limits only on its own web page. Sign in to Google in the window that opens; this app never sees your password."
        case .signInToTool:
            "\(agent.title)'s tool is signed out. \(agent == .claude ? "Type /login in" : "Sign in to it in") the Terminal window that opens, then refresh; this app never sees your password."
        }
    }
}
