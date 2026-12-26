import XCTest
#if canImport(FoundationXML)
import FoundationXML
#endif
@testable import UmbraKit

/// Pace of aging, trends, the report, weights, goals, the journal's extra habits, the cycle and the workout file.
final class WhoopFeatureTests: XCTestCase {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Brussels")!
        return calendar
    }()
    private let today = DayKey(year: 2026, month: 12, day: 25)
    private func day(_ back: Int) -> DayKey { today.adding(days: -back, calendar: calendar) }
    private var now: Date { today.startDate(in: calendar).addingTimeInterval(12 * 3600) }

    private func night(_ back: Int, hours: Double) -> DaySummary {
        let wake = day(back).startDate(in: calendar).addingTimeInterval(7 * 3600)
        let minutes = Int(hours * 60)
        return DaySummary(day: day(back), sleepHours: hours,
                          sleep: SleepDetail(bedtime: wake.addingTimeInterval(-hours * 3600), wakeTime: wake, inBedMinutes: minutes,
                                             asleepMinutes: minutes, latencyMinutes: 0, awakeMinutes: 0, disturbances: 0))
    }

    // MARK: Pace of aging

    func testPaceIsOneWhenNothingChanged() {
        let days = (0..<120).map { night($0, hours: 7) }
        let result = PaceOfAging.calculate(days: days, age: 23, sex: .male, now: now, calendar: calendar)
        XCTAssertEqual(result?.pace, 1)
        XCTAssertNil(result?.reason)
    }

    func testShortNightsMakeItFasterAndSayWhy() throws {
        let worse = (0..<120).map { night($0, hours: $0 < 30 ? 4.5 : 7) }
        let fast = try XCTUnwrap(PaceOfAging.calculate(days: worse, age: 23, sex: .male, now: now, calendar: calendar))
        XCTAssertGreaterThan(fast.pace, 1)
        XCTAssertEqual(fast.reason, "Hours of sleep")
        let better = (0..<120).map { night($0, hours: $0 < 30 ? 7 : 4.5) }
        let slow = try XCTUnwrap(PaceOfAging.calculate(days: better, age: 23, sex: .male, now: now, calendar: calendar))
        XCTAssertLessThan(slow.pace, 1)
        XCTAssertTrue(PaceOfAging.range.contains(slow.pace))
    }

    func testPaceNeedsAMonthAndSomethingBeforeIt() {
        XCTAssertNil(PaceOfAging.calculate(days: (0..<40).map { night($0, hours: 7) }, age: 23, sex: .male, now: now, calendar: calendar))
    }

    // MARK: Trends and report

    func testHalfAYearIsShownInWeeks() {
        let days = (0..<14).map { DaySummary(day: day($0), recovery: $0 < 5 ? 80 : 60) }
        XCTAssertEqual(TrendRange.month.points(days, calendar: calendar) { $0.recovery }.count, 14)
        // 25 December 2026 is a Friday: Monday to Friday is this week.
        let weeks = TrendRange.halfYear.points(days, calendar: calendar) { $0.recovery }
        XCTAssertEqual(weeks.map(\.value), [60, 60, 80])
        XCTAssertEqual(weeks.last?.date, day(4).startDate(in: calendar))
    }

    func testReportComparesWithTheDaysBefore() throws {
        let days = (0..<60).map { DaySummary(day: day($0), hrv: $0 < 30 ? 65 : 60) }
        let report = HealthReport.make(days: days, length: 30, today: today, calendar: calendar)
        let line = try XCTUnwrap(report.lines.first)
        XCTAssertEqual(report.lines.count, 1, "Numbers that were never measured aren't in it")
        XCTAssertEqual(line.average, "65 ms")
        XCTAssertEqual(line.change, "+5 ms")
        XCTAssertEqual(line.days, 30)
        XCTAssertNil(HealthReport.make(days: Array(days.prefix(30)), length: 30, today: today, calendar: calendar).lines.first?.change)
        XCTAssertTrue(HealthReport.make(days: days.map { var d = $0; d.isDemo = true; return d }, length: 30, today: today, calendar: calendar).lines.isEmpty)
    }

    // MARK: Weights

    func testRecordsAndOneRepMax() {
        XCTAssertEqual(StrengthLog.LiftSet(kg: 60, reps: 10).oneRepMax ?? 0, 80, accuracy: 0.001)
        XCTAssertEqual(StrengthLog.LiftSet(kg: 100, reps: 1).oneRepMax, 100)
        XCTAssertNil(StrengthLog.LiftSet(kg: 20, reps: 25).oneRepMax)
        XCTAssertNil(StrengthLog.LiftSet(kg: 0, reps: 8).oneRepMax)
        var log = StrengthLog()
        XCTAssertFalse(log.add(.init(kg: 60, reps: 8), of: "bench-press", on: day(7)), "The first time isn't a record")
        XCTAssertFalse(log.add(.init(kg: 60, reps: 8), of: "bench-press", on: today))
        XCTAssertTrue(log.add(.init(kg: 62.5, reps: 8), of: "bench-press", on: today))
        XCTAssertEqual(log.best("bench-press")?.set.text, "62.5 kg × 8")
        XCTAssertEqual(log.progress("bench-press").map(\.day), [day(7), today])
        log.removeLastSet(of: "bench-press", on: today)
        XCTAssertEqual(log.best("bench-press")?.set.kg, 60)
    }

    func testNextSetStartsWhereYouWere() {
        var log = StrengthLog()
        XCTAssertEqual(log.suggestion(for: "squat", on: today).kg, 0)
        log.add(.init(kg: 80, reps: 5), of: "squat", on: day(3))
        log.add(.init(kg: 70, reps: 8), of: "squat", on: day(3))
        XCTAssertEqual(log.suggestion(for: "squat", on: today), .init(kg: 80, reps: 5))
        log.add(.init(kg: 82.5, reps: 5), of: "squat", on: today)
        XCTAssertEqual(log.suggestion(for: "squat", on: today).kg, 82.5)
        XCTAssertEqual(log.volume(on: today), 412.5)
    }

    func testLoadCountsHelpingMusclesForHalf() {
        var log = StrengthLog()
        for _ in 0..<4 { log.add(.init(kg: 60, reps: 8), of: "bench-press", on: today) }
        log.add(.init(kg: 60, reps: 8), of: "squat", on: day(9))
        let load = Dictionary(uniqueKeysWithValues: log.load(from: day(6), to: today).map { ($0.part, $0.sets) })
        XCTAssertEqual(load[.chest], 4)
        XCTAssertEqual(load[.arms], 2)
        XCTAssertEqual(load[.lower], 0)
        XCTAssertEqual(log.trained(on: today), [.chest])
        XCTAssertEqual(log.recentLifts, ["bench-press", "squat"])
    }

    func testLiftLibrary() {
        XCTAssertEqual(Set(LiftLibrary.all.map(\.id)).count, LiftLibrary.all.count)
        for lift in LiftLibrary.all { XCTAssertTrue(LiftLibrary.parts.contains(lift.main), lift.name) }
        XCTAssertTrue(LiftLibrary.search("db bench").contains { $0.id == "db-bench" })
        for movement in TrainingLibrary.movements where movement.category == .strength {
            if let lift = LiftLibrary.lift(movement.id) { XCTAssertEqual(lift.name, movement.name) }
        }
    }

    // MARK: Goals

    func testGoalsCountTheWeek() {
        var goals = WeeklyGoals()
        XCTAssertTrue(goals.isEmpty)
        goals[.sleep] = 2
        goals[.easyCardio] = 150
        goals[.strength] = 1
        let gym = ActivitySummary(id: "a", kind: .weightlifting, start: now, end: now.addingTimeInterval(3600), strain: 8,
                                  averageHeartRate: 110, maxHeartRate: 150, calories: 300, wasAutoDetected: true)
        var first = DaySummary(day: today, sleepPerformance: 90, activities: [gym])
        first.zoneMinutes = [10, 20, 30, 5, 0]
        let demo = DaySummary(day: day(1), sleepPerformance: 95, isDemo: true)
        let progress = Dictionary(uniqueKeysWithValues: goals.progress(week: [first, demo], stretchDays: 0).map { ($0.kind, $0) })
        XCTAssertEqual(progress.count, 3)
        XCTAssertEqual(progress[.sleep]?.done, 1)
        XCTAssertEqual(progress[.easyCardio]?.text, "50 of 150 min")
        XCTAssertEqual(progress[.strength]?.isReached, true)
        for kind in WeeklyGoals.Kind.allCases { XCTAssertTrue(kind.options.contains(kind.start), kind.title) }
    }

    // MARK: Journal

    func testANewHabitWasNotANoBefore() {
        var journal = Journal()
        let days = (0..<20).map { DaySummary(day: day($0), recovery: $0 < 5 ? 80 : 50) }
        for back in 0..<20 {
            if back < 5 { journal.answer([.magnesium], on: day(back), asked: [.magnesium]) } else { journal.answer([], on: day(back)) }
        }
        XCTAssertTrue(journal.effects(days).isEmpty, "The old mornings never asked about magnesium")
        for back in 5..<20 { journal.answer([], on: day(back), asked: [.magnesium]) }
        XCTAssertEqual(journal.effects(days).first, .init(habit: .magnesium, difference: 30))
    }

    func testOldJournalsAndSettingsStillOpen() throws {
        let old = #"{"days":{"2026-12-25":{"feeling":3,"habits":["alcohol"]}}}"#
        XCTAssertEqual(try JSONDecoder().decode(Journal.self, from: Data(old.utf8))[today].habits, [.alcohol])
        let settings = try JSONDecoder().decode(AppSettings.self, from: Data(#"{"journalHabits":["sauna","fromTheFuture"]}"#.utf8))
        XCTAssertEqual(settings.journalHabits, [.sauna])
        XCTAssertFalse(settings.cycleEnabled)
        XCTAssertEqual(Set(Habit.allCases.map(\.title)).count, Habit.allCases.count)
    }

    // MARK: Cycle

    func testCyclePhasesAndNextDate() throws {
        var cycle = CycleLog()
        XCTAssertNil(cycle.status(on: today, calendar: calendar))
        cycle.toggle(day(10), calendar: calendar)
        XCTAssertNil(cycle.status(on: today, calendar: calendar)?.next, "One date is not a cycle yet")
        cycle.toggle(day(40), calendar: calendar)
        cycle.toggle(day(70), calendar: calendar)
        let status = try XCTUnwrap(cycle.status(on: today, calendar: calendar))
        XCTAssertEqual(status.day, 11)
        XCTAssertEqual(status.length, 30)
        XCTAssertEqual(status.phase, .follicular)
        XCTAssertEqual(status.next, day(-20))
        XCTAssertEqual(cycle.status(on: day(7), calendar: calendar)?.phase, .period)
        XCTAssertEqual(cycle.status(on: day(24), calendar: calendar)?.phase, .ovulation)
        XCTAssertEqual(cycle.status(on: day(15), calendar: calendar)?.phase, .luteal)
        cycle.toggle(day(9), calendar: calendar)
        XCTAssertEqual(cycle.starts, [day(70), day(40), day(9)], "A day next to it corrects it")
    }

    // MARK: Strava

    func testWorkoutFile() {
        let run = ActivitySummary(id: "r", kind: .running, start: now, end: now.addingTimeInterval(600), strain: 9,
                                  averageHeartRate: 150, maxHeartRate: 170, calories: 120.4, wasAutoDetected: true)
        let beats = [HeartReading(time: now.addingTimeInterval(-5), bpm: 90), HeartReading(time: now, bpm: 140),
                     HeartReading(time: now.addingTimeInterval(0.4), bpm: 141), HeartReading(time: now.addingTimeInterval(60), bpm: 155)]
        let file = WorkoutFile.tcx(run, readings: beats)
        XCTAssertTrue(file.contains("<Activity Sport=\"Running\"><Id>2026-12-25T11:00:00Z</Id>"), file)
        XCTAssertEqual(file.components(separatedBy: "<Trackpoint>").count - 1, 2, "Only this workout, one per second")
        XCTAssertTrue(file.contains("<Calories>120</Calories>"))
        XCTAssertTrue(XMLParser(data: Data(file.utf8)).parse())
        XCTAssertEqual(WorkoutFile.name(run, calendar: calendar), "2026-12-25-1200-running.tcx")
    }
}
