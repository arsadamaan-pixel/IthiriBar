import Testing
@testable import IthiriBarKit

@Test func addressSelection() {
    let addresses = [(interface: "en2", address: "10.0.0.2"), (interface: "en1", address: "10.0.0.1"), (interface: "utun2", address: "100.64.0.2"), (interface: "en0", address: "169.254.1.1")]
    let result = MacAddresses.choose(from: addresses, preferred: ["en2"])
    #expect(result.local == "10.0.0.2")
    #expect(result.tailscale == "100.64.0.2")
}
