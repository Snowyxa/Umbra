import Foundation

// Small helpers for reading and writing little-endian numbers in byte arrays.
// Every multi-byte number the band sends is little-endian (lowest byte first).

public extension Array where Element == UInt8 {
    /// Builds bytes from a hex string such as "aa 01 0c". Spaces are ignored.
    init?(hex: String) {
        let digits = [Character](hex.filter { !$0.isWhitespace })
        guard digits.count % 2 == 0 else { return nil }
        var bytes: [UInt8] = []
        bytes.reserveCapacity(digits.count / 2)
        var index = 0
        while index < digits.count {
            guard let byte = UInt8(String(digits[index...index + 1]), radix: 16) else { return nil }
            bytes.append(byte)
            index += 2
        }
        self = bytes
    }

    /// Lower-case hex with a space between bytes, e.g. "aa 01 0c".
    var hexString: String {
        // Runs for every packet in the log, so without a small string per byte.
        let alphabet = [UInt8]("0123456789abcdef".utf8)
        var text: [UInt8] = []
        text.reserveCapacity(count * 3)
        for byte in self {
            if !text.isEmpty { text.append(0x20) }
            text.append(alphabet[Int(byte >> 4)])
            text.append(alphabet[Int(byte & 0x0F)])
        }
        return String(decoding: text, as: UTF8.self)
    }
}

extension Array where Element == UInt8 {
    func uint16LE(at offset: Int) -> UInt16? {
        guard offset >= 0, offset + 2 <= count else { return nil }
        return UInt16(self[offset]) | (UInt16(self[offset + 1]) << 8)
    }

    func uint32LE(at offset: Int) -> UInt32? {
        guard offset >= 0, offset + 4 <= count else { return nil }
        var value: UInt32 = 0
        for shift in 0..<4 {
            value |= UInt32(self[offset + shift]) << UInt32(8 * shift)
        }
        return value
    }

    func int16LE(at offset: Int) -> Int16? {
        uint16LE(at: offset).map { Int16(bitPattern: $0) }
    }

    func float32LE(at offset: Int) -> Float? {
        uint32LE(at: offset).map { Float(bitPattern: $0) }
    }
}

enum LittleEndian {
    static func bytes(_ value: UInt16) -> [UInt8] {
        [UInt8(value & 0xFF), UInt8(value >> 8)]
    }

    static func bytes(_ value: UInt32) -> [UInt8] {
        (0..<4).map { UInt8((value >> UInt32(8 * $0)) & 0xFF) }
    }
}
