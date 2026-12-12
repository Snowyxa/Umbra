import XCTest
@testable import UmbraKit

final class PacketTests: XCTestCase {
    // MARK: Command responses

    func testCommandResponse() {
        let frame = WhoopFrame(payload: [0x24, 0x00, 0x43, 0x05, 0x00, 0x04, 0x01, 0x09])
        let response = CommandResponse(frame: frame)
        XCTAssertEqual(response?.command, 0x43)
        XCTAssertEqual(response?.originSequence, 0x05)
        XCTAssertEqual(response?.result, 0x00)
        XCTAssertEqual(response?.body, [0x04, 0x01, 0x09])
    }

    func testCommandResponseIgnoresOtherPackets() {
        XCTAssertNil(CommandResponse(frame: WhoopFrame(payload: [0x30, 0, 0, 0, 0, 0])))
        XCTAssertNil(CommandResponse(frame: WhoopFrame(payload: [0x24, 0, 0])))
    }

    // MARK: Battery

    private func batteryLevelEvent(tenths: UInt16, charging: Bool) -> WhoopFrame {
        var payload = [UInt8](repeating: 0, count: 24)
        payload[0] = 0x30
        payload[2] = 3
        payload[10] = 12
        payload[13] = UInt8(tenths & 0xFF)
        payload[14] = UInt8(tenths >> 8)
        payload[22] = charging ? 1 : 0
        return WhoopFrame(payload: payload)
    }

    func testBatteryLevelEvent() {
        let update = BatteryDecoder.decode(batteryLevelEvent(tenths: 734, charging: true))
        XCTAssertEqual(update, BatteryUpdate(percentage: 73.4, isCharging: true))
    }

    func testBatteryLevelEventNotCharging() {
        XCTAssertEqual(BatteryDecoder.decode(batteryLevelEvent(tenths: 1000, charging: false)), BatteryUpdate(percentage: 100, isCharging: false))
    }

    func testBatteryRejectsImpossibleLevel() {
        XCTAssertNil(BatteryDecoder.decode(batteryLevelEvent(tenths: 1001, charging: false)))
    }

    func testChargerEvents() {
        var on = [UInt8](repeating: 0, count: 12)
        on[0] = 0x30
        on[2] = 7
        XCTAssertEqual(BatteryDecoder.decode(WhoopFrame(payload: on)), BatteryUpdate(isCharging: true))
        var off = on
        off[2] = 8
        XCTAssertEqual(BatteryDecoder.decode(WhoopFrame(payload: off)), BatteryUpdate(isCharging: false))
    }

    func testBatteryRejectsWrongLengthField() {
        var payload = batteryLevelEvent(tenths: 500, charging: false).payload
        payload[10] = 11
        XCTAssertNil(BatteryDecoder.decode(WhoopFrame(payload: payload)))
    }

    func testBatteryIgnoresOtherEvents() {
        var payload = batteryLevelEvent(tenths: 500, charging: false).payload
        payload[2] = 14
        XCTAssertNil(BatteryDecoder.decode(WhoopFrame(payload: payload)))
        payload[0] = 0x24
        XCTAssertNil(BatteryDecoder.decode(WhoopFrame(payload: payload)))
    }

    func testStandardBatteryLevel() {
        XCTAssertEqual(BatteryDecoder.decodeStandardLevel([87]), 87)
        XCTAssertNil(BatteryDecoder.decodeStandardLevel([101]))
        XCTAssertNil(BatteryDecoder.decodeStandardLevel([]))
        XCTAssertNil(BatteryDecoder.decodeStandardLevel([50, 1]))
    }

    func testBandStatusMergesBatteryUpdates() {
        let status = BandStatus(connection: .connected, batteryPercent: 50, isCharging: false)
        let charging = status.applying(BatteryUpdate(isCharging: true))
        XCTAssertEqual(charging.batteryPercent, 50)
        XCTAssertTrue(charging.isCharging)
        let level = charging.applying(BatteryUpdate(percentage: 62))
        XCTAssertEqual(level.batteryPercent, 62)
        XCTAssertTrue(level.isCharging)
    }

    // MARK: Heart samples

    func testCompactRealtimePacket() {
        var payload = [UInt8](repeating: 0, count: 20)
        payload[0] = 0x28
        payload[1] = 0x02
        payload[8] = 61
        payload[9] = 1
        payload[10] = 0xD4
        payload[11] = 0x03
        let sample = HeartSampleDecoder.decode(WhoopFrame(payload: payload))
        XCTAssertEqual(sample, HeartSample(heartRate: 61, rrIntervalsMs: [980]))
        XCTAssertEqual(sample?.hasReading, true)
    }

