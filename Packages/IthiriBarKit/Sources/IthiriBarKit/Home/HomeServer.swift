import Foundation

/// Only what is shown is decoded: the answer has private fields that the app must not hold.
public struct HomeStatus: Decodable, Equatable, Sendable {
    public enum State: Equatable, Sendable { case working, down, unknown }
    private struct Verdict: Decodable { let state: String?; let cause: String?; let action: String? }
    public let state: State
    public let cause: String?
    public let action: String?
    public let parts: [String: String]
    public let outageSince: Date?
    private enum CodingKeys: String, CodingKey { case verdict, parts, outageSince }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let verdict = try c.decode(Verdict.self, forKey: .verdict)
        switch verdict.state { case "ok": state = .working; case "down": state = .down; default: state = .unknown }
        cause = verdict.cause; action = verdict.action
        parts = try c.decodeIfPresent([String: String].self, forKey: .parts) ?? [:]
        if let ms = try? c.decode(Double.self, forKey: .outageSince) { outageSince = Date(timeIntervalSince1970: ms / 1000) }
        else if let text = try? c.decode(String.self, forKey: .outageSince) {
            let format = ISO8601DateFormatter()
            outageSince = format.date(from: text) ?? { format.formatOptions.insert(.withFractionalSeconds); return format.date(from: text) }()
        } else { outageSince = nil }
    }
}
public enum HomeServer {
    public static func endpoint(_ base: String, _ path: String) -> URL? {
        let text = base.contains("://") ? base : "http://" + base
        guard var parts = URLComponents(string: text), let scheme = parts.scheme?.lowercased(),
              ["http", "https"].contains(scheme), parts.host?.isEmpty == false,
              parts.user == nil, parts.password == nil, parts.query == nil, parts.fragment == nil,
              (parts.path.isEmpty || parts.path == "/"), path.hasPrefix("/"), !path.hasPrefix("//") else { return nil }
        parts.path = path
        return parts.url
    }
}
