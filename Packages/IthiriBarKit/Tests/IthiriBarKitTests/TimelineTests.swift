import Foundation
import Testing
@testable import IthiriBarKit

@Suite("Timeline and tiles")
struct TimelineTests {
    let now = Date(timeIntervalSince1970: 1_800_000_000)

    func place(_ hours: Double) -> Double? { ResetScale.place(of: now.addingTimeInterval(hours * 3600), at: now) }

    @Test func aMarkStandsWhereItsResetIs() {
        #expect(place(0) == 0)
        #expect(place(12) == 0.25)
        #expect(place(24) == 0.5)
        #expect(place(96) == 0.75)
        #expect(place(168) == 1)
        #expect(place(400) == 1)
        #expect(place(-0.1) == nil)
        #expect(ResetScale.place(of: nil, at: now) == nil)
    }

    @Test func aShortTitleNeverStandsForTwoWindows() {
        func names(_ titles: String...) -> [String] {
            let limits = titles.map { UsageLimit(agent: .claude, title: $0, percentUsed: 0, resetsAt: nil) }
            return limits.map { limits.shortTitle(of: $0) }
        }
        #expect(names("5h", "Weekly \u{00B7} all models") == ["5h", "Weekly"])
        #expect(names("5h", "Weekly \u{00B7} all models", "Weekly \u{00B7} Fable") == ["5h", "Weekly", "Weekly \u{00B7} Fable"])
        #expect(names("5h \u{00B7} Gemini", "Weekly \u{00B7} Gemini") == ["5h", "Weekly"])
        #expect(names("5h \u{00B7} Gemini", "5h \u{00B7} Claude/GPT") == ["5h \u{00B7} Gemini", "5h \u{00B7} Claude/GPT"])
    }
}
