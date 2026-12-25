import XCTest
@testable import UmbraKit

final class BodySampleTests: XCTestCase {
    /// A real history record from the user's band (21 Dec 2026), payload only (no header or CRC).
    private let realRecord = "2f1280aa0ef9006589286b666600360000000000000000000061dc0483360000cd20f2fe3d854be4bd5c877a3fecb988be9502ff00b30300100000000021013301b20c5008010c060c0100000000000000000000000000000000000000000000010098a68080000000ce2c5ac0000000"

    private func bytes(_ hex: String) -> [UInt8] {
        stride(from: 0, to: hex.count, by: 2).map {
            let start = hex.index(hex.startIndex, offsetBy: $0)
            return UInt8(hex[start..<hex.index(start, offsetBy: 2)], radix: 16)!
        }
    }

    func testDecodesMotionGravityAndSkinTemperatureFromARealRecord() throws {
        let frame = WhoopFrame(payload: bytes(realRecord))
        let sample = try XCTUnwrap(BodySampleDecoder.decode(frame))
        XCTAssertEqual(sample.time.timeIntervalSince1970, 1_797_818_725)
        XCTAssertEqual(sample.motion, 0.124, accuracy: 0.001)
        XCTAssertEqual(sample.gravity.x, -0.111, accuracy: 0.001)
        XCTAssertEqual(sample.gravity.y, 0.979, accuracy: 0.001)
        XCTAssertEqual(sample.gravity.z, -0.267, accuracy: 0.001)
        // Gravity is about 1 g long.
        let g = (sample.gravity.x * sample.gravity.x + sample.gravity.y * sample.gravity.y + sample.gravity.z * sample.gravity.z).squareRoot()
        XCTAssertEqual(g, 1, accuracy: 0.05)
        XCTAssertEqual(sample.skinTemperature ?? 0, 32.50, accuracy: 0.001)
        // The same record still gives its heart rate.
        XCTAssertEqual(HeartSampleDecoder.decode(frame)?.heartRate, 54)
    }

    func testCodecRoundTripAndMissingTemperature() {
        let samples = [
            BodySample(time: Date(timeIntervalSince1970: 1_798_000_000), motion: 0.5, gravity: (0.25, -0.5, 0.75), skinTemperature: 33.12),
            BodySample(time: Date(timeIntervalSince1970: 1_798_000_001), motion: 0, gravity: (0, 0, 1), skinTemperature: nil)
        ]
        let bytes = BodySampleCodec.encode(samples)
        XCTAssertEqual(BodySampleCodec.decode(bytes), samples)
        XCTAssertEqual(BodySampleCodec.decode(Array(bytes.dropLast())), [samples[0]], "A cut-off record is left out")
        XCTAssertEqual(BodySampleCodec.decode([]), [])
    }

    private func still(minutes: Int, from start: Int, angle: Double) -> [BodySample] {
        let radians = angle * .pi / 180
        return (0..<(minutes * 60)).map {
            BodySample(time: Date(timeIntervalSince1970: TimeInterval(start + $0)), motion: 0.01,
                       gravity: (cos(radians), 0, sin(radians)), skinTemperature: 33)
        }
    }

    func testSustainedInactivityNeedsFiveStillMinutes() {
        let start = 1_798_000_020 - 1_798_000_020 % 60
        // 10 still minutes, then 3 minutes of the arm turning a lot, then 3 still minutes (too short).
        var samples = still(minutes: 10, from: start, angle: 80)
        samples += (0..<180).map { second in
            let angle = Double(second % 2 == 0 ? 60 : -60) * .pi / 180
            return BodySample(time: Date(timeIntervalSince1970: TimeInterval(start + 600 + second)), motion: 1.5,
                              gravity: (cos(angle), 0, sin(angle)), skinTemperature: 33)
        }
        samples += still(minutes: 3, from: start + 780, angle: 10)
        let minutes = MotionSleep.stillMinutes(samples)
        XCTAssertEqual(minutes[start], true)
        XCTAssertEqual(minutes[start + 540], true)
        XCTAssertEqual(minutes[start + 660], false)
        XCTAssertEqual(minutes[start + 840], false)
    }

