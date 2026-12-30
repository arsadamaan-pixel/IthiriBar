import Foundation

public enum GoogleAddress {
    public static func isGoogle(_ url: URL) -> Bool {
        guard url.scheme?.lowercased() == "https", let host = url.host()?.lowercased() else { return false }
        return host == "google.com" || host.hasSuffix(".google.com") || host == "accounts.youtube.com"
            || host.wholeMatch(of: /accounts\.google\.(?:[a-z]{2}|com?\.[a-z]{2})/) != nil
    }
}
