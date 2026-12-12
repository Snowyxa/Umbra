import XCTest
@testable import UmbraKit

final class BytesTests: XCTestCase {
    func testHexRoundTrip() {
        let bytes = [UInt8](hex: "aa 01 0C ff")
        XCTAssertEqual(bytes, [0xAA, 0x01, 0x0C, 0xFF])
        XCTAssertEqual(bytes?.hexString, "aa 01 0c ff")
    }

    func testHexRejectsBadInput() {
        XCTAssertNil([UInt8](hex: "abc"))
        XCTAssertNil([UInt8](hex: "zz"))
        XCTAssertEqual([UInt8](hex: ""), [])
    }

    func testLittleEndianReads() {
        let bytes: [UInt8] = [0x34, 0x12, 0x78, 0x56, 0x34, 0x12]
        XCTAssertEqual(bytes.uint16LE(at: 0), 0x1234)
        XCTAssertEqual(bytes.uint32LE(at: 2), 0x1234_5678)
        XCTAssertNil(bytes.uint16LE(at: 5))
        XCTAssertNil(bytes.uint32LE(at: 3))
        XCTAssertNil(bytes.uint16LE(at: -1))
        XCTAssertEqual([UInt8]([0xFF, 0xFF]).int16LE(at: 0), -1)
        XCTAssertEqual([UInt8]([0x00, 0x00, 0x80, 0x3F]).float32LE(at: 0), 1.0)
    }

    func testLittleEndianWrites() {
        XCTAssertEqual(LittleEndian.bytes(UInt16(0x1234)), [0x34, 0x12])
        XCTAssertEqual(LittleEndian.bytes(UInt32(0x1234_5678)), [0x78, 0x56, 0x34, 0x12])
    }
}
