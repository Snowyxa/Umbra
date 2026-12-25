import XCTest
@testable import UmbraKit

/// Umbra getting to know one person: light sleepers, late nights, their sports, their first recovery.
/// Made-up numbers in the shape of real nights that were read wrong before.
final class PersonalSleepTests: XCTestCase {
    let calendar = TestSupport.calendar
    /// An athlete: resting 42.
    var settings = ActivityDetector.Settings(restingHeartRate: 42, maxHeartRate: 192)

    func at(_ hour: Int, _ minute: Int = 0, day: Int = 16) -> Date { TestSupport.date(2026, 12, day, hour, minute) }

    /// In bed from 01:00 but can't sleep (53 bpm, stirring every 12 minutes, like the real night), asleep at 03:40 (45), light sleep from 07:00 (53), up at 08:00.
    func night(motion: Bool) -> [MinuteHeartRate] {
        stride(from: 0, to: 11 * 60, by: 1).map { offset in
            let time = at(22, day: 15).addingTimeInterval(Double(offset) * 60)
            let wobble = sin(Double(offset) / 3)
            let bpm = time < at(1) ? 62 + wobble : time < at(3, 40) ? 53 + wobble : time < at(7) ? 45 + wobble : time < at(8) ? 53 + wobble : 72
            return MinuteHeartRate(time: time, bpm: bpm, still: motion ? time >= at(1) && time < at(8) && (time >= at(3, 40) || offset % 12 != 0) : nil)
        }
    }

    func testLyingAwakeForHoursIsNotSleepButLightMorningSleepIs() throws {
        let rests = ActivityDetector.detect(night(motion: true), settings: settings, calendar: calendar).filter(\.kind.isRest)
        XCTAssertEqual(rests.map(\.kind), [.sleep])
        let sleep = try XCTUnwrap(rests.first)
        XCTAssertEqual(sleep.start.timeIntervalSince(at(3, 30)), 0, accuracy: 10 * 60, "At most a normal drift-off before the sure part")
        XCTAssertEqual(sleep.end.timeIntervalSince(at(8)), 0, accuracy: 10 * 60)
    }

    func testAnHourOfLightSleepAtTheStartCounts() throws {
        // Still from 02:39 at 51 bpm, two short stirs, then 43 bpm from 04:10.
        let minutes = (0..<(10 * 60)).map { offset -> MinuteHeartRate in
            let time = at(1).addingTimeInterval(Double(offset) * 60)
            if time < at(2, 39) || time >= at(10) { return MinuteHeartRate(time: time, bpm: 65, still: false) }
            let stirs = (time >= at(3, 40) && time < at(3, 44)) || (time >= at(4, 5) && time < at(4, 10))
            return MinuteHeartRate(time: time, bpm: (time < at(4, 5) ? 51 : 43) + sin(Double(offset) / 3), still: !stirs)
        }
        let sleep = try XCTUnwrap(ActivityDetector.detect(minutes, settings: settings, calendar: calendar).first { $0.kind == .sleep })
        XCTAssertEqual(sleep.start, at(2, 39))
    }

    /// In bed 04:30–11:15 with the heart 8 bpm above its usual sleeping level, stirring 5 minutes out of every `stirEvery`.
    func fastHeartNight(stirEvery: Int) -> [ActivitySummary] {
        let minutes = (0..<(10 * 60)).map { offset -> MinuteHeartRate in
            let time = at(2).addingTimeInterval(Double(offset) * 60)
            if time < at(4, 30) || time >= at(11, 15) { return MinuteHeartRate(time: time, bpm: 65, still: false) }
            let inBed = Int(time.timeIntervalSince(at(4, 30)) / 60)
            return MinuteHeartRate(time: time, bpm: 50 + sin(Double(offset) / 3), still: inBed % stirEvery < stirEvery - 5)
        }
        return ActivityDetector.detect(minutes, settings: settings, calendar: calendar).filter(\.kind.isRest)
    }

    func testANightWithAFasterHeartThanUsualIsStillSleep() throws {
        let rests = fastHeartNight(stirEvery: 60)
        XCTAssertEqual(rests.map(\.kind), [.sleep], "One night, not pieces")
        let sleep = try XCTUnwrap(rests.first)
        XCTAssertEqual(sleep.start.timeIntervalSince(at(4, 30)), 0, accuracy: 10 * 60)
        XCTAssertEqual(sleep.end.timeIntervalSince(at(11, 15)), 0, accuracy: 10 * 60)
    }

