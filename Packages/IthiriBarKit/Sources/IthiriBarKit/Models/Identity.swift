import Foundation

/// The plan an agent's figures belong to, drawn as a small badge beside its name. Who is
/// signed in is never read or kept.
public struct Identity: Equatable, Codable, Sendable {
    /// "Max 20x", "Pro Lite", "Free".
    public var plan: String?

    public init(plan: String? = nil) { self.plan = plan }

    public var isEmpty: Bool { plan == nil }

    public func merged(with other: Identity) -> Identity { Identity(plan: other.plan ?? plan) }
}
