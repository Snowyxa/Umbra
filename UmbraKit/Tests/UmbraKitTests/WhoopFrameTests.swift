import XCTest
@testable import UmbraKit

final class WhoopFrameTests: XCTestCase {
    /// A complete TOGGLE_IMU_MODE frame captured from a real strap (Dofek protocol notes).
    let captured = [UInt8](hex: "aa 01 0c 00 00 01 e7 41 23 f1 6a 01 01 00 00 00 58 e9 61 fc")!

    func testCommandMatchesRealCaptureByteForByte() {
        let frame = WhoopFrame.command(.toggleIMUMode, sequence: 0xF1)
        XCTAssertEqual(frame.encoded(), captured)
    }

    func testCommandWithCustomArguments() {
        XCTAssertEqual(
            WhoopFrame.command(.getBatteryLevel, sequence: 0x01, arguments: []).encoded().hexString,
            "aa 01 07 00 00 01 e5 65 23 01 1a 90 e9 33 21"
        )
        XCTAssertEqual(
            WhoopFrame.command(.toggleRealtimeHR, sequence: 0x02, arguments: [0x01]).encoded().hexString,
            "aa 01 08 00 00 01 e6 71 23 02 03 01 f7 68 6d cc"
        )
    }

    func testDecodeRealCapture() throws {
        let frame = try WhoopFrame.decode(captured)
        XCTAssertEqual(frame.packetType, .command)
        XCTAssertEqual(frame.recordType, 0xF1)
        XCTAssertEqual(frame.payload, [0x23, 0xF1, 0x6A, 0x01, 0x01, 0x00, 0x00, 0x00])
        XCTAssertEqual(frame.role1, 0x00)
        XCTAssertEqual(frame.role2, 0x01)
    }

    func testRoundTripKeepsRoles() throws {
        let original = WhoopFrame(payload: [0x28, 0x02, 0x10, 0x20], role1: 0x01, role2: 0x00)
        XCTAssertEqual(try WhoopFrame.decode(original.encoded()), original)
    }

    func testDecodeRejectsShortInput() {
        XCTAssertThrowsError(try WhoopFrame.decode([0xAA, 0x01])) { error in
            XCTAssertEqual(error as? WhoopFrameError, .tooShort)
        }
    }

    func testDecodeRejectsBadStartByte() {
        var bytes = captured
        bytes[0] = 0xAB
        XCTAssertThrowsError(try WhoopFrame.decode(bytes)) { error in
            XCTAssertEqual(error as? WhoopFrameError, .badStartByte(0xAB))
        }
    }

    func testDecodeRejectsUnknownVersion() {
        var bytes = captured
        bytes[1] = 0x02
        XCTAssertThrowsError(try WhoopFrame.decode(bytes)) { error in
            XCTAssertEqual(error as? WhoopFrameError, .unsupportedVersion(0x02))
        }
    }

    func testDecodeRejectsBrokenHeaderSeal() {
        var bytes = captured
        bytes[6] ^= 0xFF
        XCTAssertThrowsError(try WhoopFrame.decode(bytes)) { error in
            guard case .badHeaderChecksum = error as? WhoopFrameError else {
                return XCTFail("Expected badHeaderChecksum, got \(error)")
            }
        }
    }

    func testDecodeRejectsBrokenPayloadSeal() {
        var bytes = captured
        bytes[10] ^= 0x01
        XCTAssertThrowsError(try WhoopFrame.decode(bytes)) { error in
            guard case .badPayloadChecksum = error as? WhoopFrameError else {
                return XCTFail("Expected badPayloadChecksum, got \(error)")
            }
        }
    }

    func testDecodeRejectsMissingBytes() {
        let bytes = Array(captured.dropLast())
        XCTAssertThrowsError(try WhoopFrame.decode(bytes)) { error in
            XCTAssertEqual(error as? WhoopFrameError, .lengthMismatch(declared: 12, available: 11))
        }
    }

    func testEveryCommandEncodesAndDecodes() throws {
        for (index, command) in WhoopCommand.allCases.enumerated() {
            let frame = WhoopFrame.command(command, sequence: UInt8(index + 1))
            let decoded = try WhoopFrame.decode(frame.encoded())
            XCTAssertEqual(decoded.payload[2], command.rawValue)
        }
    }

    func testUUIDsShareTheWhoop5Base() {
        let suffix = "-CCE1-4033-93CE-002D5875F58A"
        for uuid in [WhoopUUID.whoop5Service, WhoopUUID.commandToStrap, WhoopUUID.commandFromStrap,
                     WhoopUUID.eventsFromStrap, WhoopUUID.dataFromStrap, WhoopUUID.memfault] {
            XCTAssertTrue(uuid.hasSuffix(suffix), uuid)
            XCTAssertTrue(uuid.hasPrefix("FD4B000"), uuid)
        }
    }
}

final class FrameAssemblerTests: XCTestCase {
    let first = WhoopFrame.command(.getBatteryLevel, sequence: 1).encoded()
    let second = WhoopFrame(payload: [0x28, 0x02, 0x00, 0x00]).encoded()

    func testWholeFrameInOneChunk() {
        var assembler = FrameAssembler()
        XCTAssertEqual(assembler.feed(first).count, 1)
        XCTAssertEqual(assembler.bufferedByteCount, 0)
    }

    func testFrameSplitAcrossManyChunks() {
        var assembler = FrameAssembler()
        var frames: [WhoopFrame] = []
        for byte in first {
            frames += assembler.feed([byte])
        }
        XCTAssertEqual(frames.count, 1)
        XCTAssertEqual(frames.first?.payload[2], WhoopCommand.getBatteryLevel.rawValue)
    }

    func testTwoFramesInOneChunk() {
        var assembler = FrameAssembler()
        let frames = assembler.feed(first + second)
        XCTAssertEqual(frames.map(\.packetType), [.command, .realtimeData])
    }

    func testSkipsGarbageBeforeAFrame() {
        var assembler = FrameAssembler()
        let frames = assembler.feed([0x00, 0x13, 0xAA, 0x37] + first)
        XCTAssertEqual(frames.count, 1)
        XCTAssertEqual(assembler.discardedByteCount, 4)
    }

    func testSkipsACorruptedFrameAndKeepsTheNextOne() {
        var corrupted = first
        corrupted[corrupted.count - 1] ^= 0xFF
        var assembler = FrameAssembler()
        let frames = assembler.feed(corrupted + second)
        XCTAssertEqual(frames.count, 1)
        XCTAssertEqual(frames.first?.packetType, .realtimeData)
    }

    func testWaitsForTheRestOfAFrame() {
        var assembler = FrameAssembler()
        XCTAssertTrue(assembler.feed(Array(first.prefix(10))).isEmpty)
        XCTAssertEqual(assembler.bufferedByteCount, 10)
        XCTAssertEqual(assembler.feed(Array(first.dropFirst(10))).count, 1)
    }

    func testResetClearsTheBuffer() {
        var assembler = FrameAssembler()
        _ = assembler.feed(Array(first.prefix(5)))
        assembler.reset()
        XCTAssertEqual(assembler.bufferedByteCount, 0)
    }
}
