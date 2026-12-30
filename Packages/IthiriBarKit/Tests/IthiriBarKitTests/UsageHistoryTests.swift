import Foundation
import Testing
@testable import IthiriBarKit

@Test func historyRecordsHighest() {
    let now = Date(timeIntervalSince1970: 100000)
    let calendar = Calendar(identifier: .gregorian)
    let limit = UsageLimit(agent: .codex, title: "5h", percentUsed: 40, resetsAt: nil)
    var history = UsageHistory()
    history.record([limit], now: now, calendar: calendar)
    history.record([UsageLimit(agent: .codex, title: "5h", percentUsed: 20, resetsAt: nil)], now: now, calendar: calendar)
    #expect(history.days(2, of: limit.id, now: now, calendar: calendar).map(\.percent) == [nil, 40])
}

@Test func historyFileIsPrivateAndSurvivesARead() throws {
    let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent(".build/history-test-" + UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let url = root.appendingPathComponent("nested/history.json")
    let now = Date(timeIntervalSince1970: 100000)
    var history = UsageHistory()
    history.record([UsageLimit(agent: .codex, title: "5h", percentUsed: 25, resetsAt: nil)], now: now, calendar: Calendar(identifier: .gregorian))
    try history.write(to: url)
    #expect(UsageHistory.read(from: url) == history)
    let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
    #expect((attributes[.posixPermissions] as? NSNumber)?.intValue == 0o600)
    let text = try String(contentsOf: url, encoding: .utf8)
    #expect(!text.contains("resetsAt"))
    try Data("broken".utf8).write(to: url)
    #expect(UsageHistory.read(from: url) == UsageHistory())
}
