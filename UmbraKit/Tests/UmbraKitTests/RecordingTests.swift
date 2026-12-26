import XCTest
@testable import UmbraKit

/// A made-up day of heart rate: sleep 23:00–07:00, a nap at 14:00, tennis 18:00–19:15.
enum FakeDay {
    static let calendar = TestSupport.calendar
    static let wakeDay = DayKey(year: 2026, month: 12, day: 16)

    static func at(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        TestSupport.date(2026, 12, day, hour, minute)
    }

    /// One reading every 10 seconds from 18:00 the evening before until 22:00.
    static func samples(withGaps: Bool = true) -> [HeartReading] {
        var samples: [HeartReading] = []
        var time = at(15, 18)
        let end = at(16, 22)
        var step = 0
        while time < end {
            let bpm = heartRate(at: time)
            var gaps: [Int] = []
            if withGaps, bpm < 60 {
                // Steady sleep: gaps alternate 1130/1170 ms → RMSSD 40.
                gaps = [step % 2 == 0 ? 1130 : 1170]
            }
            samples.append(HeartReading(time: time, bpm: bpm, rrMs: gaps))
            time = time.addingTimeInterval(10)
            step += 1
        }
        return samples
    }

    static func heartRate(at time: Date) -> Int {
        let wobble = Int(2 * sin(time.timeIntervalSinceReferenceDate / 97))
        switch time {
        case at(15, 23)..<at(16, 7): return 52 + wobble
        case at(16, 14)..<at(16, 14, 45): return 54 + wobble
        case at(16, 18)..<at(16, 19, 15): return 145 + wobble * 3
        default: return 76 + wobble * 2
        }
    }

    static var settings: ActivityDetector.Settings {
        ActivityDetector.Settings(restingHeartRate: 52, maxHeartRate: 191, sex: .male)
    }
}

final class HeartReadingTests: XCTestCase {
    func testRoundTrip() {
        let samples = [
            HeartReading(time: Date(timeIntervalSinceReferenceDate: 820_000_000), bpm: 61, rrMs: [980, 1002]),
            HeartReading(time: Date(timeIntervalSinceReferenceDate: 820_000_001), bpm: 255, rrMs: []),
            HeartReading(time: Date(timeIntervalSinceReferenceDate: 820_000_002), bpm: 300, rrMs: Array(repeating: 70_000, count: 10))
        ]
        let bytes = HeartReadingCodec.encode(samples)
        XCTAssertEqual(bytes.count, (6 + 4) + 6 + (6 + 16))
        let back = HeartReadingCodec.decode(bytes)
        XCTAssertEqual(back.count, 3)
        XCTAssertEqual(back[0], samples[0])
        XCTAssertEqual(back[1].bpm, 255)
        XCTAssertEqual(back[2].bpm, 255, "bpm is clamped to one byte")
        XCTAssertEqual(back[2].rrMs.count, 8, "at most 8 gaps are kept")
        XCTAssertEqual(back[2].rrMs.first, 65_535)
    }

    func testCutOffRecordIsIgnored() {
        var bytes = HeartReadingCodec.encode([HeartReading(time: Date(timeIntervalSinceReferenceDate: 1000), bpm: 60, rrMs: [900, 910])])
        bytes += HeartReadingCodec.encode(HeartReading(time: Date(timeIntervalSinceReferenceDate: 1001), bpm: 61, rrMs: [900])).dropLast()
        XCTAssertEqual(HeartReadingCodec.decode(bytes).count, 1)
    }

    func testMinutesAverageReadingsAndSkipZeros() {
        let base = Date(timeIntervalSinceReferenceDate: 60 * 1000)
        let samples = [
            HeartReading(time: base, bpm: 60), HeartReading(time: base.addingTimeInterval(30), bpm: 70),
            HeartReading(time: base.addingTimeInterval(45), bpm: 0),
            HeartReading(time: base.addingTimeInterval(61), bpm: 80)
        ]
        let minutes = MinuteHeartRate.from(samples)
        XCTAssertEqual(minutes.count, 2)
        XCTAssertEqual(minutes[0].bpm, 65)
        XCTAssertEqual(minutes[0].time, base)
        XCTAssertEqual(minutes[1].bpm, 80)
    }
}

final class ActivityDetectorTests: XCTestCase {
    lazy var detected = ActivityDetector.detect(MinuteHeartRate.from(FakeDay.samples()), settings: FakeDay.settings, calendar: FakeDay.calendar)

