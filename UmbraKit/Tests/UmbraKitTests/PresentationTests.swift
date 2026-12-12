import XCTest
@testable import UmbraKit

final class DayNavigatorTests: XCTestCase {
    let calendar = TestSupport.calendar
    let today = DayKey(year: 2026, month: 12, day: 12)

    func testStartsOnToday() {
        let navigator = DayNavigator(today: today)
        XCTAssertTrue(navigator.isShowingToday)
        XCTAssertFalse(navigator.canGoForward)
        XCTAssertEqual(navigator.title(calendar: calendar, locale: TestSupport.english), "TODAY")
    }

    func testArrowsMoveBetweenDays() {
        var navigator = DayNavigator(today: today)
        navigator.goBack(calendar: calendar)
        XCTAssertEqual(navigator.title(calendar: calendar, locale: TestSupport.english), "YESTERDAY")
        XCTAssertTrue(navigator.canGoForward)
        navigator.goBack(calendar: calendar)
        XCTAssertEqual(navigator.title(calendar: calendar, locale: TestSupport.english), "THU, DEC 10")
        navigator.goForward(calendar: calendar)
        navigator.goForward(calendar: calendar)
        XCTAssertTrue(navigator.isShowingToday)
    }

    func testCannotGoIntoTheFuture() {
        var navigator = DayNavigator(today: today)
        navigator.goForward(calendar: calendar)
        XCTAssertEqual(navigator.selected, today)
        navigator.select(DayKey(year: 2027, month: 1, day: 1))
        XCTAssertEqual(navigator.selected, today)
        XCTAssertEqual(DayNavigator(today: today, selected: DayKey(year: 2030, month: 1, day: 1)).selected, today)
    }

    func testOlderYearShowsTheYear() {
        var navigator = DayNavigator(today: today)
        navigator.select(DayKey(year: 2025, month: 12, day: 31))
        XCTAssertEqual(navigator.title(calendar: calendar, locale: TestSupport.english), "DEC 31, 2025")
    }

    func testMidnightFollowsWhenOnToday() {
        var navigator = DayNavigator(today: today)
        navigator.updateToday(DayKey(year: 2026, month: 12, day: 13))
        XCTAssertEqual(navigator.selected, DayKey(year: 2026, month: 12, day: 13))
    }

    func testMidnightKeepsAPastDay() {
        var navigator = DayNavigator(today: today)
        navigator.select(DayKey(year: 2026, month: 12, day: 1))
        navigator.updateToday(DayKey(year: 2026, month: 12, day: 13))
        XCTAssertEqual(navigator.selected, DayKey(year: 2026, month: 12, day: 1))
    }
}

final class MonthGridTests: XCTestCase {
    func testDecember2026StartingMonday() {
        let weeks = MonthGrid.weeks(for: DayKey(year: 2026, month: 12, day: 12), calendar: TestSupport.calendar)
        XCTAssertEqual(weeks.count, 5)
        XCTAssertTrue(weeks.allSatisfy { $0.count == 7 })
        XCTAssertNil(weeks[0][0])
        XCTAssertEqual(weeks[0][1], DayKey(year: 2026, month: 12, day: 1))
        XCTAssertEqual(weeks[4][3], DayKey(year: 2026, month: 12, day: 31))
        XCTAssertNil(weeks[4][4])
        XCTAssertEqual(weeks.flatMap { $0 }.compactMap { $0 }.count, 31)
    }

    func testDecember2026StartingSunday() {
        var calendar = TestSupport.calendar
        calendar.firstWeekday = 1
        let weeks = MonthGrid.weeks(for: DayKey(year: 2026, month: 12, day: 1), calendar: calendar)
        XCTAssertNil(weeks[0][1])
        XCTAssertEqual(weeks[0][2], DayKey(year: 2026, month: 12, day: 1))
    }

    func testWeekdaySymbolsFollowFirstWeekday() {
        XCTAssertEqual(MonthGrid.weekdaySymbols(calendar: TestSupport.calendar), ["M", "T", "W", "T", "F", "S", "S"])
        var sundayFirst = TestSupport.calendar
        sundayFirst.firstWeekday = 1
        XCTAssertEqual(MonthGrid.weekdaySymbols(calendar: sundayFirst).first, "S")
    }

