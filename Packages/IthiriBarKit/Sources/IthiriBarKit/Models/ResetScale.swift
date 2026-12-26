import Foundation

/// Where a reset stands on Timeline's line from now to seven days.
public enum ResetScale {
    /// 0 is now and 1 is seven days or later. The first half is the next 24 hours, the second
    /// the six days after: on one even scale every five-hour window would fall in the first 3%.
    /// Nil with no reset time, or once it has passed.
    public static func place(of reset: Date?, at now: Date) -> Double? {
        guard let hours = reset.map({ $0.timeIntervalSince(now) / 3600 }), hours >= 0 else { return nil }
        return hours <= 24 ? hours / 48 : min(1, 0.5 + (hours - 24) / 288)
    }
}
