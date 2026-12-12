import XCTest
@testable import UmbraKit

final class ChecksumTests: XCTestCase {
    func testCRC16ModbusStandardCheckValue() {
        XCTAssertEqual(Checksum.crc16Modbus(Array("123456789".utf8)), 0x4B37)
    }

    func testCRC32StandardCheckValue() {
        XCTAssertEqual(Checksum.crc32(Array("123456789".utf8)), 0xCBF4_3926)
    }

    func testCRCsOfEmptyInput() {
        XCTAssertEqual(Checksum.crc16Modbus([UInt8]()), 0xFFFF)
        XCTAssertEqual(Checksum.crc32([UInt8]()), 0)
    }

    func testHeaderChecksumFromRealCapture() {
        // Header of a TOGGLE_IMU_MODE frame captured from a real strap.
        XCTAssertEqual(Checksum.crc16Modbus([0xAA, 0x01, 0x0C, 0x00, 0x00, 0x01]), 0x41E7)
    }

    func testPayloadChecksumFromRealCapture() {
        XCTAssertEqual(Checksum.crc32([0x23, 0xF1, 0x6A, 0x01, 0x01, 0x00, 0x00, 0x00]), 0xFC61_E958)
    }
}