    func testMonthTitle() {
        XCTAssertEqual(MonthGrid.title(for: DayKey(year: 2026, month: 12, day: 12), calendar: TestSupport.calendar, locale: TestSupport.english), "DECEMBER 2026")
    }
}

final class FormatTests: XCTestCase {
    func testPercent() {
        XCTAssertEqual(Format.percent(73.4), "73%")
        XCTAssertEqual(Format.percent(73.6), "74%")
        XCTAssertEqual(Format.percent(nil), "—")
    }

    func testOneDecimal() {
        XCTAssertEqual(Format.oneDecimal(12.46), "12.5")
        XCTAssertEqual(Format.oneDecimal(12.0), "12.0")
        XCTAssertEqual(Format.oneDecimal(0.04), "0.0")
        XCTAssertEqual(Format.oneDecimal(-1.26), "-1.3")
        XCTAssertEqual(Format.oneDecimal(nil), "—")
    }

    func testHoursMinutes() {
        XCTAssertEqual(Format.hoursMinutes(7.55), "7:33")
        XCTAssertEqual(Format.hoursMinutes(0.5), "0:30")
        XCTAssertEqual(Format.hoursMinutes(8), "8:00")
        XCTAssertEqual(Format.hoursMinutes(-1), "—")
        XCTAssertEqual(Format.hoursMinutes(nil), "—")
    }

    func testIntegerUsesLocaleGrouping() {
        XCTAssertEqual(Format.integer(8412, locale: Locale(identifier: "en_US")), "8,412")
        XCTAssertEqual(Format.integer(8412, locale: Locale(identifier: "nl_NL")), "8.412")
        XCTAssertEqual(Format.integer(nil, locale: Locale(identifier: "en_US")), "—")
    }

    func testClock() {
        let utc = TestSupport.utc
        XCTAssertEqual(Format.clock(TestSupport.date(2026, 12, 12, 23, 11), timeZone: utc, uses24Hour: true), "23:11")
        XCTAssertEqual(Format.clock(TestSupport.date(2026, 12, 12, 9, 5), timeZone: utc, uses24Hour: true), "09:05")
        XCTAssertEqual(Format.clock(TestSupport.date(2026, 12, 12, 23, 11), timeZone: utc, uses24Hour: false), "11:11 PM")
        XCTAssertEqual(Format.clock(TestSupport.date(2026, 12, 12, 0, 5), timeZone: utc, uses24Hour: false), "12:05 AM")
        XCTAssertEqual(Format.clock(TestSupport.date(2026, 12, 12, 12, 0), timeZone: utc, uses24Hour: false), "12:00 PM")
        XCTAssertEqual(Format.clock(nil, timeZone: utc, uses24Hour: true), "—")
    }

    func testClockUsesTheGivenTimeZone() {
        let amsterdam = TimeZone(identifier: "Europe/Amsterdam")!
        XCTAssertEqual(Format.clock(TestSupport.date(2026, 12, 12, 15, 28), timeZone: amsterdam, uses24Hour: true), "16:28")
    }
}

final class BatteryIndicatorTests: XCTestCase {
    func testLevels() {
        let full = BatteryIndicator(percent: 73.4, isCharging: false)
        XCTAssertEqual(full.fill, 0.734, accuracy: 1e-9)
        XCTAssertEqual(full.label, "73%")
        XCTAssertEqual(full.level, .high)
        XCTAssertEqual(BatteryIndicator(percent: 35, isCharging: false).level, .medium)
        XCTAssertEqual(BatteryIndicator(percent: 15, isCharging: true).level, .low)
        XCTAssertTrue(BatteryIndicator(percent: 15, isCharging: true).isCharging)
    }

    func testUnknownAndOutOfRange() {
        let unknown = BatteryIndicator(percent: nil, isCharging: false)
        XCTAssertEqual(unknown.level, .unknown)
        XCTAssertEqual(unknown.label, "—")
        XCTAssertEqual(unknown.fill, 0)
        XCTAssertEqual(BatteryIndicator(percent: 120, isCharging: false).fill, 1)
    }
}

final class DashboardStateTests: XCTestCase {
    let english = Locale(identifier: "en_US")

