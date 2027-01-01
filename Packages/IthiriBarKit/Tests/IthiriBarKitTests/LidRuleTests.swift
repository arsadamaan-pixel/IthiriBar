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

    @Test func aRestartMustNotEndIt() {
        func outlives(_ isOn: Bool = true, lid: Bool = false, end: Bool = false, starts: Bool?, shut: Bool = false) -> Bool {
            LidRule.outlivesRestart(isOn: isOn, holdsLid: lid, hasEnd: end, startsWithLid: starts, isLidShut: shut)
        }
        #expect(outlives(false, starts: nil))
        #expect(!outlives(starts: nil))
        #expect(outlives(starts: false))
        #expect(outlives(lid: true, starts: true))
        #expect(!outlives(lid: true, starts: false))
        #expect(!outlives(lid: true, starts: true, shut: true))
        #expect(!outlives(end: true, starts: false))
    }
}
