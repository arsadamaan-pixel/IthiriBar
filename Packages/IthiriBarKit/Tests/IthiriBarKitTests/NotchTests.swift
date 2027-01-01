import CoreGraphics
import Foundation
import Testing
@testable import IthiriBarKit

@Suite struct NotchTests {
    private let screen = CGRect(x: 0, y: 0, width: 1512, height: 982)
    private let left = CGRect(x: 0, y: 950, width: 663.5, height: 32), right = CGRect(x: 848.5, y: 950, width: 663.5, height: 32)

    @Test func notchIsBetweenTheTwoParts() {
        #expect(NotchGeometry.notch(screen: screen, safeTop: 32, left: left, right: right) == CGRect(x: 663.5, y: 950, width: 185, height: 32))
        #expect(NotchGeometry.notch(screen: screen, safeTop: 0, left: nil, right: nil) == nil)
        #expect(NotchGeometry.notch(screen: screen, safeTop: 32, left: left, right: nil) == nil)
    }

    @Test func drawnNotchIsInTheMiddleOfTheMenuBar() {
        let monitor = CGRect(x: 0, y: 0, width: 2560, height: 1440)
        #expect(NotchGeometry.drawnNotch(screen: monitor, visible: CGRect(x: 0, y: 70, width: 2560, height: 1339)) == CGRect(x: 1188, y: 1409, width: 185, height: 31))
        #expect(NotchGeometry.drawnNotch(screen: monitor, visible: monitor).height == 30)
    }

    @Test func fullScreenIncludesSplitViewButNotOrdinaryWindows() {
        let screen = CGRect(x: 100, y: 50, width: 1000, height: 700)
        #expect(NotchGeometry.isFullScreen(screen: screen, ordinaryTop: 750, windows: [CGRect(x: 600, y: 50, width: 500, height: 700)]))
        #expect(!NotchGeometry.isFullScreen(screen: screen, ordinaryTop: 750, windows: [CGRect(x: 100, y: 51, width: 1000, height: 699)]))
        #expect(!NotchGeometry.isFullScreen(screen: screen, ordinaryTop: 750, windows: [CGRect(x: 90, y: 50, width: 1010, height: 700)]))
    }

    @Test func fullScreenBesideARealNotchEndsBelowIt() {
        let screen = CGRect(x: 0, y: 0, width: 1512, height: 982)
        #expect(NotchGeometry.isFullScreen(screen: screen, ordinaryTop: 948, windows: [CGRect(x: 0, y: 0, width: 1512, height: 949)]))
        #expect(!NotchGeometry.isFullScreen(screen: screen, ordinaryTop: 948, windows: [CGRect(x: 0, y: 0, width: 1512, height: 948)]))
        // The title bar that macOS keeps ready beside it.
        #expect(!NotchGeometry.isFullScreen(screen: screen, ordinaryTop: 948, windows: [CGRect(x: 0, y: 917, width: 1512, height: 32)]))
    }

    @Test func fullScreenOfABrowserInPieces() {
        let screen = CGRect(x: 0, y: 0, width: 1512, height: 982)
        // Brave, as measured: the page, the toolbar and the tabs.
        let page = CGRect(x: 0, y: 0, width: 1512, height: 835), toolbar = CGRect(x: 0, y: 835, width: 1512, height: 74)
        let tabs = CGRect(x: 0, y: 909, width: 1512, height: 40)
        #expect(NotchGeometry.isFullScreen(screen: screen, ordinaryTop: 948, windows: [page, toolbar, tabs]))
        #expect(!NotchGeometry.isFullScreen(screen: screen, ordinaryTop: 948, windows: [page, toolbar]))
        // Something small at the very top over an ordinary window.
        #expect(!NotchGeometry.isFullScreen(screen: screen, ordinaryTop: 948, windows: [page, CGRect(x: 700, y: 909, width: 200, height: 73)]))
    }

    @Test func fullScreenTakesClicksOnlyAtTheEdge() {
        let notch = CGRect(x: 500, y: 950, width: 185, height: 30)
        #expect(NotchGeometry.fullScreenEdge(notch: notch) == CGRect(x: 500, y: 974, width: 185, height: 6))
    }

    @Test func panelHangsFromTheTopInTheMiddle() {
        let notch = CGRect(x: 663.5, y: 950, width: 185, height: 32)
        #expect(NotchGeometry.frame(size: .init(width: 860, height: 500), notch: notch, screen: screen) == CGRect(x: 326, y: 482, width: 860, height: 500))
    }

