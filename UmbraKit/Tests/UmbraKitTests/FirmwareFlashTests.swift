import XCTest
@testable import UmbraKit

/// Firmware flash state machine, tested without a band. A fake band records the commands it
/// receives and hands back whatever response the test tells it to.
final class FirmwareFlashTests: XCTestCase {
    private final class Band {
        var sent: [(command: WhoopCommand, arguments: [UInt8], sequence: UInt8)] = []
        var nextSequence: UInt8 = 1
        var ready = true

        var send: FirmwareFlash.Send {
            { [unowned self] command, arguments in
                guard self.ready else { return nil }
                let sequence = self.nextSequence
                self.nextSequence += 1
                self.sent.append((command, arguments, sequence))
                return sequence
            }
        }

        var last: (command: WhoopCommand, arguments: [UInt8], sequence: UInt8) { sent.last! }
    }

    private let t0 = Date(timeIntervalSince1970: 1_766_000_000)

    private func ok(_ command: WhoopCommand, sequence: UInt8) -> WhoopFrame {
        WhoopFrame(payload: [0x24, 0x01, command.rawValue, sequence, 1, 0, 0, 0])
    }

    private func rejected(_ command: WhoopCommand, sequence: UInt8) -> WhoopFrame {
        WhoopFrame(payload: [0x24, 0x01, command.rawValue, sequence, 0, 0, 0, 0])
    }

    private func image(_ count: Int) -> [UInt8] { (0..<count).map { UInt8($0 & 0xFF) } }

    // MARK: - Payload and helpers

    func testLoadDataPayloadLayout() {
        let payload = FirmwareFlash.loadDataPayload(offset: 0x0102_0304, data: [0xAA, 0xBB, 0xCC])
        // rev, offset LE (4), length, data…
        XCTAssertEqual(payload, [0x01, 0x04, 0x03, 0x02, 0x01, 0x03, 0xAA, 0xBB, 0xCC])
    }

    func testChunkCount() {
        XCTAssertEqual(FirmwareFlash.chunkCount(0), 0)
        XCTAssertEqual(FirmwareFlash.chunkCount(1), 1)
        XCTAssertEqual(FirmwareFlash.chunkCount(128), 1)
        XCTAssertEqual(FirmwareFlash.chunkCount(129), 2)
        XCTAssertEqual(FirmwareFlash.chunkCount(300), 3)
    }

    // MARK: - Pre-flight guards

    func testBlockerRules() {
        XCTAssertEqual(FirmwareFlash.blocker(imageBytes: 0, batteryPercent: 90, canFlash: true), .noImage)
        XCTAssertEqual(FirmwareFlash.blocker(imageBytes: FirmwareFlash.maxImageBytes + 1, batteryPercent: 90, canFlash: true), .imageTooLarge)
        XCTAssertEqual(FirmwareFlash.blocker(imageBytes: 100, batteryPercent: 90, canFlash: false), .bandNotReady)
        XCTAssertEqual(FirmwareFlash.blocker(imageBytes: 100, batteryPercent: 40, canFlash: true), .batteryTooLow(40))
        XCTAssertEqual(FirmwareFlash.blocker(imageBytes: 100, batteryPercent: nil, canFlash: true), .batteryTooLow(nil))
        XCTAssertEqual(FirmwareFlash.blocker(imageBytes: 100, batteryPercent: 50, canFlash: true), FirmwareFlash.Blocker.none)
    }

    func testStartBlockedByLowBatteryDoesNotSend() {
        let band = Band()
        var flash = FirmwareFlash()
        flash.start(image: image(256), batteryPercent: 20, canFlash: true, now: t0, send: band.send)
        XCTAssertTrue(band.sent.isEmpty)
        XCTAssertFalse(flash.isActive)
        guard case .rejected = flash.outcome else { return XCTFail("expected rejected") }
    }

    // MARK: - Happy path

