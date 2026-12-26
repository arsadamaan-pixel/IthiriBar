import Foundation

/// Decodes to nil instead of failing the whole container when one element is malformed.
struct FailableDecodable<T: Decodable>: Decodable {
    let value: T?
    init(from decoder: Decoder) throws {
        value = try? T(from: decoder)
    }
}

/// A number an agent may write either way round: `0` or `"0"`. Codex writes its credit
/// balance as a string; the shape is not ours to insist on.
struct Flexible<T>: Decodable where T: Decodable & LosslessStringConvertible {
    let value: T?
    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let number = try? container.decode(T.self) { value = number; return }
        value = (try? container.decode(String.self)).flatMap(T.init)
    }
}

enum FileTail {
    /// The last `bytes` of a file as text. Only the tail is read - a session file runs to
    /// megabytes and everything before the end is history.
    static func read(_ url: URL, bytes: UInt64 = 512 * 1024) -> String? {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }
        let size = (try? handle.seekToEnd()) ?? 0
        let truncated = size > bytes
        try? handle.seek(toOffset: truncated ? size - bytes : 0)
        guard var data = try? handle.readToEnd() else { return nil }
        // The window almost certainly cut the first line in half, and maybe a letter with it:
        // that line goes before the bytes are read as text.
        if truncated, let newline = data.firstIndex(of: UInt8(ascii: "\n")) { data = data[(newline + 1)...] }
        return String(decoding: data, as: UTF8.self)
    }

    static func modificationDate(of url: URL) -> Date? {
        (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
    }
}

/// Whether a file has changed, without reading it.
struct FileStamp: Equatable {
    let size: Int
    let modified: Date

    init?(_ url: URL) {
        // Asked of the path, not the URL: a URL remembers its first answer.
        guard let facts = try? FileManager.default.attributesOfItem(atPath: url.path) else { return nil }
        size = (facts[.size] as? NSNumber)?.intValue ?? 0
        modified = facts[.modificationDate] as? Date ?? .distantPast
    }
}

enum ISODate {
    static func parse(_ string: String?) -> Date? {
        guard let string else { return nil }
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = formatter.date(from: string) { return date }
        formatter.formatOptions = [.withInternetDateTime]
        return formatter.date(from: string)
    }
}

enum Prose {
    /// A message as one line of plain prose: the agents write Markdown, and `**this**` in a
    /// menu bar row is noise, not emphasis.
    static func oneLine(_ text: String, limit: Int = 140) -> String {
        var flat = text
        for (pattern, replacement) in markdown {
            flat = flat.replacingOccurrences(of: pattern, with: replacement, options: .regularExpression)
        }
        flat = flat.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return flat.count > limit ? String(flat.prefix(limit)) : flat
    }

    /// Stripped in this order: fenced code, then links, then the emphasis and list marks.
    private static let markdown: [(String, String)] = [
        ("```[\\s\\S]*?```", " "),                   // fenced code
        ("`([^`]*)`", "$1"),                          // inline code
        ("!?\\[([^\\]]*)\\]\\([^)]*\\)", "$1"),      // links and images
        ("(?m)^\\s*#{1,6}\\s*", ""),                  // headings
        ("(?m)^\\s*>\\s*", ""),                       // quotes
        ("(?m)^\\s*[-*+]\\s+", ""),                   // bullets
        ("\\*\\*([^*]*)\\*\\*", "$1"),                // bold
        ("__([^_]*)__", "$1"),
        ("(?<![*\\w])\\*([^*]+)\\*(?![*\\w])", "$1"), // italics
        ("~~([^~]*)~~", "$1"),
    ]

    /// "claude-opus-5" -> "Opus 5"; anything unexpected is left as it is.
    static func modelName(_ raw: String) -> String {
        let parts = raw.replacingOccurrences(of: "claude-", with: "").split(separator: "-")
        guard let family = parts.first else { return raw }
        // Version parts are one or two digits; a trailing date stamp ("20251001") is not a version.
        let numbers = parts.dropFirst().prefix { $0.count <= 2 && $0.allSatisfy(\.isNumber) }
        let version = numbers.joined(separator: ".")
        return version.isEmpty ? family.capitalized : "\(family.capitalized) \(version)"
    }
}
