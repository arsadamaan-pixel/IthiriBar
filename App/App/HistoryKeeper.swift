import Foundation
import IthiriBarKit
import Observation
import OSLog

/// Keeps `UsageHistory` in its one small file.
@Observable
final class HistoryKeeper {
    private(set) var history: UsageHistory
    @ObservationIgnored private let file = URL.applicationSupportDirectory.appending(path: "IthiriBar/history.json")

    init() { history = .read(from: file) }

    func record(_ limits: [UsageLimit]) {
        var next = history
        next.record(limits, now: .now, calendar: .current)
        guard next != history else { return }
        history = next
        do { try next.write(to: file) } catch {
            Log.app.error("history not written: \(error.localizedDescription, privacy: .public)")
        }
    }

    func clear() {
        history = UsageHistory()
        try? FileManager.default.removeItem(at: file)
    }
}
