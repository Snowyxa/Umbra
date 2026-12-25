import XCTest
@testable import UmbraKit

final class SleepPlanStateTests: XCTestCase {
    let wake = TestSupport.date(2026, 12, 16, 7, 0)

    func testPeakNeedsTheWholeNight() {
        // 8 h need ÷ 90% efficiency = 8:53 in bed, + 15 min to fall asleep = 9:08.
        let plan = SleepPlanState.make(wakeAt: wake, need: SleepNeed(baseline: 8), goal: .peak, alarmIsOn: true, timeZone: TestSupport.utc, uses24Hour: true)
        XCTAssertEqual(plan.timeInBed, "9:08")
        XCTAssertEqual(plan.bedtime, "21:51")
        XCTAssertEqual(plan.wakeTime, "07:00")
        XCTAssertEqual(plan.percent, 100)
        XCTAssertEqual(plan.rest, .full)
        XCTAssertFalse(plan.bedtimeHasPassed)
        XCTAssertEqual(plan.headline, "Go to bed at 21:51 to get 100% of the sleep you need.")
    }

    func testPerformAllowsALaterBedtime() {
        let plan = SleepPlanState.make(wakeAt: wake, need: SleepNeed(baseline: 8), goal: .perform, alarmIsOn: true, timeZone: TestSupport.utc, uses24Hour: true)
        XCTAssertEqual(plan.timeInBed, "7:48")
        XCTAssertEqual(plan.bedtime, "23:11")
        XCTAssertEqual(plan.percent, 85)
        XCTAssertEqual(plan.rest, .good)
    }

    func testTwelveHourClock() {
        let plan = SleepPlanState.make(wakeAt: wake, need: SleepNeed(baseline: 8), goal: .perform, alarmIsOn: true, timeZone: TestSupport.utc, uses24Hour: false)
        XCTAssertEqual(plan.bedtime, "11:11 PM")
        XCTAssertEqual(plan.wakeTime, "7:00 AM")
    }

    func testGetByIsAShortNight() {
        let plan = SleepPlanState.make(wakeAt: wake, need: SleepNeed(baseline: 8), goal: .getBy, alarmIsOn: true, timeZone: TestSupport.utc, uses24Hour: true, now: wake.addingTimeInterval(-12 * 3600))
        XCTAssertEqual(plan.percent, 70)
        XCTAssertEqual(plan.rest, .short)
    }

