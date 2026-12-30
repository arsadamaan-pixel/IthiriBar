import Foundation
import Testing
@testable import IthiriBarKit

@Test func googleAddresses() {
    for host in ["google.com", "chat.google.com", "accounts.google.co.uk", "accounts.youtube.com"] {
        #expect(GoogleAddress.isGoogle(URL(string: "https://\(host)/")!))
    }
    for address in ["https://google.com.evil.example", "https://evilgoogle.com", "http://chat.google.com"] {
        #expect(!GoogleAddress.isGoogle(URL(string: address)!))
    }
}

@Test func chatTitlesAndNoteLimits() {
    #expect(ChatPage.unread(fromTitle: "(3) Google Chat") == 3)
    #expect(ChatPage.unread(fromTitle: "Google Chat (12)") == 12)
    #expect(ChatPage.unread(fromTitle: "Google Chat") == nil)
    #expect(ChatPage.unread(fromTitle: "Inbox (3)") == nil)
    #expect(ChatPage.address(forAccount: " a.b@example.com ").absoluteString == "https://mail.google.com/chat/?authuser=a.b@example.com")
    #expect(ChatPage.address(forAccount: "Work").absoluteString == "https://mail.google.com/chat/")
    #expect(ChatPage.address(forAccount: "a@example.com&x=1").query()?.contains("&") == false)
    let note = ChatNote(title: String(repeating: "a", count: 201), text: String(repeating: "b", count: 501))
    #expect(note.title.count == 200 && note.text.count == 500)
}
