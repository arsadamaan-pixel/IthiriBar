import Foundation
import Testing
@testable import IthiriBarKit

@Test func turnWatchEdges() {
    let now = Date(timeIntervalSince1970: 1000)
    func session(_ busy: Bool, waiting: Bool = false, aborted: Bool = false) -> Conversation {
        Conversation(agent: .codex, id: "s", name: "Test", project: "demo", isBusy: busy, pid: 1, isWaiting: waiting, wasAborted: aborted)
    }
    var watch = TurnWatch()
    #expect(watch.observe([session(true)], now: now).isEmpty)
    #expect(watch.observe([session(false, waiting: true)], now: now.addingTimeInterval(5)).map(\.kind) == [.needsYou])
    #expect(watch.observe([session(false, waiting: true)], now: now.addingTimeInterval(9)).isEmpty)
    #expect(watch.observe([session(false)], now: now.addingTimeInterval(11)).map(\.kind) == [.finished])
    #expect(watch.observe([session(true)], now: now).isEmpty)
    #expect(watch.observe([session(false, aborted: true)], now: now.addingTimeInterval(20)).isEmpty)
}

@Test func firstWaitingAndDisappearedSessionsDoNotAnnounce() {
    let now = Date(timeIntervalSince1970: 1000)
    let waiting = Conversation(agent: .claude, id: "s", name: "Test", project: "demo", isBusy: false, pid: 1, isWaiting: true)
    let busy = Conversation(agent: .claude, id: "s", name: "Test", project: "demo", isBusy: true, pid: 1)
    let idle = Conversation(agent: .claude, id: "s", name: "Test", project: "demo", isBusy: false, pid: 1)
    var watch = TurnWatch()
    #expect(watch.observe([waiting], now: now).isEmpty)
    #expect(watch.observe([busy], now: now).isEmpty)
    #expect(watch.observe([], now: now).isEmpty)
    #expect(watch.observe([idle], now: now.addingTimeInterval(30)).isEmpty)
}