    func testMovingMinutesCountAsAwakeInSleepAnalysis() {
        let start = Date(timeIntervalSince1970: 1_798_000_000 - 1_798_000_000.truncatingRemainder(dividingBy: 60))
        // 8 hours at a steady sleeping heart rate; the motion sensor says minutes 120–149 were moving.
        let minutes = (0..<480).map { index in
            MinuteHeartRate(time: start.addingTimeInterval(Double(index) * 60), bpm: 50,
                            still: (120..<150).contains(index) ? false : true)
        }
        let detail = SleepAnalysis.analyze(minutes: minutes, start: start, end: start.addingTimeInterval(480 * 60))
        XCTAssertEqual(detail.awakeMinutes, 30)
        XCTAssertEqual(detail.disturbances, 1)
        XCTAssertEqual(detail.asleepMinutes, 450)
    }

    func testSkinTemperatureIsTheNightsMedian() {
        let start = Date(timeIntervalSince1970: 1_798_000_000)
        let samples = (0..<3600).map {
            BodySample(time: start.addingTimeInterval(Double($0)), motion: 0, gravity: (0, 0, 1),
                       skinTemperature: $0 < 1800 ? 33.0 : 34.0 + (($0 == 3599) ? 10 : 0))
        }
        XCTAssertEqual(MotionSleep.skinTemperature(samples, from: start, to: start.addingTimeInterval(3600)) ?? 0, 34.0, accuracy: 0.001)
        XCTAssertNil(MotionSleep.skinTemperature(Array(samples.prefix(100)), from: start, to: start.addingTimeInterval(3600)))
    }

    func testRawArchiveReplayFindsBodySamples() {
        let encoded = WhoopFrame(payload: bytes(realRecord)).encoded()
        let records = [RawArchive.Record(time: Date(), channel: .data, bytes: encoded)]
        XCTAssertEqual(RawArchive.bodySamples(from: records).count, 1)
    }
}

final class AlarmAndPlannerTests: XCTestCase {
    func testAlarmStrengthChangesOnlyTheWaveform() {
        XCTAssertEqual(AlarmProtocol.settings(for: .standard), AlarmProtocol.hapticSettings)
        let strong = AlarmProtocol.settings(for: .strong)
        XCTAssertEqual(Array(strong[2...3]), [14, 152])
        XCTAssertEqual(Array(strong[4...]), Array(AlarmProtocol.hapticSettings[4...]))
        XCTAssertEqual(Array(AlarmProtocol.settings(for: .light)[2...3]), [49, 152])
    }

    func testPassedBedtimeSaysNowAndWhatIsStillPossible() {
        let now = Date(timeIntervalSince1970: 1_798_000_000)
        let wake = now.addingTimeInterval(4 * 3600 + 15 * 60)   // 4 h 15 min left
        let plan = SleepPlanState.make(wakeAt: wake, need: SleepNeed(baseline: 8), goal: .peak, alarmIsOn: true,
                                       timeZone: TimeZone(identifier: "UTC")!, uses24Hour: true, now: now)
        XCTAssertEqual(plan.bedtime, "Now")
        // (4.25 h − 15 min to fall asleep) × 90 % efficiency = 3.6 h of 8 h = 45 %.
        XCTAssertEqual(plan.percent, 45)
        XCTAssertTrue(plan.bedtimeHasPassed)
        XCTAssertEqual(plan.rest, .short)
        let early = SleepPlanState.make(wakeAt: now.addingTimeInterval(12 * 3600), need: SleepNeed(baseline: 8), goal: .peak, alarmIsOn: true,
                                        timeZone: TimeZone(identifier: "UTC")!, uses24Hour: true, now: now)
        XCTAssertNotEqual(early.bedtime, "Now")
    }
}
