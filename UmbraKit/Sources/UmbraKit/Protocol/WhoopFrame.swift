/// One message to or from the band.
///
/// Layout (WHOOP 5.0 / "Maverick"):
///
///     [AA][01][len lo][len hi][role1][role2][crc16 lo][crc16 hi] payload… [crc32 ×4]
///
/// `len` counts the payload plus the 4-byte CRC32 trailer.
/// `payload` in this struct never includes the CRC32 trailer.
public struct WhoopFrame: Equatable, Sendable {
    public static let startOfFrame: UInt8 = 0xAA
    public static let formatVersion: UInt8 = 0x01
    public static let headerLength = 8
    public static let trailerLength = 4
    public static let maximumPayloadLength = 8192
    /// Arguments the official app sends with simple commands.
    public static let defaultCommandArguments: [UInt8] = [0x01, 0x01, 0x00, 0x00, 0x00]

    public var role1: UInt8
    public var role2: UInt8
    public var payload: [UInt8]

    public init(payload: [UInt8], role1: UInt8 = 0x00, role2: UInt8 = 0x01) {
        self.payload = payload
        self.role1 = role1
        self.role2 = role2
    }

    public var packetTypeByte: UInt8? { payload.first }
    public var packetType: WhoopPacketType? { packetTypeByte.flatMap(WhoopPacketType.init(rawValue:)) }
    public var recordType: UInt8? { payload.count > 1 ? payload[1] : nil }

    /// A command frame: `[0x23][sequence][command][arguments…]`.
    public static func command(
        _ command: WhoopCommand,
        sequence: UInt8,
        arguments: [UInt8] = WhoopFrame.defaultCommandArguments
    ) -> WhoopFrame {
        WhoopFrame(payload: [WhoopPacketType.command.rawValue, sequence, command.rawValue] + arguments)
    }

    /// Pads command arguments with zeros so `[type][seq][cmd] + arguments` is a multiple of 4 bytes.
    /// The band expects 4-byte aligned commands (its CRC is taken over the padded form).
    public static func padded(_ arguments: [UInt8]) -> [UInt8] {
        let padding = (4 - (3 + arguments.count) % 4) % 4
        return arguments + [UInt8](repeating: 0, count: padding)
    }

    /// The bytes to write to the band.
    public func encoded() -> [UInt8] {
        let length = UInt16(payload.count + WhoopFrame.trailerLength)
        var bytes: [UInt8] = [WhoopFrame.startOfFrame, WhoopFrame.formatVersion] + LittleEndian.bytes(length) + [role1, role2]
        bytes += LittleEndian.bytes(Checksum.crc16Modbus(bytes))
        bytes += payload
        bytes += LittleEndian.bytes(Checksum.crc32(payload))
        return bytes
    }

    /// Reads exactly one complete frame. Throws when any part is wrong.
    public static func decode(_ bytes: [UInt8]) throws -> WhoopFrame {
        guard bytes.count >= headerLength + trailerLength + 1 else { throw WhoopFrameError.tooShort }
        guard bytes[0] == startOfFrame else { throw WhoopFrameError.badStartByte(bytes[0]) }
        guard bytes[1] == formatVersion else { throw WhoopFrameError.unsupportedVersion(bytes[1]) }

        let expectedHeaderCRC = Checksum.crc16Modbus(bytes[0..<6])
        let headerCRC = bytes.uint16LE(at: 6) ?? 0
        guard expectedHeaderCRC == headerCRC else {
            throw WhoopFrameError.badHeaderChecksum(expected: expectedHeaderCRC, found: headerCRC)
        }

        let declaredLength = Int(bytes.uint16LE(at: 2) ?? 0)
        guard declaredLength > trailerLength, declaredLength <= maximumPayloadLength + trailerLength else {
            throw WhoopFrameError.invalidLength(declaredLength)
        }
        guard bytes.count == headerLength + declaredLength else {
            throw WhoopFrameError.lengthMismatch(declared: declaredLength, available: bytes.count - headerLength)
        }

        let payloadEnd = bytes.count - trailerLength
        let payload = Array(bytes[headerLength..<payloadEnd])
        let expectedPayloadCRC = Checksum.crc32(payload)
        let payloadCRC = bytes.uint32LE(at: payloadEnd) ?? 0
        guard expectedPayloadCRC == payloadCRC else {
            throw WhoopFrameError.badPayloadChecksum(expected: expectedPayloadCRC, found: payloadCRC)
        }
        return WhoopFrame(payload: payload, role1: bytes[4], role2: bytes[5])
    }
}

public enum WhoopFrameError: Error, Equatable, Sendable {
    case tooShort
    case badStartByte(UInt8)
    case unsupportedVersion(UInt8)
    case badHeaderChecksum(expected: UInt16, found: UInt16)
    case invalidLength(Int)
    case lengthMismatch(declared: Int, available: Int)
    case badPayloadChecksum(expected: UInt32, found: UInt32)
}

/// Bluetooth delivers data in small pieces. The assembler glues the pieces
/// back into whole frames and skips any garbage between them.
public struct FrameAssembler: Sendable {
    private var buffer: [UInt8] = []
    public private(set) var discardedByteCount = 0

    public init() {}

    public var bufferedByteCount: Int { buffer.count }

    public mutating func feed(_ chunk: [UInt8]) -> [WhoopFrame] {
        buffer += chunk
        var frames: [WhoopFrame] = []

        while true {
            guard let start = buffer.firstIndex(of: WhoopFrame.startOfFrame) else {
                discard(buffer.count)
                break
            }
            if start > 0 { discard(start) }
            guard buffer.count >= WhoopFrame.headerLength else { break }

            let headerIsValid = buffer[1] == WhoopFrame.formatVersion
                && Checksum.crc16Modbus(buffer[0..<6]) == (buffer.uint16LE(at: 6) ?? 0)
            let length = Int(buffer.uint16LE(at: 2) ?? 0)
            guard headerIsValid,
                  length > WhoopFrame.trailerLength,
                  length <= WhoopFrame.maximumPayloadLength + WhoopFrame.trailerLength else {
                discard(1)
                continue
            }

            let total = WhoopFrame.headerLength + length
            guard buffer.count >= total else { break }

            if let frame = try? WhoopFrame.decode(Array(buffer[0..<total])) {
                frames.append(frame)
                buffer.removeFirst(total)
            } else {
                discard(1)
            }
        }
        return frames
    }

    public mutating func reset() {
        buffer.removeAll()
    }

    private mutating func discard(_ count: Int) {
        guard count > 0 else { return }
        buffer.removeFirst(count)
        discardedByteCount += count
    }
}