    func testCompactRealtimeWithoutBeatGaps() {
        var payload = [UInt8](repeating: 0, count: 20)
        payload[0] = 0x28
        payload[8] = 64
        payload[10] = 0xD4
        XCTAssertEqual(HeartSampleDecoder.decode(WhoopFrame(payload: payload))?.rrIntervalsMs, [])
    }

    func testFullRealtimePacket() {
        var payload = [UInt8](repeating: 0, count: 53)
        payload[0] = 0x28
        payload[22] = 72
        XCTAssertEqual(HeartSampleDecoder.decode(WhoopFrame(payload: payload)), HeartSample(heartRate: 72, rrIntervalsMs: []))
    }

    func testNoReadingMeansZero() {
        var payload = [UInt8](repeating: 0, count: 20)
        payload[0] = 0x28
        XCTAssertEqual(HeartSampleDecoder.decode(WhoopFrame(payload: payload))?.hasReading, false)
    }

    func testHistoryRecord() {
        var payload = [UInt8](repeating: 0, count: 112)
        payload[0] = 0x2F
        payload[1] = 0x12
        let seconds: UInt32 = 1_765_500_000
        payload.replaceSubrange(7..<11, with: LittleEndian.bytes(seconds))
        payload[14] = 55
        payload[15] = 2
        payload.replaceSubrange(16..<18, with: LittleEndian.bytes(UInt16(1090)))
        payload.replaceSubrange(18..<20, with: LittleEndian.bytes(UInt16(1100)))
        let sample = HeartSampleDecoder.decode(WhoopFrame(payload: payload))
        XCTAssertEqual(sample?.heartRate, 55)
        XCTAssertEqual(sample?.rrIntervalsMs, [1090, 1100])
        XCTAssertEqual(sample?.timestamp, Date(timeIntervalSince1970: 1_765_500_000))
    }

    func testHistoryIgnoresOtherRecordTypes() {
        var payload = [UInt8](repeating: 0, count: 112)
        payload[0] = 0x2F
        payload[1] = 21
        XCTAssertNil(HeartSampleDecoder.decode(WhoopFrame(payload: payload)))
    }

    func testHeartSampleIgnoresShortOrUnknownPackets() {
        XCTAssertNil(HeartSampleDecoder.decode(WhoopFrame(payload: [0x28, 0x02, 0x00])))
        XCTAssertNil(HeartSampleDecoder.decode(WhoopFrame(payload: [0x31, 0x02, 0x00])))
    }

    // MARK: Band events

    func testDoubleTapEvent() {
        var payload = [UInt8](repeating: 0, count: 12)
        payload[0] = 0x30
        payload[2] = 14
        payload.replaceSubrange(4..<8, with: LittleEndian.bytes(UInt32(1_765_000_000)))
        let event = BandEvent(frame: WhoopFrame(payload: payload))
        XCTAssertEqual(event?.kind, .doubleTap)
        XCTAssertEqual(event?.timestamp, Date(timeIntervalSince1970: 1_765_000_000))
    }

    func testUnknownEventIsIgnored() {
        var payload = [UInt8](repeating: 0, count: 12)
        payload[0] = 0x30
        payload[2] = 200
        XCTAssertNil(BandEvent(frame: WhoopFrame(payload: payload)))
    }

    // MARK: Standard heart rate (0x2A37)

    func testStandardHeartRateWithContactAndBeatGap() {
        let measurement = HeartRateMeasurement.parse([0x16, 60, 0x00, 0x04])
        XCTAssertEqual(measurement?.beatsPerMinute, 60)
        XCTAssertEqual(measurement?.sensorContact, true)
        XCTAssertEqual(measurement?.rrIntervalsMs, [1000])
        XCTAssertNil(measurement?.energyExpendedKJ)
    }

    func testStandardHeartRateSixteenBit() {
        XCTAssertEqual(HeartRateMeasurement.parse([0x01, 0x2C, 0x01])?.beatsPerMinute, 300)
    }

    func testStandardHeartRateContactFlags() {
        XCTAssertEqual(HeartRateMeasurement.parse([0x04, 70])?.sensorContact, false)
        XCTAssertNil(HeartRateMeasurement.parse([0x00, 70])?.sensorContact)
    }