    func testFindsSleepNapAndWorkout() {
        XCTAssertEqual(detected.map(\.kind), [.sleep, .nap, .activity])
        XCTAssertTrue(detected.allSatisfy(\.wasAutoDetected))
    }

    func testSleepTimes() throws {
        let sleep = try XCTUnwrap(detected.first { $0.kind == .sleep })
        XCTAssertEqual(sleep.start.timeIntervalSince(FakeDay.at(15, 23)), 0, accuracy: 10 * 60)
        XCTAssertEqual(sleep.end.timeIntervalSince(FakeDay.at(16, 7)), 0, accuracy: 10 * 60)
        XCTAssertEqual(sleep.day(calendar: FakeDay.calendar), FakeDay.wakeDay, "sleep counts for the morning you wake")
    }

    func testWorkoutHasStrainAndCalories() throws {
        let workout = try XCTUnwrap(detected.first { $0.kind == .activity })
        XCTAssertEqual(workout.start.timeIntervalSince(FakeDay.at(16, 18)), 0, accuracy: 3 * 60)
        XCTAssertEqual(Double(workout.durationMinutes), 75, accuracy: 5)
        XCTAssertEqual(Double(workout.averageHeartRate), 145, accuracy: 4)
        XCTAssertGreaterThan(workout.strain, 8)
        XCTAssertLessThan(workout.strain, 21)
    }

    func testIdsStayTheSameWhenRunAgain() {
        let again = ActivityDetector.detect(MinuteHeartRate.from(FakeDay.samples()), settings: FakeDay.settings, calendar: FakeDay.calendar)
        XCTAssertEqual(again.map(\.id), detected.map(\.id))
    }

    func testCalmDayHasNothing() {
        var samples: [HeartReading] = []
        var time = FakeDay.at(16, 9)
        while time < FakeDay.at(16, 12) {
            samples.append(HeartReading(time: time, bpm: 74))
            time = time.addingTimeInterval(30)
        }
        XCTAssertTrue(ActivityDetector.detect(MinuteHeartRate.from(samples), settings: FakeDay.settings, calendar: FakeDay.calendar).isEmpty)
    }

    func testShortSpikeIsNotAWorkout() {
        var samples: [HeartReading] = []
        var time = FakeDay.at(16, 9)
        while time < FakeDay.at(16, 11) {
            let spike = time >= FakeDay.at(16, 10) && time < FakeDay.at(16, 10, 5)
            samples.append(HeartReading(time: time, bpm: spike ? 150 : 74))
            time = time.addingTimeInterval(30)
        }
        XCTAssertTrue(ActivityDetector.detect(MinuteHeartRate.from(samples), settings: FakeDay.settings, calendar: FakeDay.calendar).isEmpty)
    }

    /// Minutes 21:00–23:00 at a steady heart rate, optionally marked still or moving.
    private func lyingInBed(bpm: Double, still: Bool?) -> [MinuteHeartRate] {
        stride(from: 0, to: 120, by: 1).map { offset in
            MinuteHeartRate(time: FakeDay.at(15, 21).addingTimeInterval(Double(offset) * 60),
                            bpm: bpm + 2 * sin(Double(offset) / 3), still: still)
        }
    }

    func testLyingAwakeInBedIsNotSleep() {
        // Resting 52: awake in bed watching videos sits around 59, inside the rest band but never down to sleep level.
        let detected = ActivityDetector.detect(lyingInBed(bpm: 59, still: nil), settings: FakeDay.settings, calendar: FakeDay.calendar)
        XCTAssertFalse(detected.contains { $0.kind.isRest })
    }

    func testMovingWristIsNotSleep() {
        let detected = ActivityDetector.detect(lyingInBed(bpm: 53, still: false), settings: FakeDay.settings, calendar: FakeDay.calendar)
        XCTAssertFalse(detected.contains { $0.kind.isRest }, "scrolling a phone keeps the wrist moving")
    }

    func testStillAndLowIsSleep() {
        let detected = ActivityDetector.detect(lyingInBed(bpm: 53, still: true), settings: FakeDay.settings, calendar: FakeDay.calendar)
        XCTAssertEqual(detected.map(\.kind), [.sleep])
    }
}