    func testLyingAwakeWithAFasterHeartIsNotSleep() {
        XCTAssertEqual(fastHeartNight(stirEvery: 18), [], "Never still for longer than 13 minutes")
    }

    /// Asleep 04:00–10:38, then awake in bed for `awake` minutes, still again for `tail` minutes, then up.
    func morning(awake: Int, tail: Int) throws -> ActivitySummary {
        let minutes = (0..<(9 * 60)).map { offset -> MinuteHeartRate in
            let time = at(3).addingTimeInterval(Double(offset) * 60)
            let woke = at(10, 38), still = woke.addingTimeInterval(Double(awake) * 60), up = still.addingTimeInterval(Double(tail) * 60)
            if time < at(4) || time >= up { return MinuteHeartRate(time: time, bpm: 70, still: false) }
            return MinuteHeartRate(time: time, bpm: 44 + sin(Double(offset) / 3), still: time < woke || time >= still)
        }
        return try XCTUnwrap(ActivityDetector.detect(minutes, settings: settings, calendar: calendar).first { $0.kind == .sleep })
    }

    func testAShortStillMomentAfterWakingUpIsNotSleep() throws {
        XCTAssertEqual(try morning(awake: 16, tail: 7).end, at(10, 38))
    }

    func testFallingAsleepAgainStillCounts() throws {
        XCTAssertGreaterThan(try morning(awake: 11, tail: 27).end, at(11, 10), "Half an hour more sleep")
        XCTAssertGreaterThan(try morning(awake: 5, tail: 10).end, at(10, 48), "A short stir isn't waking up")
    }

    func testWithoutMotionOnlyTheSurePartCounts() throws {
        let sleep = try XCTUnwrap(ActivityDetector.detect(night(motion: false), settings: settings, calendar: calendar).first { $0.kind == .sleep })
        XCTAssertEqual(sleep.start.timeIntervalSince(at(3, 40)), 0, accuracy: 10 * 60)
        XCTAssertEqual(sleep.end.timeIntervalSince(at(7)), 0, accuracy: 10 * 60)
    }

    func testLateSleeperGetsSleepNotANap() {
        let morning = stride(from: 0, to: 6 * 60, by: 1).map { offset -> MinuteHeartRate in
            let time = at(5).addingTimeInterval(Double(offset) * 60)
            let asleep = time >= at(6, 30) && time < at(9)
            return MinuteHeartRate(time: time, bpm: asleep ? 44 : 75, still: asleep)
        }
        func kinds() -> [ActivitySummary.Kind] {
            ActivityDetector.detect(morning, settings: settings, calendar: calendar).filter(\.kind.isRest).map(\.kind)
        }
        XCTAssertEqual(kinds(), [.nap])
        settings.habits = SleepHabits(bed: 11 * 60, wake: 18 * 60)
        XCTAssertEqual(kinds(), [.sleep])
    }

    func testHabitsNeedFourNightsAndCrossMidnight() throws {
        func nights(_ count: Int) -> [DaySummary] {
            (0..<count).map { back in
                let bed = at(back % 2 == 0 ? 0 : 1, 30, day: 16 - back)
                return DaySummary(day: DayKey(year: 2026, month: 12, day: 16 - back),
                                  sleep: SleepDetail(bedtime: bed, wakeTime: bed.addingTimeInterval(8 * 3600), inBedMinutes: 480,
                                                     asleepMinutes: 450, latencyMinutes: 10, awakeMinutes: 20, disturbances: 1))
            }
        }
        XCTAssertNil(SleepHabits.learn(nights(3), calendar: calendar))
        let habits = try XCTUnwrap(SleepHabits.learn(nights(5), calendar: calendar))
        XCTAssertEqual(habits, SleepHabits(bed: 6 * 60 + 30, wake: 14 * 60 + 30))
        XCTAssertTrue(habits.isUsualSleepTime(at(23, day: 15), calendar: calendar))
        XCTAssertFalse(habits.isUsualSleepTime(at(20, day: 15), calendar: calendar))
    }