    func testStandardHeartRateEnergyAndTwoGaps() {
        let measurement = HeartRateMeasurement.parse([0x18, 65, 0x10, 0x00, 0x00, 0x04, 0x00, 0x02])
        XCTAssertEqual(measurement?.energyExpendedKJ, 16)
        XCTAssertEqual(measurement?.rrIntervalsMs, [1000, 500])
    }

    func testStandardHeartRateRejectsBrokenData() {
        XCTAssertNil(HeartRateMeasurement.parse([]))
        XCTAssertNil(HeartRateMeasurement.parse([0x00]))
        XCTAssertNil(HeartRateMeasurement.parse([0x01, 0x2C]))
        XCTAssertNil(HeartRateMeasurement.parse([0x08, 70, 0x01]))
    }
}

final class AlarmProtocolTests: XCTestCase {
    func testPaddingKeepsCommandsFourByteAligned() {
        XCTAssertEqual(AlarmProtocol.padded([]), [0])
        XCTAssertEqual(AlarmProtocol.padded([1]), [1])
        XCTAssertEqual(AlarmProtocol.padded([1, 2]), [1, 2, 0, 0, 0])
        for count in 0..<12 {
            let padded = AlarmProtocol.padded([UInt8](repeating: 9, count: count))
            XCTAssertEqual((3 + padded.count) % 4, 0)
        }
    }

    func testSetAlarmFrame() throws {
        let wake = Date(timeIntervalSince1970: 1_766_000_000.7)
        let frame = try XCTUnwrap(AlarmProtocol.setFrame(wakeAt: wake, sequence: 7))
        let payload = frame.payload
        XCTAssertEqual(Array(payload[0..<5]), [0x23, 7, 0x42, 4, 1])
        XCTAssertEqual(payload.uint32LE(at: 5), 1_766_000_000)
        XCTAssertEqual(Array(payload[9...]), AlarmProtocol.hapticSettings)
        XCTAssertEqual(payload.count % 4, 0)
        XCTAssertNoThrow(try WhoopFrame.decode(frame.encoded()))
    }

    func testSetAlarmRejectsDatesBefore1970() {
        XCTAssertNil(AlarmProtocol.setFrame(wakeAt: Date(timeIntervalSince1970: -5), sequence: 1))
    }

    func testReadClearAndStopFrames() {
        XCTAssertEqual(AlarmProtocol.readFrame(sequence: 1).payload, [0x23, 1, 0x43, 4, 1, 0, 0, 0])
        XCTAssertEqual(AlarmProtocol.clearFrame(sequence: 2).payload, [0x23, 2, 0x45, 2, 1, 0, 0, 0])
        XCTAssertEqual(AlarmProtocol.stopFrame(sequence: 3).payload, [0x23, 3, 0x7A, 1])
    }

    func testReadsAScheduledAlarm() {
        let body = [4, 1] + LittleEndian.bytes(UInt32(1_766_000_000)) + [UInt8](repeating: 0, count: 15)
        XCTAssertEqual(AlarmProtocol.schedule(fromResponseBody: body), .scheduled(Date(timeIntervalSince1970: 1_766_000_000)))
        XCTAssertEqual(AlarmProtocol.schedule(fromResponseBody: body + [0, 0]), .scheduled(Date(timeIntervalSince1970: 1_766_000_000)))
    }

    func testEmptyAlarmIsUnknown() {
        let body = [4, 1] + [UInt8](repeating: 0, count: 19)
        XCTAssertEqual(AlarmProtocol.schedule(fromResponseBody: body), .unknown)
    }

    func testRejectsMalformedAlarmBodies() {
        let good = [4, 1] + LittleEndian.bytes(UInt32(5)) + [UInt8](repeating: 0, count: 15)
        XCTAssertNil(AlarmProtocol.schedule(fromResponseBody: Array(good.dropLast())))
        XCTAssertNil(AlarmProtocol.schedule(fromResponseBody: [3] + good.dropFirst()))
        XCTAssertNil(AlarmProtocol.schedule(fromResponseBody: good + [0, 7]))
    }

    func testSequencerWrapsAroundAndSkipsZero() {
        var sequencer = CommandSequencer(start: 254)
        XCTAssertEqual([sequencer.take(), sequencer.take(), sequencer.take(), sequencer.take()], [254, 255, 1, 2])
        var fromZero = CommandSequencer(start: 0)
        XCTAssertEqual(fromZero.take(), 1)
    }
}
