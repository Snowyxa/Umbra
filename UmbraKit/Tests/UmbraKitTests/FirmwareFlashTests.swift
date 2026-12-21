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
        reply(command, sequence: sequence, result: 0)
    }

    private func reply(_ command: WhoopCommand, sequence: UInt8, result: UInt8) -> WhoopFrame {
        WhoopFrame(payload: [0x24, 0x01, command.rawValue, sequence, result, 0, 0, 0])
    }

    /// Stages a one-block image and stops at `.verified`.
    private func verifiedFlash(_ band: Band) -> FirmwareFlash {
        var flash = FirmwareFlash()
        flash.start(image: image(64), batteryPercent: 80, canFlash: true, now: t0, send: band.send)
        flash.receive(ok(.firmwareStartLoad, sequence: band.last.sequence), now: t0, send: band.send)
        flash.receive(ok(.firmwareLoadData, sequence: band.last.sequence), now: t0, send: band.send)
        flash.receive(ok(.firmwareVerifyImage, sequence: band.last.sequence), now: t0, send: band.send)
        XCTAssertEqual(flash.outcome, .verified)
        return flash
    }

    private func image(_ count: Int) -> [UInt8] { (0..<count).map { UInt8($0 & 0xFF) } }

    // MARK: - Payload and helpers

    func testLoadDataPayloadLayout() {
        let payload = FirmwareFlash.loadDataPayload(offset: 0x0102_0304, data: [0xAA, 0xBB, 0xCC])
        // rev, offset LE (4), length, data… (3 + 9 = 12 bytes: already 4-byte aligned)
        XCTAssertEqual(payload, [0x01, 0x04, 0x03, 0x02, 0x01, 0x03, 0xAA, 0xBB, 0xCC])
    }

    func testFullBlockIsPaddedToFourBytes() {
        let data = image(128)
        let payload = FirmwareFlash.loadDataPayload(offset: 256, data: data)
        // [type][seq][cmd] + payload must be a multiple of 4; 3 + 134 = 137 -> 3 zero bytes added
        XCTAssertEqual((3 + payload.count) % 4, 0)
        XCTAssertEqual(payload.count, 137)
        XCTAssertEqual(payload[5], 128, "length byte is the real data length, not the padded one")
        XCTAssertEqual(Array(payload[6..<134]), data)
        XCTAssertEqual(Array(payload[134...]), [0, 0, 0])
    }

    func testEveryCommandOfAFlashIsAligned() {
        let band = Band()
        var flash = FirmwareFlash()
        flash.start(image: image(300), batteryPercent: 80, canFlash: true, now: t0, send: band.send)
        while flash.outcome == .running {
            flash.receive(ok(band.last.command, sequence: band.last.sequence), now: t0, send: band.send)
        }
        flash.commit(batteryPercent: 80, now: t0, send: band.send)
        for sent in band.sent {
            XCTAssertEqual((3 + sent.arguments.count) % 4, 0, "\(sent.command) not 4-byte aligned")
            XCTAssertTrue(FirmwareFlash.commands.contains(sent.command))
        }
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
        XCTAssertEqual(FirmwareFlash.blocker(imageBytes: 100, batteryPercent: 90, canFlash: true, unresolved: true), .installUnresolved)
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
        flash.commit(batteryPercent: 80, now: t0, send: band.send)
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
        flash.commit(batteryPercent: 80, now: t0, send: band.send) // too early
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
        flash.commit(batteryPercent: 80, now: t0, send: band.send)
        // no response; time passes beyond the commit timeout
        flash.checkTimeout(now: t0.addingTimeInterval(FirmwareFlash.commitTimeout + 1))
        XCTAssertEqual(flash.outcome, .commitUnknown)
        XCTAssertFalse(flash.isActive)
        XCTAssertEqual(band.sent.filter { $0.command == .firmwareProcessImage }.count, 1, "commit is never resent")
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
        flash.commit(batteryPercent: 80, now: t0, send: band.send)
        flash.connectionLost()
        XCTAssertEqual(flash.outcome, .commitUnknown)
    }

    // MARK: - Install guards

    func testCommitRefusedOnLowOrUnknownBattery() {
        for battery in [Double?.none, 30] {
            let band = Band()
            var flash = verifiedFlash(band)
            let before = band.sent.count
            flash.commit(batteryPercent: battery, now: t0, send: band.send)
            XCTAssertEqual(band.sent.count, before, "no install below 50% or without a fresh reading")
            guard case .rejected = flash.outcome else { return XCTFail("expected rejected") }
        }
    }

    func testCommitThatNeverWentOutIsRejectedNotUnknown() {
        let band = Band()
        var flash = verifiedFlash(band)
        band.ready = false
        flash.commit(batteryPercent: 80, now: t0, send: band.send)
        guard case .rejected = flash.outcome else { return XCTFail("nothing was sent, so nothing was installed") }
    }

    func testBandRefusingTheInstallIsRejected() {
        let band = Band()
        var flash = verifiedFlash(band)
        flash.commit(batteryPercent: 80, now: t0, send: band.send)
        flash.receive(rejected(.firmwareProcessImage, sequence: band.last.sequence), now: t0, send: band.send)
        guard case .rejected = flash.outcome else { return XCTFail("expected rejected") }
    }

    func testPendingDuringInstallKeepsWaiting() {
        let band = Band()
        var flash = verifiedFlash(band)
        flash.commit(batteryPercent: 80, now: t0, send: band.send)
        let seq = band.last.sequence
        flash.receive(reply(.firmwareProcessImage, sequence: seq, result: 2), now: t0, send: band.send)
        XCTAssertEqual(flash.outcome, .committing)
        flash.receive(ok(.firmwareProcessImage, sequence: seq), now: t0, send: band.send)
        XCTAssertEqual(flash.outcome, .committed)
    }

    // MARK: - Cancel

    func testCancelMidBlockWaitsForTheBandsAnswer() {
        let band = Band()
        var flash = FirmwareFlash()
        flash.start(image: image(300), batteryPercent: 80, canFlash: true, now: t0, send: band.send)
        flash.receive(ok(.firmwareStartLoad, sequence: band.last.sequence), now: t0, send: band.send)
        flash.cancel() // block 0 is in flight
        XCTAssertTrue(flash.isActive, "the link stays held until the block is answered")
        XCTAssertTrue(flash.isCancelling)
        let before = band.sent.count
        flash.receive(ok(.firmwareLoadData, sequence: band.last.sequence), now: t0, send: band.send)
        XCTAssertEqual(band.sent.count, before, "no further block after a cancel")
        XCTAssertFalse(flash.isActive)
        guard case .rejected = flash.outcome else { return XCTFail("expected rejected") }
    }

    func testCancelWithNoAnswerEndsAtTheTimeout() {
        let band = Band()
        var flash = FirmwareFlash()
        flash.start(image: image(64), batteryPercent: 80, canFlash: true, now: t0, send: band.send)
        flash.cancel()
        flash.checkTimeout(now: t0.addingTimeInterval(FirmwareFlash.replyTimeout + 1))
        XCTAssertFalse(flash.isActive)
    }

    func testCancelWhileVerifyInFlightNeverOffersInstall() {
        let band = Band()
        var flash = FirmwareFlash()
        flash.start(image: image(64), batteryPercent: 80, canFlash: true, now: t0, send: band.send)
        flash.receive(ok(.firmwareStartLoad, sequence: band.last.sequence), now: t0, send: band.send)
        flash.receive(ok(.firmwareLoadData, sequence: band.last.sequence), now: t0, send: band.send)
        flash.cancel()
        flash.receive(ok(.firmwareVerifyImage, sequence: band.last.sequence), now: t0, send: band.send)
        XCTAssertNotEqual(flash.outcome, .verified)
        XCTAssertFalse(flash.isActive)
    }

    func testCancelAtVerifiedStopsAtOnceWithoutInstalling() {
        let band = Band()
        var flash = verifiedFlash(band)
        flash.cancel()
        XCTAssertFalse(flash.isActive)
        XCTAssertFalse(band.sent.contains { $0.command == .firmwareProcessImage })
    }

    func testCancelDuringInstallIsIgnoredAndADropIsUnknown() {
        let band = Band()
        var flash = verifiedFlash(band)
        flash.commit(batteryPercent: 80, now: t0, send: band.send)
        flash.cancel()
        XCTAssertEqual(flash.outcome, .committing, "a cancel can't undo an install, so it must not claim 'rejected'")
        flash.connectionLost()
        XCTAssertEqual(flash.outcome, .commitUnknown)
    }

    // MARK: - Replies and write errors

    func testPendingOrUnsupportedDuringStagingStops() {
        for result: UInt8 in [2, 3] {
            let band = Band()
            var flash = FirmwareFlash()
            flash.start(image: image(64), batteryPercent: 80, canFlash: true, now: t0, send: band.send)
            flash.receive(reply(.firmwareStartLoad, sequence: band.last.sequence, result: result), now: t0, send: band.send)
            guard case .rejected = flash.outcome else { return XCTFail("result \(result) should stop staging") }
        }
    }

    func testRepliesToOtherCommandsOrSequencesAreIgnored() {
        let band = Band()
        var flash = FirmwareFlash()
        flash.start(image: image(64), batteryPercent: 80, canFlash: true, now: t0, send: band.send)
        let seq = band.last.sequence
        flash.receive(ok(.firmwareStartLoad, sequence: seq &+ 5), now: t0, send: band.send)
        flash.receive(ok(.getBatteryLevel, sequence: seq), now: t0, send: band.send)
        XCTAssertEqual(band.sent.count, 1, "nothing moves on a reply that isn't ours")
        // A sequence-0 reply is matched by opcode (only one command is ever in flight).
        flash.receive(ok(.firmwareStartLoad, sequence: 0), now: t0, send: band.send)
        XCTAssertEqual(band.last.command, .firmwareLoadData)
    }

    func testWriteErrorStopsStagingButNotTheInstall() {
        let band = Band()
        var staging = FirmwareFlash()
        staging.start(image: image(64), batteryPercent: 80, canFlash: true, now: t0, send: band.send)
        staging.writeFailed()
        guard case .rejected = staging.outcome else { return XCTFail("expected rejected") }

        var installing = verifiedFlash(Band())
        let band2 = Band()
        installing.commit(batteryPercent: 80, now: t0, send: band2.send)
        installing.writeFailed()
        XCTAssertEqual(installing.outcome, .committing, "the install result stays unknown, never 'rejected'")
    }
}
