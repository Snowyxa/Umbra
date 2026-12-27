import XCTest
@testable import UmbraKit

final class BandExtrasTests: XCTestCase {
    private let start = Date(timeIntervalSince1970: 1_798_000_000)

    private func extra(_ second: Double, _ counter: UInt16, walking: Bool = true, oxygen: UInt8? = nil) -> BandExtra {
        BandExtra(time: start.addingTimeInterval(second), counter: counter, isMovingOnFoot: walking, oxygen: oxygen)
    }

    /// A made-up record: zeros with the fields filled in.
    private func record(counter: UInt16, activity: UInt8, oxygen: UInt8) -> [UInt8] {
        var bytes = [UInt8](repeating: 0, count: 112)
        bytes[49] = UInt8(truncatingIfNeeded: counter)
        bytes[50] = UInt8(truncatingIfNeeded: counter >> 8)
        bytes[55] = activity
        bytes[74] = oxygen
        return bytes
    }

    func testReadsTheRecord() {
        XCTAssertEqual(BandExtra.read(record(counter: 661, activity: 1, oxygen: 96), time: start), extra(0, 661, oxygen: 96))
        XCTAssertEqual(BandExtra.read(record(counter: 661, activity: 2, oxygen: 0), time: start), extra(0, 661))
        for code: UInt8 in [32, 69, 101, 128, 160, 255] {
            XCTAssertNil(BandExtra.read(record(counter: 1, activity: 0, oxygen: code), time: start)?.oxygen, "\(code) is a code, not a percentage")
        }
        XCTAssertEqual(BandExtra.read(record(counter: 1, activity: 255, oxygen: 0), time: start)?.isMovingOnFoot, false)
        XCTAssertNil(BandExtra.read([UInt8](repeating: 0, count: 70), time: start), "A short record")
    }

    func testKeepsOnlyWhatIsNew() {
        let all = [extra(3, 11), extra(0, 10), extra(1, 10), extra(2, 11), extra(2, 11), extra(4, 11, oxygen: 97)]
        XCTAssertEqual(BandExtra.worthKeeping(all), [extra(0, 10), extra(2, 11), extra(4, 11, oxygen: 97)])
    }

    func testCodecRoundTripAndACutOffEnd() {
        let extras = [extra(0, 65_535, oxygen: 95), extra(9, 0, walking: false)]
        let bytes = BandExtraCodec.encode(extras)
        XCTAssertEqual(bytes.count, 2 * BandExtraCodec.recordLength)
        XCTAssertEqual(BandExtraCodec.decode(bytes), extras)
        XCTAssertEqual(BandExtraCodec.decode(Array(bytes.dropLast(3))), [extras[0]])
        XCTAssertEqual(BandExtraCodec.decode([]), [])
    }

    func testCountsPerHour() {
        let hour = 3600.0
        let extras = [
            extra(-5, 65_530), extra(0, 65_534),          // 4
            extra(2, 3),                                  // 5, past the end of the counter
            extra(4, 6, walking: false),                  // waving, not walking
            extra(5, 60),                                 // 54 in a second: impossible
            extra(hour + 1, 160),                         // 100 in the second hour
            extra(hour + 500, 5_000),                     // too big a jump: the band restarted
            extra(2 * hour, 5_010)                        // after the end
        ]
        XCTAssertEqual(BandSteps.hours(extras, from: start, to: start.addingTimeInterval(2 * hour)), [9, 100])
        XCTAssertEqual(BandSteps.hours([], from: start, to: start), [])
    }

    func testLearnsCountsPerStepFromYourPhone() {
        let walks = [(1000, 1200), (2000, 2400), (800, 960), (3000, 3630)].map { BandSteps.Hour(phone: $0.0, band: $0.1) }
        XCTAssertNil(BandSteps.countsPerStep(walks), "Four hours aren't enough")
        // Two hours with the iPhone mostly on the table don't change it.
        let enough = walks + [.init(phone: 600, band: 720), .init(phone: 500, band: 4000)]
        XCTAssertEqual(try XCTUnwrap(BandSteps.countsPerStep(enough)), 1.2, accuracy: 0.001)
        XCTAssertNil(BandSteps.countsPerStep(walks + [.init(phone: 10, band: 5000)]), "The iPhone wasn't there")
        XCTAssertNil(BandSteps.countsPerStep([BandSteps.Hour](repeating: .init(phone: 500, band: 9000), count: 9)), "That isn't counting steps")
    }

    func testAddsOnlyWhatThePhoneMissed() {
        let hours = [BandSteps.Hour(phone: 2000, band: 2500),   // 2083: the same walk
                     BandSteps.Hour(phone: 0, band: 6000),      // tennis, iPhone in the bag
                     BandSteps.Hour(phone: 1000, band: 0)]
        XCTAssertEqual(BandSteps.total(phone: 3000, hours: hours, countsPerStep: 1.2), 8000)
        XCTAssertEqual(BandSteps.total(phone: 3000, hours: hours, countsPerStep: nil), 3000, "Not compared yet")
        XCTAssertEqual(BandSteps.total(phone: 3000, hours: [], countsPerStep: 1.2), 3000)
    }

    func testBloodOxygenCountsEveryTimeTheSame() {
        func time(_ minute: Double, _ values: [UInt8]) -> [BandExtra] {
            values.enumerated().map { extra(minute * 60 + Double($0.offset), 5, walking: false, oxygen: $0.element) }
        }
        let end = start.addingTimeInterval(8 * 3600)
        let two = time(5, [96, 96, 96]) + time(25, [95])
        XCTAssertNil(BloodOxygen.night(two, from: start, to: end), "Twice isn't a night")
        XCTAssertEqual(BloodOxygen.night(two + time(45, [98, 98, 70]), from: start, to: end), 96.3)
        XCTAssertNil(BloodOxygen.night(two + time(9 * 60, [98]), from: start, to: end), "After waking up")
        XCTAssertNil(BloodOxygen.night([extra(0, 1)], from: start, to: end))
    }
}
