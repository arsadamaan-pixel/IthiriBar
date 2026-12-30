import Foundation
import Darwin
import SystemConfiguration

/// This Mac's address in its own network and in Tailscale's. macOS is asked; nothing is sent.
public struct MacAddresses: Equatable, Sendable {
    public let local: String?
    public let tailscale: String?
    static func ipv4(_ address: String) -> [UInt8]? {
        let parts = address.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 4 else { return nil }
        let bytes = parts.compactMap { UInt8($0) }
        return bytes.count == 4 ? bytes : nil
    }
    public static func choose(from addresses: [(interface: String, address: String)], preferred: [String]) -> MacAddresses {
        let locals = addresses.filter { item in
            guard item.interface.hasPrefix("en"), let b = ipv4(item.address) else { return false }
            return b[0] != 127 && b[0] != 0 && !(b[0] == 169 && b[1] == 254)
        }.sorted { a, b in
            let x = preferred.firstIndex(of: a.interface) ?? Int.max
            let y = preferred.firstIndex(of: b.interface) ?? Int.max
            return x == y ? a.interface.localizedStandardCompare(b.interface) == .orderedAscending : x < y
        }
        let tail = addresses.first { item in
            guard item.interface.hasPrefix("utun"), let b = ipv4(item.address) else { return false }
            // Some mobile networks use the same range, so the interface is checked too.
            return b[0] == 100 && (64...127).contains(b[1])
        }
        return MacAddresses(local: locals.first?.address, tailscale: tail?.address)
    }
    public static func current() -> MacAddresses {
        var first: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&first) == 0 else { return choose(from: [], preferred: []) }
        defer { freeifaddrs(first) }
        var addresses: [(interface: String, address: String)] = []
        var cursor = first
        while let entry = cursor {
            defer { cursor = entry.pointee.ifa_next }
            guard let address = entry.pointee.ifa_addr, address.pointee.sa_family == UInt8(AF_INET) else { continue }
            var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            guard getnameinfo(address, socklen_t(address.pointee.sa_len), &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST) == 0 else { continue }
            addresses.append((String(cString: entry.pointee.ifa_name), String(cString: host)))
        }
        let global = SCDynamicStoreCopyValue(nil, "State:/Network/Global/IPv4" as CFString) as? [String: Any]
        let primary = global?["PrimaryInterface"] as? String
        return choose(from: addresses, preferred: primary.map { [$0] } ?? [])
    }
}