    func testFullStageThenCommit() {
        let band = Band()
        var flash = FirmwareFlash()
        // 300 bytes -> blocks at 0 (128), 128 (128), 256 (44)
        flash.start(image: image(300), batteryPercent: 80, canFlash: true, now: t0, send: band.send)
        XCTAssertEqual(flash.outcome, .running)
        XCTAssertEqual(band.last.command, .firmwareStartLoad)
        XCTAssertEqual(band.last.arguments, [0x01])

        // startLoad ok -> first block
        flash.receive(ok(.firmwareStartLoad, sequence: band.last.sequence), now: t0, send: band.send)
        XCTAssertEqual(band.last.command, .firmwareLoadData)
        XCTAssertEqual(Array(band.last.arguments.prefix(6)), [0x01, 0, 0, 0, 0, 128]) // offset 0, len 128

        // block 0 ok -> block at 128
        flash.receive(ok(.firmwareLoadData, sequence: band.last.sequence), now: t0, send: band.send)
        XCTAssertEqual(Array(band.last.arguments.prefix(6)), [0x01, 128, 0, 0, 0, 128]) // offset 128, len 128
        XCTAssertEqual(flash.bytesSent, 128)

        // block 1 ok -> final block at 256, length 44
        flash.receive(ok(.firmwareLoadData, sequence: band.last.sequence), now: t0, send: band.send)
        XCTAssertEqual(Array(band.last.arguments.prefix(6)), [0x01, 0, 1, 0, 0, 44]) // offset 256 (0x100), len 44
        XCTAssertEqual(flash.bytesSent, 256)

        // final block ok -> verify
        flash.receive(ok(.firmwareLoadData, sequence: band.last.sequence), now: t0, send: band.send)
        XCTAssertEqual(band.last.command, .firmwareVerifyImage)
        XCTAssertEqual(flash.bytesSent, 300)
        XCTAssertEqual(flash.progress, 1, accuracy: 0.0001)

        // verify ok -> verified, waits for commit (no commit command sent yet)
        flash.receive(ok(.firmwareVerifyImage, sequence: band.last.sequence), now: t0, send: band.send)
        XCTAssertEqual(flash.outcome, .verified)
        XCTAssertEqual(band.last.command, .firmwareVerifyImage, "must not auto-commit")

        // explicit commit -> processImage sent
        flash.commit(now: t0, send: band.send)
        XCTAssertEqual(flash.outcome, .committing)
        XCTAssertEqual(band.last.command, .firmwareProcessImage)
        XCTAssertEqual(band.last.arguments, [0x01])

        // commit ok -> committed
        flash.receive(ok(.firmwareProcessImage, sequence: band.last.sequence), now: t0, send: band.send)
        XCTAssertEqual(flash.outcome, .committed)
        XCTAssertFalse(flash.isActive)
    }

    func testCommitIgnoredBeforeVerified() {
        let band = Band()
        var flash = FirmwareFlash()
        flash.start(image: image(64), batteryPercent: 80, canFlash: true, now: t0, send: band.send)
        let sentAfterStart = band.sent.count
        flash.commit(now: t0, send: band.send) // too early
        XCTAssertEqual(band.sent.count, sentAfterStart, "commit before verified sends nothing")
    }

    // MARK: - Failures

    func testBandRejectsABlock() {
        let band = Band()
        var flash = FirmwareFlash()
        flash.start(image: image(200), batteryPercent: 80, canFlash: true, now: t0, send: band.send)
        flash.receive(ok(.firmwareStartLoad, sequence: band.last.sequence), now: t0, send: band.send)
        // reject the first block
        flash.receive(rejected(.firmwareLoadData, sequence: band.last.sequence), now: t0, send: band.send)
        XCTAssertEqual(flash.failureOffset, 0)
        XCTAssertFalse(flash.isActive)
        guard case .rejected = flash.outcome else { return XCTFail("expected rejected") }
    }

    func testStartLoadRefused() {
        let band = Band()
        var flash = FirmwareFlash()
        flash.start(image: image(64), batteryPercent: 80, canFlash: true, now: t0, send: band.send)
        flash.receive(rejected(.firmwareStartLoad, sequence: band.last.sequence), now: t0, send: band.send)
        guard case .rejected = flash.outcome else { return XCTFail("expected rejected") }
    }

    func testCommitNoReplyBecomesUnknown() {
        let band = Band()
        var flash = FirmwareFlash()
        flash.start(image: image(64), batteryPercent: 80, canFlash: true, now: t0, send: band.send)
        flash.receive(ok(.firmwareStartLoad, sequence: band.last.sequence), now: t0, send: band.send)
        flash.receive(ok(.firmwareLoadData, sequence: band.last.sequence), now: t0, send: band.send)
        flash.receive(ok(.firmwareVerifyImage, sequence: band.last.sequence), now: t0, send: band.send)
        flash.commit(now: t0, send: band.send)
        // no response; time passes beyond the commit timeout
        flash.checkTimeout(now: t0.addingTimeInterval(FirmwareFlash.commitTimeout + 1))
        XCTAssertEqual(flash.outcome, .commitUnknown)
        flash.acknowledgeUnresolved()
        XCTAssertEqual(flash.outcome, .idle)
    }

    func testStagingTimeout() {
        let band = Band()
        var flash = FirmwareFlash()
        flash.start(image: image(64), batteryPercent: 80, canFlash: true, now: t0, send: band.send)
        // band never answers startLoad
        flash.checkTimeout(now: t0.addingTimeInterval(FirmwareFlash.replyTimeout + 1))
        guard case .rejected = flash.outcome else { return XCTFail("expected rejected") }
    }

    func testDisconnectDuringCommitIsUnknown() {
        let band = Band()
        var flash = FirmwareFlash()
        flash.start(image: image(64), batteryPercent: 80, canFlash: true, now: t0, send: band.send)
        flash.receive(ok(.firmwareStartLoad, sequence: band.last.sequence), now: t0, send: band.send)
        flash.receive(ok(.firmwareLoadData, sequence: band.last.sequence), now: t0, send: band.send)
        flash.receive(ok(.firmwareVerifyImage, sequence: band.last.sequence), now: t0, send: band.send)
        flash.commit(now: t0, send: band.send)
        flash.connectionLost()
        XCTAssertEqual(flash.outcome, .commitUnknown)
    }
}