    func testDreamingWithAStillWristIsNotAwake() {
        let start = at(0)
        // 10 minutes of REM-like 58 bpm in a 45 bpm night.
        func detail(still: Bool?) -> SleepDetail {
            let minutes = (0..<420).map {
                MinuteHeartRate(time: start.addingTimeInterval(Double($0) * 60), bpm: (300..<310).contains($0) ? 58 : 45, still: still)
            }
            return SleepAnalysis.analyze(minutes: minutes, start: start, end: start.addingTimeInterval(420 * 60))
        }
        XCTAssertEqual(detail(still: true).awakeMinutes, 0)
        XCTAssertEqual(detail(still: nil).awakeMinutes, 10)
    }
}

final class PersonalHeartTests: XCTestCase {
    func testBeatFilterFollowsANewHeartRate() {
        // Awake at 75 bpm, then asleep at 45: the filter used to throw away everything after the change.
        let awake = Array(repeating: 800.0, count: 50)
        let asleep = (0..<500).map { $0 % 2 == 0 ? 1300.0 : 1400.0 }
        let clean = HeartRateVariability.clean(awake + asleep)
        XCTAssertEqual(clean.count, 550)
        // Glitches that don't agree with each other still go.
        XCTAssertEqual(HeartRateVariability.clean([1000, 400, 1900, 700, 1010]), [1000, 1010])
    }

    func testNightHRVIsTheMiddleOfFiveMinuteWindows() throws {
        let start = Date(timeIntervalSinceReferenceDate: 300 * 1_000_000)
        // An hour of 40 ms, with one wild window of 200 ms.
        let readings = (0..<3600).map { second -> HeartReading in
            let swing = (600..<900).contains(second) ? 200 : 40
            return HeartReading(time: start.addingTimeInterval(Double(second)), bpm: 50, rrMs: [second % 2 == 0 ? 1200 : 1200 + swing])
        }
        XCTAssertEqual(try XCTUnwrap(HeartRateVariability.night(readings)), 40, accuracy: 0.001)
        XCTAssertNil(HeartRateVariability.night(Array(readings.prefix(900))), "Under half an hour says too little")
    }

    /// Two calm stretches with the same heart rate: which one counted used to be chance, so the number could change by itself.
    func testCalmestAwakeStretchIsTheEarliestOfEquals() throws {
        let start = Date(timeIntervalSinceReferenceDate: 300 * 1_000_000)
        let readings = (0..<1800).map { second -> HeartReading in
            let swing = 20 + 10 * (second / 300)
            return HeartReading(time: start.addingTimeInterval(Double(second)), bpm: 60, rrMs: [second % 2 == 0 ? 1000 : 1000 + swing])
        }
        XCTAssertEqual(try XCTUnwrap(HeartRateVariability.calmest(readings)), 20, accuracy: 0.001)
    }

    func testSlowBloodPressureWaveIsNotBreathing() throws {
        var gaps: [Double] = []
        var time = 0.0
        while time < 900 {
            let gap = 1000 + 40 * sin(2 * .pi * 15 / 60 * time) + 90 * sin(2 * .pi * 0.096 * time)
            gaps.append(gap)
            time += gap / 1000
        }
        XCTAssertEqual(try XCTUnwrap(Breathing.rate(intervalsMs: gaps)), 15, accuracy: 0.6)
    }

    func testABloodPressureWaveWithItsOwnTopIsNotBreathing() throws {
        // 6.6 a minute and stronger than the breathing: real nights had this, and it was read as 6 breaths a minute.
        var gaps: [Double] = []
        var time = 0.0
        while time < 900 {
            let gap = 1000 + 40 * sin(2 * .pi * 13 / 60 * time) + 60 * sin(2 * .pi * 0.11 * time)
            gaps.append(gap)
            time += gap / 1000
        }
        XCTAssertEqual(try XCTUnwrap(Breathing.rate(intervalsMs: gaps)), 13, accuracy: 0.6)
    }