final class ActivityLogTests: XCTestCase {
    private func activity(_ kind: ActivitySummary.Kind, _ start: Date, _ end: Date, auto: Bool, id: String? = nil) -> ActivitySummary {
        ActivitySummary(id: id ?? "\(kind)-\(start.timeIntervalSinceReferenceDate)", kind: kind, start: start, end: end,
                        strain: 0, averageHeartRate: 0, maxHeartRate: 0, calories: 0, wasAutoDetected: auto)
    }

    func testManualReplacesOverlappingDetection() {
        let auto = activity(.sleep, FakeDay.at(15, 23), FakeDay.at(16, 7), auto: true)
        var log = ActivityLog()
        log.add(activity(.sleep, FakeDay.at(15, 22, 30), FakeDay.at(16, 7, 15), auto: false))
        let merged = log.merged(with: [auto])
        XCTAssertEqual(merged.count, 1)
        XCTAssertFalse(merged[0].wasAutoDetected)
    }

    func testRemovedPieceDoesNotHideTheWholeNight() {
        // 21 Dec 2026: a wrong 2 h block was deleted, then the night grew to 03:44–12:30 around it.
        let night = activity(.sleep, FakeDay.at(16, 3, 44), FakeDay.at(16, 12, 30), auto: true)
        let log = ActivityLog(dismissed: [.init(start: FakeDay.at(16, 3, 14), end: FakeDay.at(16, 5, 8))])
        XCTAssertEqual(log.merged(with: [night]).count, 1)
        let same = activity(.sleep, FakeDay.at(16, 3, 20), FakeDay.at(16, 5, 0), auto: true)
        XCTAssertTrue(log.merged(with: [same]).isEmpty, "the deleted block itself stays gone")
    }

    func testAWorkoutDoesNotHideASleep() {
        let sleep = activity(.sleep, FakeDay.at(15, 23), FakeDay.at(16, 7), auto: true)
        var log = ActivityLog()
        log.add(activity(.tennis, FakeDay.at(15, 23), FakeDay.at(16, 0), auto: false))
        XCTAssertEqual(log.merged(with: [sleep]).count, 2)
    }

    func testEditingADetectionMakesItYours() {
        let auto = activity(.activity, FakeDay.at(16, 18), FakeDay.at(16, 19, 15), auto: true, id: "auto-activity-1")
        var log = ActivityLog()
        var edited = auto
        edited.kind = .tennis
        edited.start = FakeDay.at(16, 17, 50)
        log.update(auto, to: edited)
        let merged = log.merged(with: [auto])
        XCTAssertEqual(merged.count, 1)
        XCTAssertEqual(merged[0].kind, .tennis)
        XCTAssertEqual(merged[0].id, "manual-auto-activity-1")
        XCTAssertFalse(merged[0].wasAutoDetected)

        // Editing it again replaces the same entry.
        var again = merged[0]
        again.end = FakeDay.at(16, 19, 30)
        log.update(merged[0], to: again)
        XCTAssertEqual(log.merged(with: [auto]).count, 1)
        XCTAssertEqual(log.merged(with: [auto])[0].end, FakeDay.at(16, 19, 30))
    }

    func testDeletingADetectionHidesIt() {
        let auto = activity(.nap, FakeDay.at(16, 14), FakeDay.at(16, 14, 45), auto: true)
        var log = ActivityLog()
        log.remove(auto)
        XCTAssertTrue(log.merged(with: [auto]).isEmpty)
        // A slightly shifted re-detection stays hidden too.
        let shifted = activity(.nap, FakeDay.at(16, 14, 3), FakeDay.at(16, 14, 44), auto: true)
        XCTAssertTrue(log.merged(with: [shifted]).isEmpty)
    }

    func testDeletingYourOwnEntry() {
        let mine = activity(.tennis, FakeDay.at(16, 18), FakeDay.at(16, 19), auto: false)
        var log = ActivityLog(manual: [mine])
        log.remove(mine)
        XCTAssertTrue(log.merged(with: []).isEmpty)
    }

    func testLogSurvivesSaving() throws {
        let log = ActivityLog(manual: [activity(.yoga, FakeDay.at(16, 8), FakeDay.at(16, 9), auto: false)],
                              dismissed: [.init(start: FakeDay.at(16, 1), end: FakeDay.at(16, 2))])
        let data = try JSONEncoder().encode(log)
        XCTAssertEqual(try JSONDecoder().decode(ActivityLog.self, from: data), log)
    }
}

