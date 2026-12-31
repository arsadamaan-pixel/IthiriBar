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
