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

    @Test func workingAgentsComeOnceInTheUsersOrder() {
        let sessions = [session(.codex, "a", busy: true), session(.claude, "b", busy: true), session(.claude, "c", busy: true), session(.antigravity, "d", busy: false)]
        #expect(WorkingAgents.list(sessions, order: [.claude, .antigravity, .codex]) == [.claude, .codex])
        #expect(WorkingAgents.list(sessions, order: [.geminiApp]).isEmpty)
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
