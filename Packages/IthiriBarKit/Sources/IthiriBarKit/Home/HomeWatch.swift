import Foundation

/// Announces a change once two readings in a row agree, so a moment's failure says nothing.
public struct HomeWatch: Sendable {
    public enum Transition: Equatable, Sendable { case wentDown, cameBack }
    private var settled: HomeStatus.State?
    private var pending: HomeStatus.State?
    public init() {}
    public mutating func observe(_ state: HomeStatus.State?) -> Transition? {
        guard let state, state != .unknown else { pending = nil; return nil }
        guard pending == state else { pending = state; return nil }
        pending = nil
        guard let previous = settled else { settled = state; return nil }
        guard previous != state else { return nil }
        settled = state
        return state == .down ? .wentDown : .cameBack
    }
}
