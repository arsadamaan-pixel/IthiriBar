import Foundation
import Testing
@testable import IthiriBarKit

@Test func tailscaleDecoding() throws {
    let data = Data(#"{"BackendState":"Running","Self":{"DNSName":"this.example.","Online":true},"Peer":{"one":{"HostName":"other","TailscaleIPs":["100.64.0.1"],"ExitNodeOption":true}}}"#.utf8)
    let status = try #require(TailscaleStatus(data: data))
    #expect(status.state == .connected)
    #expect(status.devices.map(\.name) == ["this", "other"])
    #expect(status.devices.last?.offersExitNode == true)
    #expect(TailscaleStatus(data: Data("{}".utf8)) == nil)
}
