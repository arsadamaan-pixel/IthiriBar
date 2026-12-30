import Testing
@testable import IthiriBarKit

@Test func homeWatchNeedsConsecutiveReadings() {
    var watch = HomeWatch()
    #expect(watch.observe(.working) == nil)
    #expect(watch.observe(.working) == nil)
    #expect(watch.observe(.down) == nil)
    #expect(watch.observe(nil) == nil)
    #expect(watch.observe(.down) == nil)
    #expect(watch.observe(.down) == .wentDown)
}