    func testEmptyDayShowsDashes() {
        let state = DashboardState.make(from: nil, locale: english)
        XCTAssertFalse(state.hasData)
        XCTAssertEqual(state.rings.map(\.value), ["—", "—", "—"])
        XCTAssertEqual(state.rings.map(\.fraction), [0, 0, 0])
        XCTAssertEqual(state.stats.count, 6)
        XCTAssertTrue(state.stats.allSatisfy { $0.value == "—" })
        XCTAssertEqual(state.sleepLine, "No sleep recorded")
    }

    func testFullDay() {
        let summary = DaySummary(
            day: DayKey(year: 2026, month: 12, day: 12),
            recovery: 72,
            dayStrain: 10.5,
            sleepPerformance: 88,
            sleepHours: 7.5,
            sleepNeedHours: 8.25,
            hrv: 64.6,
            restingHeartRate: 52.2,
            respiratoryRate: 14.84,
            steps: 8412,
            calories: 2480.4,
            vo2Max: 53.4
        )
        let state = DashboardState.make(from: summary, locale: english)
        XCTAssertTrue(state.hasData)
        XCTAssertFalse(state.isDemo)
        XCTAssertEqual(state.rings.map(\.title), ["SLEEP", "RECOVERY", "STRAIN"])
        XCTAssertEqual(state.rings.map(\.value), ["88%", "72%", "10.5"])
        XCTAssertEqual(state.rings[0].fraction, 0.88, accuracy: 1e-9)
        XCTAssertEqual(state.rings[2].fraction, 0.5, accuracy: 1e-9)
        XCTAssertEqual(state.rings[1].kind, .recovery(.green))
        XCTAssertEqual(state.stats.map(\.value), ["65", "52", "14.8", "8,412", "2,480", "53"])
        XCTAssertEqual(state.sleepLine, "7:30 of 8:15 needed")
    }

    func testPartialDayKeepsDashesForMissingNumbers() {
        let summary = DaySummary(day: DayKey(year: 2026, month: 12, day: 12), dayStrain: 25, sleepHours: 6)
        let state = DashboardState.make(from: summary, locale: english)
        XCTAssertEqual(state.rings.map(\.value), ["—", "—", "25.0"])
        XCTAssertEqual(state.rings[2].fraction, 1)
        XCTAssertEqual(state.rings[1].kind, .recovery(nil))
        XCTAssertEqual(state.sleepLine, "6:00 asleep")
    }
}

final class SleepCardStateTests: XCTestCase {
    func testCardShowsSundownBedtimeAndAlarm() {
        let card = SleepCardState.make(
            sundown: TestSupport.date(2026, 12, 12, 16, 28, 43),
            alarm: TestSupport.date(2026, 12, 13, 7, 0),
            alarmIsOn: true,
            needHours: 8,
            goal: .perform,
            timeZone: TestSupport.utc,
            uses24Hour: true
        )
        XCTAssertEqual(card.sundown, "16:28")
        XCTAssertEqual(card.bedtime, "23:11")
        XCTAssertEqual(card.alarmMode, "Exact time")
        XCTAssertEqual(card.alarmTime, "07:00")
    }

    func testAlarmOffAndMissingData() {
        let card = SleepCardState.make(sundown: nil, alarm: nil, alarmIsOn: false, needHours: nil, goal: .peak, timeZone: TestSupport.utc, uses24Hour: true)
        XCTAssertEqual(card.sundown, "—")
        XCTAssertEqual(card.bedtime, "—")
        XCTAssertEqual(card.alarmMode, "Alarm off")
        XCTAssertEqual(card.alarmTime, "—")
        XCTAssertFalse(card.alarmIsOn)
    }
}

final class DemoDataTests: XCTestCase {
    let calendar = TestSupport.calendar

    func testSameDayGivesSameNumbers() {
        let day = DayKey(year: 2026, month: 12, day: 12)
        XCTAssertEqual(DemoData.summary(for: day, calendar: calendar), DemoData.summary(for: day, calendar: calendar))
        XCTAssertNotEqual(DemoData.summary(for: day, calendar: calendar).recovery,
                          DemoData.summary(for: day.adding(days: 1, calendar: calendar), calendar: calendar).recovery)
    }

