/// When the Mac may no longer be kept awake with its lid closed.
public enum LidRule {
    public enum Stop: Equatable, Sendable { case battery, heat }

    public static let lowestBattery = 10

    /// `battery` is nil on a Mac without one, or when macOS does not say.
    public static func stop(battery: Int?, isOnBattery: Bool, isTooHot: Bool) -> Stop? {
        if isTooHot { return .heat }
        if isOnBattery, let battery, battery <= lowestBattery { return .battery }
        return nil
    }

    /// Whether the app can restart, for an update, without ending what "Keep awake" does now.
    /// `startsWithLid` is what it turns on by itself at its start; nil is nothing.
    public static func outlivesRestart(isOn: Bool, holdsLid: Bool, hasEnd: Bool, startsWithLid: Bool?, isLidShut: Bool) -> Bool {
        guard isOn else { return true }
        // With the lid shut the Mac would sleep in the seconds between.
        return !hasEnd && !isLidShut && startsWithLid == holdsLid
    }
}
