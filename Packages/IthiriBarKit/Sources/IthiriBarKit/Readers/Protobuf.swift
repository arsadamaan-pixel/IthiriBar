import Foundation

/// The least of protobuf that reading a counter takes: the numbers, texts and nested
/// messages of one message, by field. Nil for bytes that are not one.
struct Protobuf {
    private var numbers: [Int: Int] = [:]
    private var messages: [Int: [Data]] = [:]

    init?(_ data: Data) {
        var bytes = data[...]
        func varint() -> UInt64? {
            var value: UInt64 = 0
            for shift in stride(from: UInt64(0), to: 64, by: 7) {
                guard let byte = bytes.popFirst() else { return nil }
                value |= UInt64(byte & 0x7F) << shift
                if byte < 0x80 { return value }
            }
            return nil
        }
        while !bytes.isEmpty {
            guard let key = varint(), let field = Int(exactly: key >> 3), field > 0 else { return nil }
            switch key & 7 {
            case 0:
                guard let value = varint() else { return nil }
                numbers[field] = Int(exactly: value)
            case 1, 5:
                let size = key & 7 == 1 ? 8 : 4
                guard bytes.count >= size else { return nil }
                bytes = bytes.dropFirst(size)
            case 2:
                guard let length = varint().flatMap({ Int(exactly: $0) }), length <= bytes.count else { return nil }
                messages[field, default: []].append(Data(bytes.prefix(length)))
                bytes = bytes.dropFirst(length)
            default: return nil
            }
        }
    }

    func number(_ field: Int) -> Int? { numbers[field] }
    func text(_ field: Int) -> String? { messages[field]?.last.flatMap { String(data: $0, encoding: .utf8) } }
    func message(_ field: Int) -> Protobuf? { messages[field]?.last.flatMap(Protobuf.init) }
    func all(_ field: Int) -> [Protobuf] { (messages[field] ?? []).compactMap(Protobuf.init) }
}