final class ActivityTimeTests: XCTestCase {
    let calendar = TestSupport.calendar

    func testOvernightSleepSaidInTheMorning() throws {
        let now = FakeDay.at(16, 10)
        let range = try XCTUnwrap(ActivityTimeResolver.resolve(startHour: 23, startMinute: 30, endHour: 7, endMinute: 15, now: now, calendar: calendar))
        XCTAssertEqual(range.start, FakeDay.at(15, 23, 30))
        XCTAssertEqual(range.end, FakeDay.at(16, 7, 15))
    }

    func testEveningWorkoutSaidTheSameEvening() throws {
        let range = try XCTUnwrap(ActivityTimeResolver.resolve(startHour: 18, startMinute: 0, endHour: 19, endMinute: 30, now: FakeDay.at(16, 21), calendar: calendar))
        XCTAssertEqual(range.start, FakeDay.at(16, 18))
        XCTAssertEqual(range.end, FakeDay.at(16, 19, 30))
    }

    func testWorkoutThatHasNotHappenedYetMeansYesterday() throws {
        let range = try XCTUnwrap(ActivityTimeResolver.resolve(startHour: 18, startMinute: 0, endHour: 19, endMinute: 30, now: FakeDay.at(16, 9), calendar: calendar))
        XCTAssertEqual(range.start, FakeDay.at(15, 18))
    }

    func testEndingJustNowCounts() throws {
        let range = try XCTUnwrap(ActivityTimeResolver.resolve(startHour: 9, startMinute: 0, endHour: 10, endMinute: 0, now: FakeDay.at(16, 9, 55), calendar: calendar))
        XCTAssertEqual(range.end, FakeDay.at(16, 10))
    }

    func testKindsFromWords() {
        XCTAssertEqual(ActivitySummary.Kind.find(in: "I slept badly"), .sleep)
        XCTAssertEqual(ActivitySummary.Kind.find(in: "took a nap"), .nap)
        XCTAssertEqual(ActivitySummary.Kind.find(in: "went to the gym"), .weightlifting)
        XCTAssertEqual(ActivitySummary.Kind.find(in: "played padel"), .padel)
        XCTAssertEqual(ActivitySummary.Kind.find(in: "Tennis!"), .tennis)
        XCTAssertNil(ActivitySummary.Kind.find(in: "hello there"))
    }

    func testOldSavedKindsStillLoad() throws {
        let json = #"{"id":"a","kind":"weightlifting","start":0,"end":60,"strain":1,"averageHeartRate":1,"maxHeartRate":1,"calories":1,"wasAutoDetected":false}"#
        XCTAssertEqual(try JSONDecoder().decode(ActivitySummary.self, from: Data(json.utf8)).kind, .weightlifting)
    }
}

final class DayBuilderTests: XCTestCase {
    let calendar = FakeDay.calendar
    let profile = UserProfile(name: "", birthYear: 2003, sex: .male, heightCm: 180, weightKg: 75)

    private func build(history: [DaySummary] = [], withGaps: Bool = true) throws -> DaySummary {
        let samples = FakeDay.samples(withGaps: withGaps)
        let minutes = MinuteHeartRate.from(samples)
        let activities = ActivityDetector.detect(minutes, settings: FakeDay.settings, calendar: calendar)
        let input = DayBuilder.Inputs(day: FakeDay.wakeDay, minutes: minutes, samples: samples, activities: activities,
                                      profile: profile, baselineSleepHours: 8, history: history, now: FakeDay.at(16, 22))
        return try XCTUnwrap(DayBuilder.build(input, calendar: calendar))
    }

    func testSleepRestingHeartRateAndHRV() throws {
        let day = try build()
        XCTAssertFalse(day.isDemo)
        XCTAssertEqual(try XCTUnwrap(day.sleepHours), 8.75, accuracy: 0.4, "8 h night + 45 min nap")
        XCTAssertEqual(try XCTUnwrap(day.restingHeartRate), 51, accuracy: 2)
        XCTAssertEqual(try XCTUnwrap(day.hrv), 40, accuracy: 1, "alternating 1130/1170 ms gaps")
        XCTAssertEqual(day.activities.map(\.kind), [.sleep, .nap, .activity])
        XCTAssertNotNil(day.sleepPerformance)
        XCTAssertNotNil(day.vo2Max)
    }

