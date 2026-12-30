import Foundation

/// A new chat message as Google's page announced it.
public struct ChatNote: Identifiable, Sendable {
    public let id: UUID
    public let title: String
    public let text: String
    public let at: Date
    /// Its number in the page, where the page can be told that it was clicked.
    public let key: Int?

    public init(id: UUID = UUID(), title: String, text: String, at: Date = Date(), key: Int? = nil) {
        self.id = id
        self.title = String(title.prefix(200))
        self.text = String(text.prefix(500))
        self.at = at
        self.key = key
    }
}

/// What the title of Google Chat's page tells.
public enum ChatPage {
    /// Google Chat for the browser. Only an account named by its address can be asked for;
    /// with another name the browser shows its own first account.
    public static func address(forAccount name: String) -> URL {
        let page = URL(string: "https://mail.google.com/chat/")!
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return name.wholeMatch(of: /[^@\s]+@[^@\s]+\.[^@\s]+/) == nil ? page : page.appending(queryItems: [URLQueryItem(name: "authuser", value: name)])
    }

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
