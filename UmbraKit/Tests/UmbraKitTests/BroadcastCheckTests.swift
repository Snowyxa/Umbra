import XCTest
@testable import UmbraKit

final class BroadcastCheckTests: XCTestCase {
    private let t0 = Date(timeIntervalSince1970: 1_766_000_000)

    /// A pretend band that remembers the setting.
    private final class Band {
        var sent: [(command: WhoopCommand, arguments: [UInt8])] = []
        var isReady = true
        func send(_ command: WhoopCommand, _ arguments: [UInt8]) -> UInt8? {
            guard isReady else { return nil }
            sent.append((command, arguments))
            return UInt8(sent.count)
        }
    }

    private func answer(_ band: Band, value: String = "", key: String = BroadcastCheck.key, result: UInt8 = 1) -> WhoopFrame {
        func field(_ text: String) -> [UInt8] { Array(text.utf8) + [UInt8](repeating: 0, count: 32 - text.utf8.count) }
        let command = band.sent.last!.command
        let body = command == .getDeviceConfigValue ? [1] + field(key) + field(value) : []
        return WhoopFrame(payload: [0x24, 0, command.rawValue, UInt8(band.sent.count), result] + body)
    }

    private func started(_ band: Band) -> BroadcastCheck {
        var check = BroadcastCheck()
        check.start(now: t0, send: band.send)
        return check
    }

    func testOffIsLeftAlone() {
        for value in ["0", "2"] {
            let band = Band()
            var check = started(band)
            check.receive(answer(band, value: value), now: t0, send: band.send)
            XCTAssertEqual(check.result, .off)
            XCTAssertEqual(band.sent.map(\.command), [.getDeviceConfigValue], "Nothing is written")
        }
    }

    func testLeftOnGoesOffAndIsCheckedAgain() {
        let band = Band()
        var check = started(band)
        check.receive(answer(band, value: "1"), now: t0, send: band.send)
        XCTAssertEqual(band.sent.last?.command, .setDeviceConfigValue)
        let arguments = band.sent.last!.arguments
        XCTAssertEqual(arguments.count, 65)
        XCTAssertEqual(arguments[0], 1)
        XCTAssertEqual(Array(arguments[1..<29]), Array("whoop_live_hr_in_adv_ind_pkt".utf8))
        XCTAssertEqual(Array(arguments[29..<33]), [0, 0, 0, 0])
        XCTAssertEqual(arguments[33], 0x30)
        XCTAssertTrue(arguments[34...].allSatisfy { $0 == 0 })
        check.receive(answer(band), now: t0, send: band.send)
        XCTAssertNil(check.result, "The band's \"done\" proves nothing")
        check.receive(answer(band, value: "0"), now: t0, send: band.send)
        XCTAssertEqual(check.result, .switchedOff)
    }

    func testBandThatIgnoresIt() {
        let band = Band()
        var check = started(band)
        check.receive(answer(band, value: "1"), now: t0, send: band.send)
        check.receive(answer(band), now: t0, send: band.send)
        check.receive(answer(band, value: "1"), now: t0, send: band.send)
        XCTAssertEqual(check.result, .stillOn)
        XCTAssertEqual(band.sent.count, 3, "Tried once, not forever")
    }

    func testNothingIsWrittenWithoutAClearAnswer() {
        let band = Band()
        let unclear: [WhoopFrame] = [
            { _ = started(band); return answer(band, value: "1", key: "enable_rfid") }(),
            answer(band, value: "1", result: 3),
            answer(band, value: ""),
            answer(band, value: "11"),
            WhoopFrame(payload: [0x24, 0, WhoopCommand.getDeviceConfigValue.rawValue, 1, 1, 0x31])
        ]
        for frame in unclear {
            let fresh = Band()
            var check = started(fresh)
            check.receive(frame, now: t0, send: fresh.send)
            XCTAssertEqual(check.result, .unknown)
            XCTAssertEqual(fresh.sent.count, 1)
        }
    }

    func testBusyAndOtherAnswersAreSkipped() {
        let band = Band()
        var check = started(band)
        check.receive(answer(band, value: "1", result: 2), now: t0, send: band.send)
        check.receive(WhoopFrame(payload: [0x24, 0, WhoopCommand.getDeviceConfigValue.rawValue, 99, 1]), now: t0, send: band.send)
        XCTAssertTrue(check.isRunning)
        XCTAssertEqual(band.sent.count, 1)
    }

    func testSilentBand() {
        let band = Band()
        var check = started(band)
        check.checkTimeout(now: t0.addingTimeInterval(4), send: band.send)
        XCTAssertTrue(check.isRunning)
        check.checkTimeout(now: t0.addingTimeInterval(6), send: band.send)
        XCTAssertEqual(check.result, .unknown)
        band.isReady = false
        XCTAssertEqual(started(band).result, .unknown)
    }

    func testYourOwnSwitchWins() {
        let band = Band()
        var check = started(band)
        check.cancel()
        check.receive(answer(band, value: "1"), now: t0, send: band.send)
        XCTAssertEqual(band.sent.count, 1)
    }
}
