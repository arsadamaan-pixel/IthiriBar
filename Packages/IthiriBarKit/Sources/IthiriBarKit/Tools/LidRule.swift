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
}