    func testNumbersStayRealistic() {
        var day = DayKey(year: 2026, month: 11, day: 1)
        for _ in 0..<60 {
            let summary = DemoData.summary(for: day, calendar: calendar)
            XCTAssertTrue(summary.isDemo)
            XCTAssertTrue((0...100).contains(summary.recovery!))
            XCTAssertTrue((0...21).contains(summary.dayStrain!))
            XCTAssertTrue((0...100).contains(summary.sleepPerformance!))
            XCTAssertLessThanOrEqual(summary.sleepHours!, summary.sleepNeedHours! + 1e-9)
            XCTAssertEqual(summary.stress.count, 65)
            XCTAssertTrue(summary.stress.allSatisfy { (0...3).contains($0.value) })
            XCTAssertEqual(summary.recoveryZone, RecoveryZone(score: summary.recovery!))
            day = day.adding(days: 1, calendar: calendar)
        }
    }

    func testTennisOnWeekendsAndGymOnMondayAndWednesday() {
        let friday = DemoData.summary(for: DayKey(year: 2026, month: 12, day: 11), calendar: calendar)
        XCTAssertEqual(friday.activities.map(\.kind), [.tennis])
        XCTAssertEqual(friday.activities.first?.durationMinutes, 90)
        let monday = DemoData.summary(for: DayKey(year: 2026, month: 12, day: 14), calendar: calendar)
        XCTAssertEqual(monday.activities.map(\.kind), [.weightlifting])
        let tuesday = DemoData.summary(for: DayKey(year: 2026, month: 12, day: 15), calendar: calendar)
        XCTAssertTrue(tuesday.activities.isEmpty)
    }

    func testSeededRandomRepeats() {
        var a = SeededRandom(seed: 42)
        var b = SeededRandom(seed: 42)
        XCTAssertEqual((0..<5).map { _ in a.next() }, (0..<5).map { _ in b.next() })
        var c = SeededRandom(seed: 7)
        for _ in 0..<1000 {
            XCTAssertTrue((2.0...3.0).contains(c.double(in: 2...3)))
        }
    }
}

final class ModelTests: XCTestCase {
    let calendar = TestSupport.calendar

    func testProfileInitialsAgeAndMaxHeartRate() {
        var profile = UserProfile(name: "snow yxa", birthYear: 2003)
        XCTAssertEqual(profile.initials, "SY")
        XCTAssertEqual(UserProfile(name: "").initials, "U")
        let now = TestSupport.date(2026, 12, 12)
        XCTAssertEqual(profile.age(on: now, calendar: calendar), 23)
        XCTAssertEqual(profile.maxHeartRate(on: now, calendar: calendar), 191.9, accuracy: 1e-9)
        profile.measuredMaxHeartRate = 200
        XCTAssertEqual(profile.maxHeartRate(on: now, calendar: calendar), 200)
    }

    func testDaySummaryHelpers() {
        let summary = DaySummary(
            day: DayKey(year: 2026, month: 12, day: 12),
            recovery: 20,
            stress: [StressPoint(minuteOfDay: 600, value: 1), StressPoint(minuteOfDay: 615, value: 2)]
        )
        XCTAssertEqual(summary.recoveryZone, .red)
        XCTAssertEqual(summary.averageStress, 1.5)
        XCTAssertNil(DaySummary(day: summary.day).averageStress)
    }

    func testActivityDuration() {
        let start = TestSupport.date(2026, 12, 12, 10, 0)
        let activity = ActivitySummary(id: "a", kind: .tennis, start: start, end: start.addingTimeInterval(5400), strain: 12, averageHeartRate: 140, maxHeartRate: 175, calories: 600, wasAutoDetected: true)
        XCTAssertEqual(activity.durationMinutes, 90)
        XCTAssertEqual(activity.kind.title, "Tennis")
    }

    func testDaySummaryCodableRoundTrip() throws {
        let summary = DemoData.summary(for: DayKey(year: 2026, month: 12, day: 11), calendar: calendar)
        let data = try JSONEncoder().encode(summary)
        XCTAssertEqual(try JSONDecoder().decode(DaySummary.self, from: data), summary)
    }
}
