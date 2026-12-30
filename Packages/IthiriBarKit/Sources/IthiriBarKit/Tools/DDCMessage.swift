// Adapted from MonitorControl, MIT, © MonitorControl contributors
import Foundation

public enum DDCMessage {
    public static func read() -> [UInt8] { packet([0x10]) }
    public static func write(_ value: UInt16) -> [UInt8] { packet([0x10, UInt8(value >> 8), UInt8(value & 0xff)]) }
    private static func packet(_ data: [UInt8]) -> [UInt8] {
        var bytes = [UInt8(0x80 | (data.count + 1)), UInt8(data.count)] + data
        bytes.append(bytes.reduce(data.count == 1 ? 0x6e : 0x3f, ^))
        return bytes
    }
    public static func parse(_ bytes: [UInt8]) -> (current: UInt16, maximum: UInt16)? {
        guard bytes.count == 11, bytes.reduce(UInt8(0x50), ^) == 0,
              bytes[1] == 0x88, bytes[2] == 0x02, bytes[3] == 0, bytes[4] == 0x10 else { return nil }
        let maximum = UInt16(bytes[6]) << 8 | UInt16(bytes[7])
        let current = UInt16(bytes[8]) << 8 | UInt16(bytes[9])
        guard maximum > 0, current <= maximum else { return nil }
        return (current, maximum)
    }
}
