import XCTest
@testable import UmbraKit

final class InsightsTests: XCTestCase {
    private var calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }()

    private func date(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))!
    }

    private func key(_ day: Int) -> DayKey { DayKey(date(day, 12), calendar: calendar) }

    // MARK: Sleep analysis

    /// A night at 50 bpm with a slow start and two wake-ups.
    private func night(start: Date) -> [MinuteHeartRate] {
        (0..<480).map { minute in
            var bpm = 50.0
            if minute < 15 { bpm = 70 }                  // settling in
            if (200..<205).contains(minute) { bpm = 75 } // wake-up 1
            if (330..<333).contains(minute) { bpm = 72 } // wake-up 2
            if minute == 100 { bpm = 72 }                // one-minute blip: not a wake-up
            return MinuteHeartRate(time: start.addingTimeInterval(Double(minute) * 60), bpm: bpm)
        }
    }

    func testSleepAnalysisFindsLatencyAndWakeUps() {
        let start = date(16, 23)
        let detail = SleepAnalysis.analyze(minutes: night(start: start), start: start, end: start.addingTimeInterval(480 * 60))
        XCTAssertEqual(detail.inBedMinutes, 480)
        XCTAssertEqual(detail.latencyMinutes, 15)
        XCTAssertEqual(detail.disturbances, 2)
        XCTAssertEqual(detail.awakeMinutes, 8)
        XCTAssertEqual(detail.asleepMinutes, 480 - 15 - 8)
        XCTAssertEqual(detail.efficiency, 95)
    }

    func testSleepAnalysisWithLittleDataCountsAllAsSleep() {
        let start = date(16, 23)
        let few = Array(night(start: start).prefix(60))
        let detail = SleepAnalysis.analyze(minutes: few, start: start, end: start.addingTimeInterval(480 * 60))
        XCTAssertEqual(detail.asleepMinutes, 480)
        XCTAssertEqual(detail.disturbances, 0)
    }

    func testHeartZones() {
        let zones = HeartZones.minutes(heartRates: [80, 100, 120, 140, 160, 180, 195], maxHeartRate: 200)
        // 80 = 40% (no zone), 100 = 50% z1, 120 = 60% z2, 140 = 70% z3, 160 = 80% z4, 180 & 195 = z5
        XCTAssertEqual(zones, [1, 1, 1, 1, 2])
    }

    // MARK: Targets, debt, consistency

    func testStrainTargetFollowsRecovery() {
        XCTAssertEqual(Insights.strainTarget(recovery: 80), 14...18)
        XCTAssertEqual(Insights.strainTarget(recovery: 50), 10...14)
        XCTAssertEqual(Insights.strainTarget(recovery: 20), 5...10)
        XCTAssertNil(Insights.strainTarget(recovery: nil))
    }

    func testSleepDebtAddsShortNights() {
        let days = [
            DaySummary(day: key(16), sleepHours: 6, sleepNeedHours: 8),
            DaySummary(day: key(15), sleepHours: 7.5, sleepNeedHours: 8),
            DaySummary(day: key(14), sleepHours: 9, sleepNeedHours: 8)
        ]
        XCTAssertEqual(Insights.sleepDebt(days), 2.5)
    }

    private func dayWithSleep(_ day: Int, bed: (Int, Int), wake: (Int, Int)) -> DaySummary {
        let bedtime = date(bed.0 >= 12 ? day - 1 : day, bed.0, bed.1)
        let wakeTime = date(day, wake.0, wake.1)
        let minutes = Int(wakeTime.timeIntervalSince(bedtime) / 60)
        return DaySummary(day: key(day), sleep: SleepDetail(bedtime: bedtime, wakeTime: wakeTime, inBedMinutes: minutes,
                                                             asleepMinutes: minutes, latencyMinutes: 0, awakeMinutes: 0, disturbances: 0))
    }

    func testConsistencyIsHighForRegularNights() {
        let regular = (13...16).map { dayWithSleep($0, bed: (23, 0), wake: (7, 0)) }
        XCTAssertEqual(Insights.sleepConsistency(regular, calendar: calendar), 100)

        let messy = [dayWithSleep(16, bed: (22, 0), wake: (6, 0)), dayWithSleep(15, bed: (1, 0), wake: (9, 30)),
                     dayWithSleep(14, bed: (23, 30), wake: (7, 0)), dayWithSleep(13, bed: (0, 30), wake: (8, 45))]
        let score = Insights.sleepConsistency(messy, calendar: calendar)!
        XCTAssertEqual(score, 64)
    }

    func testConsistencyHandlesMidnight() {
        // 23:45 and 00:15 are half an hour apart, not 23.5 hours.
        let nights = [dayWithSleep(16, bed: (23, 45), wake: (7, 0)), dayWithSleep(15, bed: (0, 15), wake: (7, 0)),
                      dayWithSleep(14, bed: (23, 45), wake: (7, 0))]
        XCTAssertGreaterThan(Insights.sleepConsistency(nights, calendar: calendar)!, 80)
    }

    func testConsistencyHandlesWakingAroundNoon() {
        // 11:40, 12:15 and 11:55: half an hour apart. Counted from noon this was a day apart, and the score 0%.
        let nights = [dayWithSleep(16, bed: (3, 40), wake: (11, 40)), dayWithSleep(15, bed: (4, 0), wake: (12, 15)),
                      dayWithSleep(14, bed: (3, 50), wake: (11, 55))]
        XCTAssertGreaterThan(Insights.sleepConsistency(nights, calendar: calendar)!, 90)
    }

    func testWeekDebtLeavesOutTheDebtAlreadyInTheNeed() {
        let day = DaySummary(day: key(16), sleepHours: 7, sleepNeedHours: 9, sleepNeed: SleepNeed(baseline: 8, debt: 1))
        XCTAssertEqual(Insights.sleepDebt([day]), 1)
    }

    // MARK: Notes

    private var history: [DaySummary] {
        (9...15).map { DaySummary(day: key($0), recovery: 60, sleepHours: 7.5, sleepNeedHours: 8, hrv: 60, restingHeartRate: 52,
                                  activities: [ActivitySummary(id: "t\($0)", kind: .tennis, start: date($0, 10), end: date($0, 11),
                                                               strain: 12, averageHeartRate: 140, maxHeartRate: 170, calories: 500, wasAutoDetected: false)]) }
    }

    func testMorningBriefComparesWithYourAverage() {
        let today = DaySummary(day: key(16), recovery: 82, sleepHours: 7.9, sleepNeedHours: 8.1, hrv: 72, restingHeartRate: 50)
        let note = Insights.morning(today: today, history: history, memory: UserMemory(), calendar: calendar)!
        XCTAssertEqual(note.lines.first, "Recovery 82%, above your 7-day average of 60%.")
        XCTAssertTrue(note.lines.contains { $0.hasPrefix("HRV 72 ms, higher than your usual 60") }, "\(note.lines)")
        XCTAssertTrue(note.tip.contains("14–18"), note.tip)
        XCTAssertTrue(note.tip.contains("tennis"), "Uses the sport you play most: \(note.tip)")
        XCTAssertEqual([note.headline, note.aim], ["Good day to push", "Aim for strain 14–18"])
    }

    func testMorningBriefOnARedDayWithAnInjury() {
        var memory = UserMemory()
        memory.add("My left knee hurts when I run", category: .body)
        let today = DaySummary(day: key(16), recovery: 25, sleepHours: 5.5, sleepNeedHours: 8)
        let note = Insights.morning(today: today, history: history, memory: memory, calendar: calendar)!
        XCTAssertTrue(note.tip.contains("sore spot"), note.tip)
        XCTAssertEqual(note.headline, "Go easy today")
    }

    func testEveningWrap() {
        let today = DaySummary(day: key(16), recovery: 80, dayStrain: 9.2,
                               activities: [ActivitySummary(id: "a", kind: .running, start: date(16, 7), end: date(16, 7, 40),
                                                            strain: 9, averageHeartRate: 150, maxHeartRate: 175, calories: 400, wasAutoDetected: false)])
        let note = Insights.evening(today: today, bedtime: "22:45", history: history)!
        XCTAssertEqual(note.lines.first, "Strain 9.2, under today's target of 14–18.")
        XCTAssertEqual(note.lines[1], "Logged running (40 min).")
        XCTAssertEqual([note.headline, note.aim], ["A light day", "In bed by 22:45"])
        XCTAssertEqual(note.tip, "Aim to be in bed by 22:45 to meet tonight's sleep need.")
    }

    // MARK: Memory

    func testMemoryPicksUpLastingFacts() {
        let facts = MemoryReader.facts(in: "I play tennis on weekends. My goal is to run a 10k in spring. I slept badly last night.")
        XCTAssertEqual(facts.count, 2, "\(facts)")
        XCTAssertEqual(facts[0].category, .schedule)
        XCTAssertEqual(facts[1].category, .goals)
    }

    func testMemoryIgnoresQuestionsAndOneOffs() {
        XCTAssertTrue(MemoryReader.facts(in: "How did I sleep?").isEmpty)
        XCTAssertTrue(MemoryReader.facts(in: "I did a workout today").isEmpty)
        XCTAssertTrue(MemoryReader.facts(in: "set my alarm to 7").isEmpty)
    }

    func testRememberThatIsSavedAsSaid() {
        let facts = MemoryReader.facts(in: "Remember that I have a sore shoulder")
        XCTAssertEqual(facts, [MemoryReader.Fact(category: .body, text: "I have a sore shoulder")])
    }

    func testMemoryKeepsNoDuplicates() {
        var memory = UserMemory()
        XCTAssertTrue(memory.add("I play tennis on weekends", category: .schedule))
        XCTAssertFalse(memory.add("i play tennis on weekends.", category: .schedule))
        XCTAssertEqual(memory.entries.count, 1)
        XCTAssertTrue(memory.summary.contains("Schedule: I play tennis on weekends"))
    }

    func testFavouriteSportIsTheSameEveryTimeWhenTwoAreEven() {
        let activities = [ActivitySummary.Kind.tennis, .running, .tennis, .running].enumerated().map { index, kind in
            ActivitySummary(id: "\(index)", kind: kind, start: date(10, 8 + index), end: date(10, 9 + index), strain: 8,
                            averageHeartRate: 130, maxHeartRate: 160, calories: 400, wasAutoDetected: false)
        }
        XCTAssertEqual(Insights.favouriteSport([DaySummary(day: key(10), activities: activities)]), .running)
    }
}
