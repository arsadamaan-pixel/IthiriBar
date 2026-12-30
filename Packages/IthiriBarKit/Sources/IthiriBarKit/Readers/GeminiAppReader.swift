import Foundation

/// Reads the text of the Gemini app's own usage page (gemini.google.com/usage, in English).
/// The page is undocumented: both windows must be there, or nothing is reported.
public enum GeminiAppReader {
    public static func reading(fromPage text: String, zone: TimeZone = .current, now: Date = .now) -> Reading? {
        guard let current = text.range(of: "Current usage"),
              let weekly = text.range(of: "Weekly limit", range: current.upperBound..<text.endIndex),
              let session = limit(String(text[current.upperBound..<weekly.lowerBound]), title: "Current",
                                  length: nil, zone: zone, now: now),
              let week = limit(String(text[weekly.upperBound...]), title: "Weekly",
                               length: 7 * 86400, zone: zone, now: now)
        else { return nil }
        let plan = text[..<current.lowerBound].firstMatch(of: /Usage limits\s+([A-Z]{2,12})\b/)
            .map { String($0.1).capitalized }
        return Reading(limits: [session, week], identity: Identity(plan: plan))
    }

    private static func limit(_ text: String, title: String, length: TimeInterval?,
                              zone: TimeZone, now: Date) -> UsageLimit? {
        guard let used = text.firstMatch(of: /(\d{1,3}(?:\.\d+)?)\s?% used/).flatMap({ Double($0.1) }),
              used <= 100 else { return nil }
        let reset = text.firstMatch(of: /Resets (?:at )?((?:[A-Z][a-z]+ \d{1,2}(?:, \d{4})? at )?\d{1,2}(?::\d{2})?\s?[AP]M)/)
            .flatMap { ResetTime.parse(String($0.1).replacing(/\s+/, with: " "), zone: zone, now: now, within: length) }
        return UsageLimit(agent: .geminiApp, title: title, percentUsed: used, resetsAt: reset, windowLength: length)
    }
}
