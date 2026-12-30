import Foundation

/// What `tailscale status --json` says.
public struct TailscaleStatus: Sendable {
    public enum State: Equatable, Sendable { case connected, stopped, signedOut, other(String) }
    public struct Device: Equatable, Sendable {
        public let name: String
        public let address: String?
        public let isOnline: Bool
        public let isSelf: Bool
        public let offersExitNode: Bool
        public let isExitNode: Bool
    }
    public let state: State
    public let devices: [Device]
    private struct Input: Decodable {
        struct Node: Decodable {
            let DNSName: String?; let HostName: String?; let TailscaleIPs: [String]?
            let Online: Bool?; let ExitNodeOption: Bool?; let ExitNode: Bool?; let ID: String?
        }
        struct Exit: Decodable { let ID: String? }
        let BackendState: String?; let SelfNode: Node?; let Peer: [String: Node]?; let ExitNodeStatus: Exit?
        enum CodingKeys: String, CodingKey { case BackendState, Peer, ExitNodeStatus; case SelfNode = "Self" }
    }
    public init?(data: Data) {
        guard let input = try? JSONDecoder().decode(Input.self, from: data), let raw = input.BackendState else { return nil }
        switch raw {
        case "Running": state = .connected
        case "Stopped": state = .stopped
        case "NeedsLogin": state = .signedOut
        default: state = .other(raw)
        }
        let nodes = (input.SelfNode.map { [($0, true)] } ?? []) + (input.Peer?.values.map { ($0, false) } ?? [])
        devices = nodes.map { node, own in
            let dns = node.DNSName?.split(separator: ".").first.map(String.init)
            return Device(name: dns.flatMap { $0.isEmpty ? nil : $0 } ?? node.HostName ?? "Unknown",
                          address: node.TailscaleIPs?.first { MacAddresses.ipv4($0) != nil },
                          isOnline: node.Online ?? false, isSelf: own, offersExitNode: node.ExitNodeOption ?? false,
                          isExitNode: node.ExitNode == true || (node.ID != nil && node.ID == input.ExitNodeStatus?.ID))
        }.sorted {
            if $0.isSelf != $1.isSelf { return $0.isSelf }
            if $0.isOnline != $1.isOnline { return $0.isOnline }
            return $0.name.localizedStandardCompare($1.name) == .orderedAscending
        }
    }
}