    func testPlannerStyleStartsWithTheCatAndIsRemembered() throws {
        func read(_ json: String) throws -> AppSettings { try JSONDecoder().decode(AppSettings.self, from: Data(json.utf8)) }
        XCTAssertEqual(try read("{}").sleepPlannerStyle, .cat)
        XCTAssertEqual(try read(#"{"sleepPlannerStyle":"fromLater","alarmHour":6}"#).sleepPlannerStyle, .cat)
        var settings = AppSettings()
        settings.sleepPlannerStyle = .classic
        XCTAssertEqual(try JSONDecoder().decode(AppSettings.self, from: JSONEncoder().encode(settings)), settings)
    }

    func testSaysWhatTheNeedIsMadeOf() {
        func plan(_ need: SleepNeed) -> SleepPlanState {
            .make(wakeAt: wake, need: need, goal: .peak, alarmIsOn: true, timeZone: TestSupport.utc, uses24Hour: true)
        }
        XCTAssertEqual(plan(SleepNeed(baseline: 8)).needDetail, "What you usually need")
        XCTAssertEqual(plan(SleepNeed(baseline: 8, strain: 1.0 / 3)).needDetail, "+0:20 for today's training")
        XCTAssertEqual(plan(SleepNeed(baseline: 8, debt: 0.25)).needDetail, "+0:15 to catch up on sleep")
        let both = plan(SleepNeed(baseline: 7.5, strain: 1.0 / 3, debt: 0.25))
        XCTAssertEqual(both.needDetail, "+0:20 training, +0:15 to catch up")
        XCTAssertEqual(both.sleepNeeded, "8:05")
        XCTAssertEqual(plan(SleepNeed(baseline: 8, strain: 0.001)).needDetail, "What you usually need", "Less than a minute isn't shown")
    }
}

final class HealthStateTests: XCTestCase {
    private func day(_ number: Int, resp: Double? = 14.6, spo2: Double? = 97, rhr: Double? = 52, hrv: Double? = 70, temp: Double? = 34.0, stress: [StressPoint] = []) -> DaySummary {
        DaySummary(day: DayKey(year: 2026, month: 12, day: number), hrv: hrv, restingHeartRate: rhr, respiratoryRate: resp,
                   bloodOxygen: spo2, skinTemperature: temp, stress: stress)
    }

    private var steadyWeek: [DaySummary] {
        [day(1, resp: 14.4), day(2, resp: 14.8), day(3, resp: 14.6), day(4, resp: 14.5), day(5, resp: 14.7), day(6, resp: 14.6), day(7, resp: 14.6)]
    }

    func testCalibratesForTheFirstWeek() {
        let state = HealthState.make(liveHeartRate: nil, today: day(4, spo2: nil),
                                     history: [day(1, spo2: nil), day(2, spo2: nil), day(3, spo2: nil)],
                                     umbraAgeNights: 4, minuteNow: 600, uses24Hour: true)
        XCTAssertEqual(state.monitorSummary, "4 of 7 nights")
        XCTAssertEqual(state.monitor.nightsLeft, 3)
        XCTAssertEqual(state.monitor.leftText, "3 more nights")
        XCTAssertEqual(state.umbraAge.text, "4 of 21 nights")
        // Last night's numbers show, each with the same count.
        XCTAssertEqual(state.metrics.map(\.value), ["14.6", Format.missing, "52", "70", "34.0"])
        XCTAssertEqual(state.metrics[0].range, "4 of 7 nights")
        XCTAssertEqual(state.metrics[0].status, .calibrating)
        XCTAssertEqual(state.metrics[1].status, .unavailable, "Never read: it doesn't promise a night")
    }

    func testSevenNightsUnlockTheMonitorAndADayWithoutSleepDoesNotCount() {
        XCTAssertTrue(HealthState.make(liveHeartRate: nil, today: day(7), history: Array(steadyWeek.prefix(6)), minuteNow: 600, uses24Hour: true).monitor.isDone)
        let awake = HealthState.make(liveHeartRate: nil, today: day(7, rhr: nil), history: Array(steadyWeek.prefix(6)), minuteNow: 600, uses24Hour: true)
        XCTAssertEqual(awake.monitor.text, "6 of 7 nights")
    }

    func testANormalNightIsWithinRange() {
        let state = HealthState.make(liveHeartRate: 61, today: day(8), history: steadyWeek, minuteNow: 600, uses24Hour: true)
        XCTAssertEqual(state.metrics.map(\.title), ["RESP", "SPO₂", "RHR", "HRV", "TEMP"])
        XCTAssertTrue(state.metrics.allSatisfy { $0.status == .inRange })
        XCTAssertEqual(state.monitorSummary, "5/5 within range")
        XCTAssertEqual(state.heartRate, "61")
        XCTAssertTrue(state.isLive)
    }

    func testAnUnusualValueIsFlagged() {
        let state = HealthState.make(liveHeartRate: nil, today: day(8, resp: 18.0, rhr: 45), history: steadyWeek, minuteNow: 600, uses24Hour: true)
        XCTAssertEqual(state.metrics[0].status, .high)
        XCTAssertEqual(state.metrics[0].value, "18.0")
        XCTAssertEqual(state.metrics[2].status, .low)
        XCTAssertEqual(state.monitorSummary, "3/5 within range")
        XCTAssertEqual(state.heartRate, Format.missing)
    }

    func testSkinTemperatureIsShownAsADifferenceFromBaseline() {
        let small = HealthState.make(liveHeartRate: nil, today: day(8, temp: 34.2), history: steadyWeek, minuteNow: 600, uses24Hour: true)
        XCTAssertEqual(small.metrics[4].value, "+0.2")
        XCTAssertEqual(small.metrics[4].status, .inRange)
        XCTAssertEqual(small.metrics[4].range, "From your baseline 34.0°C")

        let fever = HealthState.make(liveHeartRate: nil, today: day(8, temp: 34.6), history: steadyWeek, minuteNow: 600, uses24Hour: true)
        XCTAssertEqual(fever.metrics[4].value, "+0.6")
        XCTAssertEqual(fever.metrics[4].status, .high)

        let cool = HealthState.make(liveHeartRate: nil, today: day(8, temp: 33.9), history: steadyWeek, minuteNow: 600, uses24Hour: true)
        XCTAssertEqual(cool.metrics[4].value, "-0.1")
    }

    func testAMissingNumberSaysSo() {
        let state = HealthState.make(liveHeartRate: nil, today: day(8, spo2: nil), history: steadyWeek, minuteNow: 600, uses24Hour: true)
        XCTAssertEqual(state.metrics[1].status, .noReading)
        XCTAssertEqual(state.monitorSummary, "4/4 within range")
    }

    func testStressShowsTheLatestReadingUpToNow() {
        let points = [StressPoint(minuteOfDay: 600, value: 0.5), StressPoint(minuteOfDay: 1200, value: 1.6), StressPoint(minuteOfDay: 1300, value: 2.5)]
        let state = HealthState.make(liveHeartRate: nil, today: day(8, stress: points), history: steadyWeek, minuteNow: 1250, uses24Hour: true)
        XCTAssertEqual(state.stress.value, "1.6")
        XCTAssertEqual(state.stress.level, "Medium")
        XCTAssertEqual(state.stress.time, "20:00")

        let twelve = HealthState.make(liveHeartRate: nil, today: day(8, stress: points), history: steadyWeek, minuteNow: 1250, uses24Hour: false)
        XCTAssertEqual(twelve.stress.time, "8:00 PM")
    }

    func testStressLevels() {
        XCTAssertEqual(HealthState.stressLevel(0.4), "Low")
        XCTAssertEqual(HealthState.stressLevel(1.0), "Medium")
        XCTAssertEqual(HealthState.stressLevel(2.4), "High")
    }

    func testDemoDaysHaveEveryHealthNumber() {
        let demo = DemoData.summary(for: DayKey(year: 2026, month: 12, day: 15), calendar: TestSupport.calendar)
        XCTAssertNotNil(demo.bloodOxygen)
        XCTAssertNotNil(demo.skinTemperature)
        XCTAssertTrue((95...99).contains(demo.bloodOxygen!))
    }
}

final class CompanionTests: XCTestCase {
    func testAlarmTimes() {
        XCTAssertEqual(CompanionIntent.parse("Set my alarm to 7:30"), .setAlarm(hour: 7, minute: 30))
        XCTAssertEqual(CompanionIntent.parse("alarm 6.45"), .setAlarm(hour: 6, minute: 45))
        XCTAssertEqual(CompanionIntent.parse("wake me up at 7am"), .setAlarm(hour: 7, minute: 0))
        XCTAssertEqual(CompanionIntent.parse("wake me at 6:15 pm"), .setAlarm(hour: 18, minute: 15))
        XCTAssertEqual(CompanionIntent.parse("alarm at 12 am"), .setAlarm(hour: 0, minute: 0))
        XCTAssertEqual(CompanionIntent.parse("set the alarm to 0730"), .setAlarm(hour: 7, minute: 30))
        XCTAssertEqual(CompanionIntent.parse("wake me at 8"), .setAlarm(hour: 8, minute: 0))
        XCTAssertEqual(CompanionIntent.parse("alarm 7h15"), .setAlarm(hour: 7, minute: 15))
    }

    func testImpossibleTimesAreIgnored() {
        XCTAssertEqual(CompanionIntent.parse("alarm 25:00"), .unknown)
        XCTAssertEqual(CompanionIntent.parse("alarm 7:75"), .unknown)
    }

    func testAlarmOnAndOff() {
        XCTAssertEqual(CompanionIntent.parse("turn off my alarm"), .alarm(on: false))
        XCTAssertEqual(CompanionIntent.parse("Alarm off"), .alarm(on: false))
        XCTAssertEqual(CompanionIntent.parse("alarm on please"), .alarm(on: true))
    }

    func testQuestions() {
        XCTAssertEqual(CompanionIntent.parse("How did I sleep?"), .askSleep)
        XCTAssertEqual(CompanionIntent.parse("What's my recovery?"), .askRecovery)
        XCTAssertEqual(CompanionIntent.parse("When should I go to bed?"), .askBedtime)
        XCTAssertEqual(CompanionIntent.parse("what is my HRV"), .askHRV)
        XCTAssertEqual(CompanionIntent.parse("strain today?"), .askStrain)
        XCTAssertEqual(CompanionIntent.parse("help"), .help)
        XCTAssertEqual(CompanionIntent.parse("hey"), .greeting)
        XCTAssertEqual(CompanionIntent.parse(""), .unknown)
        XCTAssertEqual(CompanionIntent.parse("banana"), .unknown)
    }

    func testGoalAndActivityEdits() {
        XCTAssertEqual(CompanionIntent.parse("sleep goal peak"), .setGoal(.peak))
        XCTAssertEqual(CompanionIntent.parse("tomorrow I want to perform"), .setGoal(.perform))
        XCTAssertEqual(CompanionIntent.parse("my tennis activity should have started earlier"), .editActivity)
    }

    func testRepliesUseTheNumbers() {
        let context = CompanionContext(name: "Xan", recovery: "70%", sleepLine: "8:26 of 9:32 needed", strain: "4.8",
                                       hrv: "68", bedtime: "23:10", alarm: "07:30", alarmIsOn: true, isDemo: false)
        XCTAssertEqual(CompanionReply.reply(to: .askRecovery, context: context), "Your recovery today is 70%.")
        XCTAssertEqual(CompanionReply.reply(to: .askSleep, context: context), "You slept 8:26 of 9:32 needed.")
        XCTAssertEqual(CompanionReply.reply(to: .askBedtime, context: context), "To wake at 07:30 rested, go to bed around 23:10.")
        XCTAssertTrue(CompanionReply.reply(to: .setAlarm(hour: 6, minute: 45), context: context, alarmText: "06:45").contains("06:45"))
        XCTAssertTrue(CompanionReply.greeting(name: "Xan").hasPrefix("Hi Xan."))
        XCTAssertTrue(CompanionReply.greeting(name: " ").hasPrefix("Hi."))

        var demo = context
        demo.isDemo = true
        XCTAssertEqual(CompanionReply.reply(to: .askRecovery, context: demo), "Your recovery today is 70% (demo data).")
    }
}