    func testStrainCaloriesAndStress() throws {
        let day = try build()
        let strain = try XCTUnwrap(day.dayStrain)
        XCTAssertGreaterThan(strain, 8)
        XCTAssertLessThanOrEqual(strain, 21)
        XCTAssertGreaterThan(try XCTUnwrap(day.calories), 2000)
        let workout = try XCTUnwrap(day.activities.first { $0.kind == .activity })
        XCTAssertGreaterThan(workout.calories, 300)
        XCTAssertLessThanOrEqual(workout.calories, try XCTUnwrap(day.activeCalories) + 1, "A workout is a part of the active calories")
        XCTAssertEqual(try XCTUnwrap(day.restingCalories) + (try XCTUnwrap(day.activeCalories)), try XCTUnwrap(day.calories))
        XCTAssertFalse(day.stress.isEmpty)
        XCTAssertTrue(day.stress.allSatisfy { (0...3).contains($0.value) })
        // No stress points while asleep or playing.
        XCTAssertFalse(day.stress.contains { $0.minuteOfDay >= 18 * 60 + 15 && $0.minuteOfDay < 19 * 60 })
    }

    func testTheStressLineGoesOnWhileYouSleep() throws {
        let day = try build()
        let night = try XCTUnwrap(day.activities.first { $0.kind == .sleep })
        let wake = Int(night.end.timeIntervalSince(FakeDay.wakeDay.startDate(in: calendar)) / 60)
        XCTAssertGreaterThan(day.stressLine.filter { $0.minuteOfDay < wake }.count, wake / 15 - 3, "No hole over the night")
        XCTAssertEqual(try XCTUnwrap(Statistics.mean((day.sleepStress ?? []).map(\.value))), StressMonitor.usualAsleep, accuracy: 0.15)
        XCTAssertEqual(Set(day.stressLine.map(\.minuteOfDay)).count, day.stressLine.count, "One point per quarter")
        XCTAssertEqual(day.averageStress, Statistics.mean(day.stress.map(\.value)), "The night doesn't make the day look calm")
    }

    func testARestlessNightClimbsAboveYourUsualNight() throws {
        let start = FakeDay.at(16, 2)
        let windows = (0..<12).map { (start: start.addingTimeInterval(Double($0) * 900), bpm: 58.0) }
        let usual = Array(repeating: Baseline(mean: 48, standardDeviation: 4), count: 3)
        let points = DayBuilder.stress(windows, earlier: usual, usual: StressMonitor.usualAsleep, calendar: calendar)
        XCTAssertEqual(points.count, 12)
        XCTAssertTrue(points.allSatisfy { $0.value > 1.5 })
    }

    func testAwakeWinsInTheQuarterYouWakeUp() {
        let day = DaySummary(day: FakeDay.wakeDay, stress: [StressPoint(minuteOfDay: 420, value: 1.2)],
                             sleepStress: [StressPoint(minuteOfDay: 405, value: 0.4), StressPoint(minuteOfDay: 420, value: 0.5)])
        XCTAssertEqual(day.stressLine, [StressPoint(minuteOfDay: 405, value: 0.4), StressPoint(minuteOfDay: 420, value: 1.2)])
    }

    func testNoHRVWithoutBeatGaps() throws {
        XCTAssertNil(try build(withGaps: false).hrv)
    }

    func testRecoveryWaitsForHistory() throws {
        XCTAssertNil(try build().recovery, "No earlier days to compare with yet")

        let history = (1...5).map { offset in
            DaySummary(day: FakeDay.wakeDay.adding(days: -offset, calendar: calendar),
                       sleepPerformance: 80, hrv: 30 + Double(offset), restingHeartRate: 56 + Double(offset % 2))
        }
        let recovery = try XCTUnwrap(try build(history: history).recovery)
        XCTAssertGreaterThan(recovery, 66, "Higher HRV and lower resting HR than usual → green")
    }

    func testNothingRecordedOnAnEarlierDayMeansNoDay() {
        let input = DayBuilder.Inputs(day: FakeDay.wakeDay, minutes: [], samples: [], activities: [], profile: profile,
                                      baselineSleepHours: 8, history: [], now: FakeDay.at(18, 10))
        XCTAssertNil(DayBuilder.build(input, calendar: calendar))
    }

