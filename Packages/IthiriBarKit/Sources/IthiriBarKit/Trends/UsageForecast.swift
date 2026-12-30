import Foundation

/// When a limit will be full if the use of its present window goes on at the same pace. A
/// forecast, never a reading: nil whenever it would say little or warn of nothing.
public enum UsageForecast {
    public static func fullAt(_ limit: UsageLimit, now: Date, isStale: Bool) -> Date? {
        let fallback: TimeInterval? = limit.title.hasPrefix("5h") ? 5 * 3600 : (limit.title.hasPrefix("Weekly") ? 7 * 86400 : nil)
        guard !isStale, let end = limit.resetsAt, let length = limit.windowLength ?? fallback,
              length > 0, limit.percentUsed >= 5, limit.percentUsed < 100 else { return nil }
        let elapsed = now.timeIntervalSince(end.addingTimeInterval(-length))
        guard elapsed >= length * 0.1, elapsed < length else { return nil }
        let full = end.addingTimeInterval(-length + elapsed * 100 / limit.percentUsed)
        return full < end ? full : nil
    }
}
