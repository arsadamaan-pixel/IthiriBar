import Foundation
import Testing
@testable import IthiriBarKit

@Test func forecastThresholds() {
    let now = Date(timeIntervalSince1970: 100000)
    let limit = UsageLimit(agent: .codex, title: "5h", percentUsed: 60, resetsAt: now.addingTimeInterval(3 * 3600))
    #expect(UsageForecast.fullAt(limit, now: now, isStale: false) == now.addingTimeInterval(4800))
    #expect(UsageForecast.fullAt(limit, now: now, isStale: true) == nil)
}
