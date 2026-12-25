import XCTest
@testable import UmbraKit

/// The new day starts after your night, not at midnight.
final class DayTurnTests: XCTestCase {
    let calendar = TestSupport.calendar
    let tuesday = DayKey(year: 2026, month: 12, day: 22)
    let wednesday = DayKey(year: 2026, month: 12, day: 23)

    func at(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date { TestSupport.date(2026, 12, day, hour, minute) }

    func activity(_ kind: ActivitySummary.Kind, _ start: Date, _ end: Date, auto: Bool = true) -> ActivitySummary {
        ActivitySummary(id: "\(kind)-\(start.timeIntervalSinceReferenceDate)", kind: kind, start: start, end: end, strain: 0,
                        averageHeartRate: 50, maxHeartRate: 60, calories: 0, wasAutoDetected: auto)
    }

    func today(_ now: Date, night: ActivitySummary? = nil, lastReading: Date? = nil, previous: Bool = true, habits: SleepHabits? = nil) -> DayKey {
        DayTurn.today(now: now, night: night, lastReading: lastReading, previousHasData: previous, habits: habits, calendar: calendar)
    }

    // MARK: When the page turns

    func testMidnightDoesNotTurnThePage() {
        XCTAssertEqual(today(at(22, 23, 59)), tuesday)
        XCTAssertEqual(today(at(23, 0, 1)), tuesday)
        XCTAssertEqual(today(at(23, 3, 30)), tuesday)
    }

    func testStaysWhileAsleepAndTurnsOnceUp() {
        let night = activity(.sleep, at(23, 0), at(23, 7))
        XCTAssertEqual(today(at(23, 7, 1), night: night, lastReading: at(23, 7)), tuesday, "Still asleep")
        XCTAssertEqual(today(at(23, 7, 10), night: night, lastReading: at(23, 7, 10)), tuesday)
        XCTAssertEqual(today(at(23, 7, 20), night: night, lastReading: at(23, 7, 20)), wednesday)
    }

    func testAShortWakeUpInTheNightIsNotTheMorning() {
        let firstHalf = activity(.sleep, at(22, 23, 30), at(23, 2))
        XCTAssertEqual(today(at(23, 2, 25), night: firstHalf, lastReading: at(23, 2, 25)), tuesday)
        XCTAssertEqual(today(at(23, 3, 40), night: firstHalf, lastReading: at(23, 3, 40)), wednesday, "Really up after a short night")
    }

    func testWaitsForTheBandToSendTheRestOfTheNight() {
        // The phone lost the band at 04:00. At 08:00 that isn't "awake for four hours".
        let partOfIt = activity(.sleep, at(23, 0), at(23, 4))
        XCTAssertEqual(today(at(23, 8), night: partOfIt, lastReading: at(23, 4)), tuesday)
    }

    func testANightYouTypedInTurnsThePageAtOnce() {
        XCTAssertEqual(today(at(23, 7, 1), night: activity(.sleep, at(23, 0), at(23, 7), auto: false)), wednesday)
    }

    func testWithoutANightItTurnsAtNoonOrAfterYourUsualWakeTime() {
        XCTAssertEqual(today(at(23, 11, 59)), tuesday)
        XCTAssertEqual(today(at(23, 12)), wednesday)
        // Usually sleeps 04:00–12:00.
        let late = SleepHabits(bed: 10 * 60, wake: 18 * 60)
        XCTAssertEqual(today(at(23, 13), habits: late), tuesday)
        XCTAssertEqual(today(at(23, 14), habits: late), wednesday)
    }

    func testSleepingInPastNoonKeepsThePage() {
        let night = activity(.sleep, at(23, 5), at(23, 12, 30))
        XCTAssertEqual(today(at(23, 12, 31), night: night, lastReading: at(23, 12, 30)), tuesday)
        XCTAssertEqual(today(at(23, 18), night: night, lastReading: at(23, 17, 59)), wednesday, "Never stuck")
    }

    // MARK: With Umbra open

    func open(_ now: Date, night: ActivitySummary? = nil, lastReading: Date? = nil, slept: Int = 0, habits: SleepHabits? = nil) -> DayKey {
        DayTurn.today(now: now, night: night, lastReading: lastReading, previousHasData: true, habits: habits,
                      isOpen: true, sleptMinutes: slept, calendar: calendar)
    }

    func testOpeningUmbraInBedShowsTheNewDay() {
        // Awake but lying still: the band's sleep runs right up to now.
        let night = activity(.sleep, at(23, 3), at(23, 10, 50))
        XCTAssertEqual(today(at(23, 10, 50), night: night, lastReading: at(23, 10, 50)), tuesday, "In the background it waits")
        XCTAssertEqual(open(at(23, 10, 50), night: night, lastReading: at(23, 10, 50)), wednesday)
        // The minute that is still being recorded ends a little after now.
        XCTAssertEqual(open(at(23, 10, 49), night: night, lastReading: at(23, 10, 49)), wednesday)
    }

    func testOpeningUmbraBeforeTheWholeNightIsInShowsTheNewDay() {
        let partOfIt = activity(.sleep, at(23, 0), at(23, 4))
        XCTAssertEqual(open(at(23, 8), night: partOfIt, lastReading: at(23, 4)), wednesday)
    }

    func testOpeningUmbraInTheMorningWithoutANight() {
        let late = SleepHabits(bed: 10 * 60, wake: 18 * 60)
        XCTAssertEqual(open(at(23, 8, 59)), tuesday)
        XCTAssertEqual(open(at(23, 9)), wednesday)
        XCTAssertEqual(open(at(23, 9), habits: late), wednesday, "Also for a late sleeper: the screen is on, so you're up")
    }

    func testOpeningUmbraBeforeBedOrInAShortBreakKeepsTheEvening() {
        XCTAssertEqual(open(at(23, 0, 30)), tuesday)
        XCTAssertEqual(open(at(23, 2, 5), night: activity(.sleep, at(22, 23, 30), at(23, 2)), lastReading: at(23, 2, 5)), tuesday)
    }

    /// 29 March 2026: the clock goes from 02:00 to 03:00, so 09:00 is only eight hours after midnight.
    func testNineOClockIsNineOClockWhenSummerTimeStarts() {
        var brussels = calendar
        brussels.timeZone = TimeZone(identifier: "Europe/Brussels")!
        func day(_ hour: Int, _ minute: Int) -> DayKey {
            DayTurn.today(now: TestSupport.date(2026, 3, 29, hour, minute, timeZone: brussels.timeZone), night: nil, lastReading: nil,
                          previousHasData: true, habits: nil, isOpen: true, calendar: brussels)
        }
        XCTAssertEqual(day(8, 59), DayKey(year: 2026, month: 3, day: 28))
        XCTAssertEqual(day(9, 0), DayKey(year: 2026, month: 3, day: 29))
    }

    func testANightInPiecesCountsAsOne() {
        let pieces = [activity(.sleep, at(23, 0), at(23, 2)), activity(.sleep, at(23, 4), at(23, 6)),
                      activity(.nap, at(23, 7), at(23, 7, 40)), activity(.sleep, at(22, 1), at(22, 8))]
        let slept = DayTurn.sleptMinutes(in: pieces, endingOn: wednesday, calendar: calendar)
        XCTAssertEqual(slept, 240, "Only the sleep that ends today")
        XCTAssertEqual(open(at(23, 6, 5), night: pieces[0], lastReading: at(23, 6, 5), slept: slept), wednesday)
    }

    func testNothingRecordedYesterdayFollowsTheClock() {
        XCTAssertEqual(today(at(23, 0, 1), previous: false), wednesday)
    }

    // MARK: What counts for which day

    func testALateNightBelongsToTheEveningBefore() {
        let found = [activity(.sleep, at(22, 1), at(22, 9)), activity(.sleep, at(23, 3), at(23, 11))]
        let first = DayWindow.make(day: tuesday, activities: found, isOpen: false, calendar: calendar)
        XCTAssertEqual(first.start, at(22, 1))
        XCTAssertEqual(first.end, at(23, 3))
        let second = DayWindow.make(day: wednesday, activities: found, isOpen: false, calendar: calendar)
        XCTAssertEqual(second.start, first.end, "No minute lost or counted twice")
    }

    func testBedBeforeMidnightOrNoSleepFallsBackToMidnight() {
        let early = [activity(.sleep, at(22, 23), at(23, 7))]
        XCTAssertEqual(DayWindow.make(day: tuesday, activities: early, isOpen: false, calendar: calendar).end, at(23, 0))
        XCTAssertEqual(DayWindow.make(day: wednesday, activities: early, isOpen: false, calendar: calendar).start, at(23, 0))
        XCTAssertEqual(DayWindow.make(day: tuesday, activities: [], isOpen: false, calendar: calendar), .clock(tuesday, calendar: calendar))
    }

    func testALateSessionIsLoggedForTheEveningOnScreen() {
        func logged(_ now: Date, _ today: DayKey) -> Date { DayTurn.logDate(now: now, today: today, calendar: calendar) }
        XCTAssertEqual(logged(at(23, 0, 30), tuesday), at(22, 23, 59), "Stretching at 00:30 counts for the evening")
        XCTAssertEqual(logged(at(23, 0, 30), wednesday), at(23, 0, 30), "The page has already turned")
        XCTAssertEqual(logged(at(22, 20), tuesday), at(22, 20))
        XCTAssertEqual(logged(at(23, 10), tuesday), at(23, 10), "A morning session is never moved back")
    }

    func testAnAfternoonSleepDoesNotSplitTheDay() {
        let afternoon = [activity(.sleep, at(23, 14), at(23, 18))]
        XCTAssertEqual(DayWindow.make(day: wednesday, activities: afternoon, isOpen: false, calendar: calendar).start, at(23, 0))
    }

    func testTheOpenDayKeepsCountingPastMidnight() {
        let open = DayWindow.make(day: tuesday, activities: [], isOpen: true, calendar: calendar)
        XCTAssertTrue(open.contains(activity(.tennis, at(23, 0, 30), at(23, 1, 30)), calendar: calendar))
    }

    func testStrainAfterMidnightCountsOnceForTheEveningBefore() throws {
        // Quiet from 12:00, a hard hour at 00:30, asleep 03:00–11:00.
        let minutes = (0..<(24 * 60)).map { offset -> MinuteHeartRate in
            let time = at(22, 12).addingTimeInterval(Double(offset) * 60)
            let bpm = time >= at(23, 0, 30) && time < at(23, 1, 30) ? 160.0 : time >= at(23, 3) && time < at(23, 11) ? 50 : 65
            return MinuteHeartRate(time: time, bpm: bpm)
        }
        let found = [activity(.tennis, at(23, 0, 30), at(23, 1, 30)), activity(.sleep, at(23, 3), at(23, 11))]
        func build(_ day: DayKey) throws -> DaySummary {
            var input = DayBuilder.Inputs(day: day, minutes: minutes, samples: [], activities: found, profile: UserProfile(),
                                          baselineSleepHours: 8, history: [], now: at(23, 12))
            input.window = DayWindow.make(day: day, activities: found, isOpen: false, calendar: calendar)
            return try XCTUnwrap(DayBuilder.build(input, calendar: calendar))
        }
        let evening = try build(tuesday), morning = try build(wednesday)
        XCTAssertGreaterThan(try XCTUnwrap(evening.dayStrain), 8)
        XCTAssertEqual(evening.activities.map(\.kind), [.tennis])
        XCTAssertLessThan(try XCTUnwrap(morning.dayStrain), 1)
        XCTAssertEqual(morning.activities.map(\.kind), [.sleep])
    }
}
