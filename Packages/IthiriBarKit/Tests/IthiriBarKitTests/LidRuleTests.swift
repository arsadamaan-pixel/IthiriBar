import Testing
@testable import IthiriBarKit

@Suite("LidRule")
struct LidRuleTests {
    @Test func stopsAtALowBatteryOnlyWhileOnBattery() {
        #expect(LidRule.stop(battery: 11, isOnBattery: true, isTooHot: false) == nil)
        #expect(LidRule.stop(battery: 10, isOnBattery: true, isTooHot: false) == .battery)
        #expect(LidRule.stop(battery: 3, isOnBattery: false, isTooHot: false) == nil)
        #expect(LidRule.stop(battery: nil, isOnBattery: true, isTooHot: false) == nil)
    }

    @Test func heatStopsItOnAnyPower() {
        #expect(LidRule.stop(battery: 80, isOnBattery: false, isTooHot: true) == .heat)
        #expect(LidRule.stop(battery: 5, isOnBattery: true, isTooHot: true) == .heat)
    }
}
