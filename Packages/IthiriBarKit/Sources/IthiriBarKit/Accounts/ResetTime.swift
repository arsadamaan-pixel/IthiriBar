import Foundation

/// Reads the reset times the providers write for people: "Dec 25 at 7:20pm", "Dec 29 at
/// 9am", "8:59 PM". The year stands there only when it is another one ("Jan 5, 2027 at 9am");
/// without it the next time that date comes round is meant. One
/// further off than its window is long is a time already past, and gives nothing.
enum ResetTime {
    static func parse(_ text: String, zone: TimeZone = .current, now: Date, within length: TimeInterval? = nil) -> Date? {
        let pattern = /^(?:([A-Z][a-z]{2})[a-z]* (\d{1,2})(?:, (\d{4}))? at )?(\d{1,2})(?::(\d{2}))?\s?([AaPp])[Mm]$/
        guard let match = text.trimmingCharacters(in: .whitespaces).wholeMatch(of: pattern),
              let hour = Int(match.4), (1...12).contains(hour) else { return nil }
        var parts = DateComponents()
        parts.hour = hour % 12 + (match.6.lowercased() == "p" ? 12 : 0)
        parts.minute = match.5.flatMap { Int($0) } ?? 0
        parts.second = 0
        if let month = match.1, let day = match.2 {
            guard let index = months.firstIndex(of: String(month)) else { return nil }
            parts.month = index + 1
            parts.day = Int(day)
            parts.year = match.3.flatMap { Int($0) }
        }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        // A few minutes back: a window that closed as the page was read is still that one,
        // not next year's.
        let next = calendar.nextDate(after: now.addingTimeInterval(-10 * 60), matching: parts, matchingPolicy: .nextTime)
        // An hour of slack for a change of clocks.
        if let next, let length, next.timeIntervalSince(now) > length + 3600 { return nil }
        return next
    }

    private static let months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
}