    func testEarlyBaselineIsCarefulThenBecomesYours() throws {
        XCTAssertNil(HRVReadiness.earlyBaseline([], typicalSpread: 2.5))
        let one = try XCTUnwrap(HRVReadiness.earlyBaseline([40], typicalSpread: 2.5))
        XCTAssertEqual(one.mean, 40)
        XCTAssertEqual(one.standardDeviation, 2.5 * 2.0.squareRoot(), accuracy: 1e-9)
        let steady = try XCTUnwrap(HRVReadiness.earlyBaseline((0..<30).map { $0 % 2 == 0 ? 39 : 41 }, typicalSpread: 2.5))
        XCTAssertLessThan(steady.standardDeviation, 1.5, "After a month your own spread counts")
    }

    func testRecoveryStartsOnTheSecondNightAndSaysItIsEarly() throws {
        let calendar = FakeDay.calendar
        let samples = FakeDay.samples()
        let minutes = MinuteHeartRate.from(samples)
        func build(_ history: [DaySummary]) throws -> DaySummary {
            let input = DayBuilder.Inputs(day: FakeDay.wakeDay, minutes: minutes, samples: samples,
                                          activities: ActivityDetector.detect(minutes, settings: FakeDay.settings, calendar: calendar),
                                          profile: UserProfile(), baselineSleepHours: 8, history: history, now: FakeDay.at(16, 22))
            return try XCTUnwrap(DayBuilder.build(input, calendar: calendar))
        }
        let first = try build([])
        XCTAssertNil(first.recovery)
        XCTAssertEqual(DashboardState.make(from: first, locale: TestSupport.english).recoveryNote, "Recovery is calibrating: 1 of 4 nights. It starts after your next one")

        func earlier(_ count: Int) -> [DaySummary] {
            (1...count).map {
                DaySummary(day: FakeDay.wakeDay.adding(days: -$0, calendar: calendar), sleepPerformance: 100, hrv: 40, restingHeartRate: 51)
            }
        }
        let second = try build(earlier(1))
        XCTAssertEqual(try XCTUnwrap(second.recovery), 50, accuracy: 15, "The same night twice is an average day")
        XCTAssertEqual(second.recoveryNights, 1)
        XCTAssertEqual(DashboardState.make(from: second, locale: TestSupport.english).recoveryNote, "Recovery is calibrating: 2 of 4 nights")
        XCTAssertNil(second.recoveryZone, "Grey until it knows you")
        XCTAssertNotNil(try build(earlier(3)).recoveryZone, "The fourth night")
        XCTAssertNil(DashboardState.make(from: try build(earlier(3)), locale: TestSupport.english).recoveryNote)
    }

    func testHoursOfSleepLeaveOutTimeAwake() throws {
        let start = TestSupport.date(2026, 12, 16, 0)
        // 8 hours in bed, awake 03:00–04:00.
        let minutes = (0..<480).map { MinuteHeartRate(time: start.addingTimeInterval(Double($0) * 60), bpm: (180..<240).contains($0) ? 75 : 50) }
        let sleep = ActivitySummary(id: "s", kind: .sleep, start: start, end: start.addingTimeInterval(480 * 60), strain: 0,
                                    averageHeartRate: 53, maxHeartRate: 75, calories: 0, wasAutoDetected: true)
        let input = DayBuilder.Inputs(day: FakeDay.wakeDay, minutes: minutes, samples: [], activities: [sleep], profile: UserProfile(),
                                      baselineSleepHours: 8, history: [], now: FakeDay.at(16, 12))
        let day = try XCTUnwrap(DayBuilder.build(input, calendar: TestSupport.calendar))
        XCTAssertEqual(try XCTUnwrap(day.sleepHours), 7, accuracy: 0.05)
        XCTAssertLessThan(try XCTUnwrap(day.sleepPerformance), 90)
        // Max 192 ÷ (50 × 1.15): not the sky-high number a sleeping heart rate would give.
        XCTAssertEqual(try XCTUnwrap(day.vo2Max), 51, accuracy: 1)
    }
}

final class PersonalActivityTests: XCTestCase {
    let calendar = TestSupport.calendar
    let settings = ActivityLabeler.Settings(restingHeartRate: 45, maxHeartRate: 192)