    func testTodayAlwaysHasCaloriesEvenWithoutTheBand() throws {
        let input = DayBuilder.Inputs(day: FakeDay.wakeDay, minutes: [], samples: [], activities: [], profile: profile,
                                      baselineSleepHours: 8, history: [], now: FakeDay.at(16, 12))
        let day = try XCTUnwrap(DayBuilder.build(input, calendar: calendar))
        // Half a day of resting burn for a 75 kg, 180 cm, 23-year-old man (ten Haaf ≈ 1986 kcal/day).
        XCTAssertEqual(try XCTUnwrap(day.calories), 993, accuracy: 3)
        XCTAssertEqual(day.activeCalories, 0)
        XCTAssertNil(day.dayStrain, "No strain without heart rate")
    }

    func testStepsAndLoggedTennisAddCaloriesWithoutTheBand() throws {
        let tennis = ActivitySummary(id: "t", kind: .tennis, start: FakeDay.at(16, 9), end: FakeDay.at(16, 11), strain: 0,
                                     averageHeartRate: 0, maxHeartRate: 0, calories: 0, wasAutoDetected: false)
        let quiet = DayBuilder.Inputs(day: FakeDay.wakeDay, minutes: [], samples: [], activities: [], profile: profile,
                                      baselineSleepHours: 8, history: [], now: FakeDay.at(16, 12))
        var busy = quiet
        busy.activities = [tennis]
        busy.steps = 8000
        let base = try XCTUnwrap(DayBuilder.build(quiet, calendar: calendar)?.calories)
        let day = try XCTUnwrap(DayBuilder.build(busy, calendar: calendar))
        XCTAssertEqual(day.steps, 8000)
        // 2 h of tennis at 7.3 MET ≈ 1095 kcal, minus resting burn already counted, plus steps.
        XCTAssertGreaterThan(try XCTUnwrap(day.calories) - base, 1000)
        // Tennis alone: 1095 − 2 h of resting burn (166).
        XCTAssertEqual(try XCTUnwrap(day.activities.first).calories, 929, accuracy: 2)
    }

    func testVO2MaxKeepsTheLastNumberUntilThereIsEnoughAwakeTime() throws {
        // 40 awake minutes this morning; the newest earlier day said 61.
        let samples = (0..<(40 * 60)).map { HeartReading(time: FakeDay.at(16, 9).addingTimeInterval(Double($0)), bpm: 58, rrMs: []) }
        let day = FakeDay.wakeDay
        let history = [DaySummary(day: day.adding(days: -2, calendar: calendar), vo2Max: 55),
                       DaySummary(day: day.adding(days: -1, calendar: calendar), vo2Max: 61)]
        let input = DayBuilder.Inputs(day: day, minutes: MinuteHeartRate.from(samples), samples: samples, activities: [],
                                      profile: profile, baselineSleepHours: 8, history: history, now: FakeDay.at(16, 10))
        XCTAssertEqual(try XCTUnwrap(DayBuilder.build(input, calendar: calendar)).vo2Max, 61)
    }

    func testOneDayMovesVO2MaxOnlyALittle() {
        XCTAssertEqual(VO2Max.steady(measured: 63, earlier: []), 63, "The first measurement is all there is")
        XCTAssertEqual(VO2Max.steady(measured: 55, earlier: [61, 63]), 59, accuracy: 0.001, "First week: the average so far")
        XCTAssertEqual(VO2Max.steady(measured: 67, earlier: Array(repeating: 60, count: 20)), 61, accuracy: 0.001)
    }

    func testWalkingAroundIsNotStress() throws {
        // At a desk 09:00–12:00 (62 bpm), walking 12:00–12:45 (100 bpm), at the desk again until 14:00.
        let walk = FakeDay.at(16, 12)..<FakeDay.at(16, 12, 45)
        let times = (0..<(5 * 360)).map { FakeDay.at(16, 9).addingTimeInterval(Double($0) * 10) }
        let samples = times.enumerated().map { index, time in
            HeartReading(time: time, bpm: (walk.contains(time) ? 100 : 62) + index % 3, rrMs: [])
        }
        var input = DayBuilder.Inputs(day: FakeDay.wakeDay, minutes: MinuteHeartRate.from(samples), samples: samples, activities: [],
                                      profile: profile, baselineSleepHours: 8, history: [], now: FakeDay.at(16, 15))
        func pointsInTheWalk() throws -> Int {
            try XCTUnwrap(DayBuilder.build(input, calendar: calendar)).stress.filter { (720..<765).contains($0.minuteOfDay) }.count
        }
        XCTAssertEqual(try pointsInTheWalk(), 3, "Without the motion sensor it can't tell")
        input.body = times.map { BodySample(time: $0, motion: walk.contains($0) ? 0.5 : 0.05, gravity: (0, 0, 1), skinTemperature: nil) }
        XCTAssertEqual(try pointsInTheWalk(), 0)
        XCTAssertFalse(try XCTUnwrap(DayBuilder.build(input, calendar: calendar)).stress.isEmpty, "The desk still counts")
    }

