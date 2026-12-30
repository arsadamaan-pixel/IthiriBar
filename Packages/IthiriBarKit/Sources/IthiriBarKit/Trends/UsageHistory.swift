import Foundation
import Darwin

/// The highest percentage read of each limit on each day, for 30 days. It holds nothing else.
public struct UsageHistory: Codable, Equatable, Sendable {
    private struct Entry: Codable, Equatable, Sendable { let id: String; let day: Date; var percent: Double }
    private var entries: [Entry] = []
    public init() {}
    public var since: Date? { entries.map(\.day).min() }
    public mutating func record(_ limits: [UsageLimit], now: Date, calendar: Calendar) {
        let today = calendar.startOfDay(for: now)
        guard let oldest = calendar.date(byAdding: .day, value: -29, to: today) else { return }
        entries.removeAll { $0.day < oldest || $0.day > today }
        for limit in limits where !limit.hasRolledOver(by: now) && limit.percentUsed.isFinite {
            if let index = entries.firstIndex(where: { $0.id == limit.id && calendar.isDate($0.day, inSameDayAs: today) }) {
                entries[index].percent = max(entries[index].percent, limit.percentUsed)
            } else { entries.append(Entry(id: limit.id, day: today, percent: limit.percentUsed)) }
        }
    }
    public func days(_ count: Int, of limitID: String, now: Date, calendar: Calendar) -> [(day: Date, percent: Double?)] {
        guard count > 0 else { return [] }
        let today = calendar.startOfDay(for: now)
        return (0..<count).reversed().compactMap { offset in
            guard let day = calendar.date(byAdding: .day, value: -offset, to: today) else { return nil }
            return (day, entries.first { $0.id == limitID && calendar.isDate($0.day, inSameDayAs: day) }?.percent)
        }
    }
    public static func read(from url: URL) -> UsageHistory {
        guard let data = try? Data(contentsOf: url), let history = try? JSONDecoder().decode(Self.self, from: data) else { return Self() }
        return history
    }
    public func write(to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let data = try JSONEncoder().encode(self)
        let temporary = url.deletingLastPathComponent().appendingPathComponent(".history-" + UUID().uuidString)
        let fd = open(temporary.path, O_WRONLY | O_CREAT | O_EXCL, 0o600)
        guard fd >= 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        defer { unlink(temporary.path) }
        let file = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        try file.write(contentsOf: data)
        try file.close()
        guard rename(temporary.path, url.path) == 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
    }
}