    @Test func panelFitsANarrowDisplayBesideAnother() {
        let small = CGRect(x: -800, y: 100, width: 800, height: 600)
        let frame = NotchGeometry.frame(size: .init(width: 860, height: 900), notch: CGRect(x: -500, y: 668, width: 185, height: 32), screen: small)
        #expect(frame == CGRect(x: -792, y: 108, width: 784, height: 592))
    }

    private func session(_ agent: Agent, _ id: String, busy: Bool) -> Conversation {
        Conversation(agent: agent, id: id, name: id, project: "p", isBusy: busy, pid: 1)
    }

    @Test func runningSessionsTakeTurnsInTheUsersOrder() {
        let a = session(.codex, "a", busy: true), b = session(.claude, "b", busy: true), c = session(.claude, "c", busy: true), d = session(.antigravity, "d", busy: false)
        #expect(WorkingAgents.turns(Snapshot(conversations: [a, b, c, d]), order: [.antigravity, .claude, .codex])
            == [.limits(.claude), .session(b), .session(c), .limits(.codex), .session(a)])
        // Nothing runs: one agent's limits stay.
        #expect(WorkingAgents.turns(Snapshot(conversations: [d]), order: [.claude, .antigravity]) == [.limits(.antigravity)])
        #expect(!WorkingAgents.isRunning(Snapshot(conversations: [d]), order: [.claude, .antigravity]))
        #expect(WorkingAgents.isRunning(Snapshot(conversations: [a, b, c, d]), order: [.antigravity, .claude, .codex]))
        #expect(WorkingAgents.turns(Snapshot(limits: [UsageLimit(agent: .codex, title: "5h", percentUsed: 1, resetsAt: nil)]), order: [.claude, .codex]) == [.limits(.codex)])
        #expect(WorkingAgents.turns(Snapshot(), order: []).isEmpty)
    }

    @Test func aWaitingSessionStaysUntilItIsAnswered() {
        func waits(_ id: String) -> Conversation { Conversation(agent: .claude, id: id, name: id, project: "p", isBusy: false, pid: 1, isWaiting: true) }
        let a = session(.codex, "a", busy: true), b = waits("b"), c = waits("c")
        #expect(WorkingAgents.turns(Snapshot(conversations: [a, b]), order: [.codex, .claude]) == [.session(b)])
        #expect(WorkingAgents.turns(Snapshot(conversations: [a, b, c]), order: [.codex, .claude]) == [.session(b), .session(c)])
        // The user has hidden Claude.
        #expect(WorkingAgents.turns(Snapshot(conversations: [a, b]), order: [.codex]) == [.limits(.codex), .session(a)])
        #expect(WorkingAgents.waitingText([a]) == nil)
        #expect(WorkingAgents.waitingText([a, b]) == "Claude needs you")
        #expect(WorkingAgents.waitingText([a, b, c]) == "2 sessions need you")
    }

    @Test func elapsedTimeIsKnownOrAbsent() {
        let now = Date(timeIntervalSince1970: 1_000_000)
        func elapsed(_ left: Double?, _ length: Double?) -> Double? {
            UsageLimit(agent: .codex, title: "5h", percentUsed: 0, resetsAt: left.map { now.addingTimeInterval($0) }, windowLength: length).elapsed(at: now)
        }
        #expect(elapsed(4500, 18000) == 0.75)
        #expect(elapsed(0, 18000) == 1)
        #expect(elapsed(18060, 18000) == 0)
        for (left, length) in [(-1, 18000), (20000, 18000), (nil, 18000), (100, nil), (100, 0)] as [(Double?, Double?)] {
            #expect(elapsed(left, length) == nil)
        }
    }

    @Test func signShowsNoOldFigure() {
        let now = Date(timeIntervalSince1970: 1_000_000)
        func limit(_ title: String, _ used: Double, _ hours: Double) -> UsageLimit {
            UsageLimit(agent: .claude, title: title, percentUsed: used, resetsAt: now.addingTimeInterval(hours * 3600))
        }
        var snapshot = Snapshot(limits: [limit("5h", 23, -1), limit("Weekly \u{00B7} all models", 13, 80), limit("Weekly \u{00B7} Fable", 50, 80)])
        snapshot.lastWritten[.claude] = now
        let figures = WorkingAgents.limits(of: .claude, in: snapshot, at: now)
        #expect(figures.short == nil)
        #expect(figures.weekly?.percentUsed == 13)
        snapshot.lastWritten[.claude] = now.addingTimeInterval(-3600)
        #expect(WorkingAgents.limits(of: .claude, in: snapshot, at: now).weekly == nil)
    }
}
