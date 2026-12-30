import Foundation

/// A new chat message as Google's page announced it.
public struct ChatNote: Identifiable, Sendable {
    public let id: UUID
    public let title: String
    public let text: String
    public let at: Date

    public init(id: UUID = UUID(), title: String, text: String, at: Date = Date()) {
        self.id = id
        self.title = String(title.prefix(200))
        self.text = String(text.prefix(500))
        self.at = at
    }
}

/// What the title of Google Chat's page tells.
public enum ChatPage {
    public static func unread(fromTitle title: String) -> Int? {
        guard title.localizedCaseInsensitiveContains("chat") else { return nil }
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if let match = trimmed.firstMatch(of: /^\(([0-9]+)\)/) ?? trimmed.firstMatch(of: /\(([0-9]+)\)$/) {
            return Int(match.1)
        }
        // Without a number nothing is known: "0" would be a guess.
        return nil
    }
}
