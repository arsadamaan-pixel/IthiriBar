import Foundation
import Testing
@testable import IthiriBarKit

@Test func homeStatusAndEndpoint() throws {
    let data = Data(#"{"verdict":{"state":"ok","cause":"ready"},"parts":{"a":"ok"},"outageSince":1000,"private":"discard"}"#.utf8)
    let status = try JSONDecoder().decode(HomeStatus.self, from: data)
    #expect(status.state == .working)
    #expect(status.outageSince == Date(timeIntervalSince1970: 1))
    #expect(HomeServer.endpoint("example.test:8080", "/api/home")?.absoluteString == "http://example.test:8080/api/home")
    #expect(HomeServer.endpoint("http://user@example.test", "/api/home") == nil)
}