    func session(_ kind: ActivitySummary.Kind, day: Int, hour: Int, minutes: Int, average: Int, max: Int, motion: Double?, auto: Bool = false) -> ActivitySummary {
        let start = TestSupport.date(2026, 12, day, hour)
        return ActivitySummary(id: "\(kind)-\(day)-\(hour)", kind: kind, start: start, end: start.addingTimeInterval(Double(minutes) * 60),
                               strain: 10, averageHeartRate: average, maxHeartRate: max, calories: 0, wasAutoDetected: auto, averageMotion: motion)
    }

    func label(_ activity: ActivitySummary, _ examples: [ActivitySummary]) -> ActivitySummary.Kind {
        ActivityLabeler.label([activity], examples: examples, plan: .empty, settings: settings, calendar: calendar)[0].kind
    }

    var tennis: [ActivitySummary] { [5, 12, 13].map { session(.tennis, day: $0, hour: 10, minutes: 90, average: 140, max: 175, motion: 0.9) } }

    func testTennisIsRecognisedOnAnotherDayAndHour() {
        XCTAssertEqual(label(session(.activity, day: 16, hour: 19, minutes: 85, average: 138, max: 172, motion: 0.95, auto: true), tennis), .tennis)
    }

    func testSameHeartRateWithAnotherMovementIsNotTennis() {
        XCTAssertEqual(label(session(.activity, day: 19, hour: 10, minutes: 90, average: 140, max: 175, motion: 0.3, auto: true), tennis), .activity)
    }

    func testBikingToSchoolAndCyclingAsSportStayApart() {
        let rides = [14, 15, 16].map { session(.biking, day: $0, hour: 8, minutes: 15, average: 115, max: 136, motion: 0.44) }
            + [6, 13].map { session(.cycling, day: $0, hour: 14, minutes: 90, average: 150, max: 178, motion: 0.4) }
        XCTAssertEqual(label(session(.activity, day: 17, hour: 8, minutes: 17, average: 112, max: 133, motion: 0.42, auto: true), rides), .biking)
        XCTAssertEqual(label(session(.activity, day: 20, hour: 14, minutes: 100, average: 148, max: 180, motion: 0.41, auto: true), rides), .cycling)
        XCTAssertEqual(ActivitySummary.Kind.find(in: "biked to school"), .biking)
        XCTAssertEqual(ActivitySummary.Kind.find(in: "went cycling"), .cycling)
    }

    func testMotionNeedsHalfTheSessionRecorded() throws {
        let start = TestSupport.date(2026, 12, 16, 8)
        let body = (0..<400).map { BodySample(time: start.addingTimeInterval(Double($0)), motion: 0.5, gravity: (0, 0, 1), skinTemperature: nil) }
        XCTAssertEqual(try XCTUnwrap(ActivityLabeler.motion(from: start, to: start.addingTimeInterval(600), body: body)), 0.5, accuracy: 0.001)
        XCTAssertNil(ActivityLabeler.motion(from: start, to: start.addingTimeInterval(1200), body: body))
    }

    func testStatsTableShowsWhatTheDashboardShows() {
        var day = DaySummary(day: DayKey(year: 2026, month: 12, day: 16), recovery: 45, sleepHours: 6.5, hrv: 96)
        day.activities = [session(.biking, day: 16, hour: 8, minutes: 15, average: 115, max: 136, motion: nil)]
        var older = day
        older.day = DayKey(year: 2026, month: 12, day: 15)
        older.recovery = nil
        var demo = day
        demo.isDemo = true
        let lines = DayStats.csv([day, older, demo], calendar: calendar).split(separator: "\n").map(String.init)
        XCTAssertEqual(lines.count, 3, "A header and two real days")
        let header = lines[0].components(separatedBy: ","), first = lines[1].components(separatedBy: ","), last = lines[2].components(separatedBy: ",")
        XCTAssertEqual(first.count, header.count)
        XCTAssertEqual(first[0], "2026-12-15", "Oldest first")
        func value(_ name: String, _ row: [String]) -> String? { header.firstIndex(of: name).map { row[$0] } }
        XCTAssertEqual(value("Recovery (%)", last), "45")
        XCTAssertEqual(value("Recovery (%)", first), "", "Unknown stays empty")
        XCTAssertEqual(value("Time asleep (min)", last), "390")
        XCTAssertEqual(value("Activities", last), "Biking 08:00 15 min avg 115 strain 10")
    }
}
