import Foundation

/// Every token a session has used so far, counted the way the provider counts them.
public struct SessionTokens: Hashable, Codable, Sendable {
    /// Input, cached input and output together.
    public var total: Int
    /// The part of the total that was read again from the provider's cache.
    public var cached: Int

    public init(total: Int = 0, cached: Int = 0) {
        self.total = total
        self.cached = cached
    }

    static func + (left: SessionTokens, right: SessionTokens) -> SessionTokens {
        SessionTokens(total: left.total + right.total, cached: left.cached + right.cached)
    }
}
