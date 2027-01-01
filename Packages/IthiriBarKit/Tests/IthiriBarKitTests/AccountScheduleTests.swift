import Foundation
import Testing
@testable import IthiriBarKit

@Suite("AccountSchedule")
struct AccountScheduleTests {
    let now = Date(timeIntervalSince1970: 1_800_000_000)

    func ago(_ minutes: Double) -> Date { now.addingTimeInterval(-minutes * 60) }

    @Test func theTimerAsksEveryTenMinutesAndSoonerWithNothingInHand() {
        #expect(AccountSchedule().isDue(.timer, now: now, answeredAt: nil))
        #expect(!AccountSchedule(lastAttempt: ago(2)).isDue(.timer, now: now, answeredAt: nil))
        #expect(AccountSchedule(lastAttempt: ago(5)).isDue(.timer, now: now, answeredAt: nil))
        #expect(!AccountSchedule(lastAttempt: ago(9)).isDue(.timer, now: now, answeredAt: ago(9)))
        #expect(AccountSchedule(lastAttempt: ago(10)).isDue(.timer, now: now, answeredAt: ago(10)))
    }

    @Test func aPersonOrAnEndedWindowAsksAtMostEveryTwoMinutes() {
        let recent = AccountSchedule(lastAttempt: ago(1)), older = AccountSchedule(lastAttempt: ago(2))
        for trigger in [AccountSchedule.Trigger.manual, .opened] {
            #expect(!recent.isDue(trigger, now: now, answeredAt: ago(1)))
            #expect(older.isDue(trigger, now: now, answeredAt: ago(2)))
        }
        let ended = [UsageLimit(agent: .claude, title: "5h", percentUsed: 96, resetsAt: ago(0.5))]
        #expect(!recent.isDue(.timer, now: now, answeredAt: ago(1), limits: ended))
        #expect(older.isDue(.timer, now: now, answeredAt: ago(2), limits: ended))
    }

    @Test func aRefusalStopsEveryAskAndTheWaitDoublesUpToTwoHours() {
        var schedule = AccountSchedule()
        let waits = (0..<5).map { _ -> TimeInterval in
            schedule.recordRefusal(now: now)
            return schedule.blockedUntil!.timeIntervalSince(now) / 60
        }
        #expect(waits == [15, 30, 60, 120, 120])
        #expect(!schedule.isDue(.manual, now: now.addingTimeInterval(119 * 60), answeredAt: nil))
        #expect(schedule.isDue(.timer, now: now.addingTimeInterval(121 * 60), answeredAt: nil))
        schedule.recordSuccess()
        #expect(schedule == AccountSchedule())
    }

    @Test func aFailedReadCanBeRetriedImmediatelyButNotDuringARefusal() {
        var schedule = AccountSchedule(lastAttempt: now)
        #expect(schedule.isDue(.retryFailed, now: now, answeredAt: ago(30)))
        schedule.recordRefusal(now: now)
        #expect(!schedule.isDue(.retryFailed, now: now, answeredAt: ago(30)))
        #expect(schedule.isDue(.retryFailed, now: schedule.blockedUntil!, answeredAt: ago(30)))
    }

    @Test func theRecordsOutliveARelaunch() throws {
        let directory = try TemporaryDirectory()
        let store = AccountStore(directory: directory.url.appendingPathComponent("group"))
        #expect(store.read().isEmpty)
        let reading = Reading(limits: [UsageLimit(agent: .claude, title: "5h", percentUsed: 37,
                                                  resetsAt: now.addingTimeInterval(3600), windowLength: 5 * 3600)],
                              identity: Identity(plan: "Max 5x"))
        var schedule = AccountSchedule(lastAttempt: now)
        schedule.recordRefusal(now: now)
        let records: [Agent: AccountRecord] = [
            .claude: AccountRecord(answer: reading, answeredAt: ago(30), problem: "asked too often", schedule: schedule)
        ]
        try store.write(records)
        #expect(store.read() == records)
        // A torn or foreign file costs one early ask, never a crash.
        try Data("{".utf8).write(to: store.url)
        #expect(store.read().isEmpty)
    }
}

@Suite("Snapshot staleness")
struct SnapshotStalenessTests {
    let now = Date(timeIntervalSince1970: 1_800_000_000)

    func snapshot(written minutesAgo: Double, problem: String? = nil) -> Snapshot {
        var snapshot = Snapshot(lastWritten: [.claude: now.addingTimeInterval(-minutesAgo * 60)])
        snapshot.accounts[.claude] = AccountStatus(problem: problem)
        return snapshot
    }

    @Test func numbersAreStaleOnceOldOrAfterAFailedRead() {
        #expect(!snapshot(written: 10).isStale(.claude, at: now))
        #expect(snapshot(written: 20).isStale(.claude, at: now))
        #expect(snapshot(written: 1, problem: "no answer").isStale(.claude, at: now))
        #expect(!Snapshot().isStale(.claude, at: now))
    }
}