    func testRestingHeartRateAndHRVFromAwakeMinutesWithoutSleep() throws {
        // Two calm awake hours with beat gaps, no night.
        var samples: [HeartReading] = []
        var time = FakeDay.at(16, 9)
        var step = 0
        while time < FakeDay.at(16, 11) {
            samples.append(HeartReading(time: time, bpm: 62, rrMs: [step % 2 == 0 ? 950 : 990]))
            time = time.addingTimeInterval(1)
            step += 1
        }
        let input = DayBuilder.Inputs(day: FakeDay.wakeDay, minutes: MinuteHeartRate.from(samples), samples: samples, activities: [],
                                      profile: profile, baselineSleepHours: 8, history: [], now: FakeDay.at(16, 12))
        let day = try XCTUnwrap(DayBuilder.build(input, calendar: calendar))
        XCTAssertNil(day.restingHeartRate, "Nights only, for recovery")
        XCTAssertEqual(try XCTUnwrap(day.shownRestingHeartRate), 62, accuracy: 1)
        XCTAssertEqual(try XCTUnwrap(day.shownHRV), 40, accuracy: 1)
        XCTAssertNotNil(day.vo2Max)
    }
}

final class CompanionLoggingTests: XCTestCase {
    func testLoggingSleepAndWorkouts() {
        XCTAssertEqual(CompanionIntent.parse("I slept from 23:30 to 7:15"), .logActivity(.sleep, startHour: 23, startMinute: 30, endHour: 7, endMinute: 15))
        XCTAssertEqual(CompanionIntent.parse("played tennis 18:00-19:30"), .logActivity(.tennis, startHour: 18, startMinute: 0, endHour: 19, endMinute: 30))
        XCTAssertEqual(CompanionIntent.parse("gym from 6 to 7pm"), .logActivity(.weightlifting, startHour: 18, startMinute: 0, endHour: 19, endMinute: 0))
        XCTAssertEqual(CompanionIntent.parse("nap between 13.25 and 14.25"), .logActivity(.nap, startHour: 13, startMinute: 25, endHour: 14, endMinute: 25))
        XCTAssertEqual(CompanionIntent.parse("I went to bed at 11pm till 7am"), .logActivity(.sleep, startHour: 23, startMinute: 0, endHour: 7, endMinute: 0))
        XCTAssertEqual(CompanionIntent.parse("worked out 17:00 to 18:00"), .logActivity(.activity, startHour: 17, startMinute: 0, endHour: 18, endMinute: 0))
    }

    func testAlarmWithTwoTimesIsStillTheAlarm() {
        XCTAssertEqual(CompanionIntent.parse("set my alarm to 7:30"), .setAlarm(hour: 7, minute: 30))
    }

    func testDeleting() {
        XCTAssertEqual(CompanionIntent.parse("delete my last nap"), .deleteActivity(.nap))
        XCTAssertEqual(CompanionIntent.parse("remove the last activity"), .deleteActivity(nil))
    }

    func testClockTimes() {
        XCTAssertTrue(CompanionIntent.clockTime("7")! == (7, 0))
        XCTAssertTrue(CompanionIntent.clockTime("23.30")! == (23, 30))
        XCTAssertTrue(CompanionIntent.clockTime("6:15 pm")! == (18, 15))
        XCTAssertNil(CompanionIntent.clockTime("24:00"))
        XCTAssertNil(CompanionIntent.clockTime("13pm"))
    }

    func testReplies() {
        let context = CompanionContext()
        XCTAssertEqual(CompanionReply.reply(to: .logActivity(.sleep, startHour: 23, startMinute: 0, endHour: 7, endMinute: 0), context: context, detail: "23:00–07:00"),
                       "Added sleep: 23:00–07:00. You can change it under My Day.")
        XCTAssertEqual(CompanionReply.reply(to: .deleteActivity(nil), context: context), "I didn't find an activity to remove today.")
    }
}
