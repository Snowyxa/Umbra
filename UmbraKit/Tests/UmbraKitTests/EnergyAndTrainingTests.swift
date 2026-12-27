import XCTest
@testable import UmbraKit

final class EnergyTests: XCTestCase {
    func testTenHaafWithoutBodyFat() {
        let result = Energy.restingPerDay(weightKg: 75, heightCm: 180, age: 23, sex: .male, composition: nil)
        XCTAssertEqual(result.method, .tenHaaf)
        // (49.940·75 + 2459.053·1.80 − 34.014·23 + 799.257 + 122.502) / 4.184
        XCTAssertEqual(result.kcal, 1986.4, accuracy: 0.5)
    }

    func testCunninghamWithBodyFat() {
        let body = BodyComposition(fatPercent: 12, musclePercent: 45, bonePercent: 4)
        let result = Energy.restingPerDay(weightKg: 75, heightCm: 180, age: 23, sex: .male, composition: body)
        XCTAssertEqual(result.method, .cunningham)
        XCTAssertEqual(result.kcal, 500 + 22 * 66, accuracy: 1e-9, "66 kg fat-free mass")
    }

    func testMoreMuscleSameWeightBurnsMore() {
        let lean = Energy.restingPerDay(weightKg: 80, heightCm: 180, age: 23, sex: .male, composition: .init(fatPercent: 10)).kcal
        let soft = Energy.restingPerDay(weightKg: 80, heightCm: 180, age: 23, sex: .male, composition: .init(fatPercent: 25)).kcal
        XCTAssertGreaterThan(lean - soft, 250)
    }

    func testImpossibleCompositionFallsBackToWeight() {
        let silly = BodyComposition(fatPercent: 50, musclePercent: 60, bonePercent: 5)
        XCTAssertFalse(silly.isValid)
        XCTAssertEqual(Energy.restingPerDay(weightKg: 75, heightCm: 180, age: 23, sex: .male, composition: silly).method, .tenHaaf)
        XCTAssertFalse(BodyComposition(fatPercent: 1).isValid)
        XCTAssertTrue(BodyComposition(fatPercent: 15, musclePercent: 44, bonePercent: 4.2).isValid)
    }

    func testMasses() {
        let body = BodyComposition(fatPercent: 15, musclePercent: 44, bonePercent: 4)
        XCTAssertEqual(body.fatKg(weightKg: 80)!, 12, accuracy: 1e-9)
        XCTAssertEqual(body.leanKg(weightKg: 80)!, 68, accuracy: 1e-9)
        XCTAssertEqual(body.muscleKg(weightKg: 80)!, 35.2, accuracy: 1e-9)
    }

    func testKeytelWithVO2Max() {
        // (−95.7735 + 0.634·150 + 0.404·50 + 0.394·75 + 0.271·23) / 4.184
        XCTAssertEqual(Energy.activePerMinute(heartRate: 150, weightKg: 75, age: 23, sex: .male, vo2Max: 50), 13.22, accuracy: 0.01)
        XCTAssertEqual(Energy.activePerMinute(heartRate: 150, weightKg: 75, age: 23, sex: .male, vo2Max: nil),
                       Calories.activePerMinute(heartRate: 150, weightKg: 75, age: 23, sex: .male))
    }

    func testWorkoutUsesTheSameRatesAsTheDay() {
        let profile = UserProfile(name: "", birthYear: 2003, sex: .male, heightCm: 180, weightKg: 75)
        let rates = Energy.Rates(profile: profile, age: 23, vo2Max: 50, restingHeartRate: 50, maxHeartRate: 190)
        let workout = [Double](repeating: 148, count: 60)
        // 70% of the reserve: 3.5 + 0.7·46.5 = 36.05 ml/kg/min → 13.52 kcal a minute, minus 1.38 resting.
        XCTAssertEqual(rates.active(minuteHeartRates: workout), 728, accuracy: 2)
        XCTAssertEqual(rates.active(minuteHeartRates: [Double](repeating: 70, count: 60)), 0, "Sitting is resting")
        let day = Energy.day(.init(elapsedMinutes: 1440, minuteHeartRates: workout), rates: rates)
        XCTAssertEqual(day.active, rates.active(minuteHeartRates: workout).rounded())
        XCTAssertEqual(day.resting, 1986)
        XCTAssertEqual(day.total, day.resting + day.active)
    }

    func testLiftingCostsNoMoreThanHardLifting() {
        let profile = UserProfile(name: "", birthYear: 2003, sex: .male, heightCm: 180, weightKg: 75)
        let rates = Energy.Rates(profile: profile, age: 23, vo2Max: 50, restingHeartRate: 50, maxHeartRate: 190)
        let hard = [Double](repeating: 148, count: 60)
        // 6 kcal per kg per hour is 450, minus 82.8 resting.
        XCTAssertEqual(rates.active(kind: .weightlifting, minuteHeartRates: hard), 367, accuracy: 1)
        XCTAssertEqual(rates.active(kind: .tennis, minuteHeartRates: hard), rates.active(minuteHeartRates: hard), "Only for lifting")
        // 32% of the reserve: under the limit, so heart rate decides.
        let easy = [Double](repeating: 95, count: 60)
        XCTAssertEqual(rates.active(kind: .weightlifting, minuteHeartRates: easy), rates.active(minuteHeartRates: easy))
        // The day goes down by the same amount, so the workout is still a part of it.
        let excess = rates.active(minuteHeartRates: hard) - rates.active(kind: .weightlifting, minuteHeartRates: hard)
        let day = Energy.day(.init(elapsedMinutes: 1440, minuteHeartRates: hard, liftingExcess: excess), rates: rates)
        XCTAssertEqual(day.active, 367, accuracy: 1)
    }

    func testStepsAndMET() {
        XCTAssertEqual(Energy.stepCalories(steps: 10000, weightKg: 75, heightCm: 180), 280.1, accuracy: 0.1)
        XCTAssertEqual(Energy.metCalories(kind: .tennis, minutes: 60, weightKg: 75), 547.5, accuracy: 1e-9)
        XCTAssertGreaterThan(ActivitySummary.Kind.volleyball.met, ActivitySummary.Kind.stretching.met)
    }

    func testOldSavedProfileStillLoads() throws {
        let json = #"{"name":"S","birthYear":2003,"sex":"male","heightCm":180,"weightKg":75}"#
        let profile = try JSONDecoder().decode(UserProfile.self, from: Data(json.utf8))
        XCTAssertNil(profile.bodyComposition)
    }
}

final class BreathingTests: XCTestCase {
    /// Beat gaps that wave at a breathing rate (respiratory sinus arrhythmia).
    private func gaps(breathsPerMinute: Double, seconds: Double = 600) -> [Double] {
        var result: [Double] = []
        var time = 0.0
        while time < seconds {
            let gap = 1000 + 60 * sin(2 * .pi * breathsPerMinute / 60 * time)
            result.append(gap)
            time += gap / 1000
        }
        return result
    }

    func testFindsTheBreathingRate() throws {
        XCTAssertEqual(try XCTUnwrap(Breathing.rate(intervalsMs: gaps(breathsPerMinute: 15))), 15, accuracy: 0.5)
        XCTAssertEqual(try XCTUnwrap(Breathing.rate(intervalsMs: gaps(breathsPerMinute: 12))), 12, accuracy: 0.5)
    }

    func testTooFewBeats() {
        XCTAssertNil(Breathing.rate(intervalsMs: Array(repeating: 1000, count: 30)))
    }

    func testFlatGapsHaveNoBreathingWave() {
        XCTAssertNil(Breathing.rate(intervalsMs: Array(repeating: 1000, count: 900)))
    }
}

final class TrainingTests: XCTestCase {
    let calendar = TestSupport.calendar

    func testEveryRoutineAndWorkoutIsComplete() {
        for routine in StretchLibrary.routines {
            XCTAssertEqual(routine.stretches.count, routine.stretchIDs.count, "Missing stretch in \(routine.id)")
            XCTAssertGreaterThan(routine.totalSeconds, 120)
        }
        for workout in TrainingLibrary.workouts {
            XCTAssertEqual(workout.movements.count, workout.movementIDs.count, "Missing movement in \(workout.id)")
            XCTAssertNotNil(StretchLibrary.routine(workout.warmUpID))
            XCTAssertNotNil(StretchLibrary.routine(workout.coolDownID))
        }
        XCTAssertEqual(Set(StretchLibrary.all.map(\.id)).count, StretchLibrary.all.count, "Unique stretch ids")
        XCTAssertEqual(Set(TrainingLibrary.movements.map(\.id)).count, TrainingLibrary.movements.count, "Unique movement ids")
    }

    func testPerSideStretchesBecomeTwoSteps() throws {
        let routine = try XCTUnwrap(StretchLibrary.routine("post-tennis"))
        let sleeper = routine.steps.filter { $0.stretch.id == "sleeper" }
        XCTAssertEqual(sleeper.map(\.side), [.left, .right])
    }

    func testTennisPictureShowsTheLegsToo() throws {
        let areas = try XCTUnwrap(StretchLibrary.routine("post-tennis")).mainAreas
        for area in [BodyArea.hips, .calves, .glutes] { XCTAssertTrue(areas.contains(area), "\(area) is in the plan") }
    }

    func testRoutineClockKeepsTheChangeOverTime() throws {
        let routine = try XCTUnwrap(StretchLibrary.routine("daily"))
        let clock = RoutineClock(routine: routine)
        XCTAssertEqual(clock.state(at: 0).phase, .getReady(step: 0))
        XCTAssertEqual(clock.state(at: 4.9).phase, .getReady(step: 0))
        XCTAssertEqual(clock.state(at: 5).phase, .hold(step: 0))
        let first = clock.steps[0].seconds
        XCTAssertEqual(clock.state(at: Double(5 + first) + 1).phase, .getReady(step: 1))
        XCTAssertEqual(clock.state(at: clock.start(of: 2)).phase, .getReady(step: 2))
        XCTAssertEqual(clock.state(at: clock.totalSeconds + 1).phase, .finished)
    }

    func testFindsRoutinesForAProblem() {
        XCTAssertEqual(StretchLibrary.find("my hips are tight").first?.id, "hips")
        XCTAssertEqual(StretchLibrary.find("can't sleep").first?.id, "rest-day")
        XCTAssertTrue(StretchLibrary.find("after tennis").contains { $0.id == "post-tennis" })
        XCTAssertFalse(StretchLibrary.find("shoulder").isEmpty)
    }

    func testFindsExercisesForAGoal() {
        XCTAssertEqual(TrainingLibrary.find("tennis elbow").first?.id, "wrist-eccentric")
        XCTAssertTrue(TrainingLibrary.find("jump higher for volleyball").contains { $0.id == "box-jump" })
        XCTAssertTrue(TrainingLibrary.find("jumper's knee").contains { $0.id == "spanish-squat" })
        XCTAssertFalse(TrainingLibrary.find("faster serve").isEmpty)
    }

    func testStarterWeek() {
        let plan = WeekPlan.starter
        XCTAssertEqual(plan.sessions(on: 1).first?.kind, .gym)
        XCTAssertEqual(plan.sessions(on: 3).first?.kind, .gym)
        XCTAssertEqual(plan.sessions(on: 6).first?.kind, .tennis)
        XCTAssertTrue(plan.text.contains("Friday: Tennis"))
    }

    func testWeekdayFromDateAndWords() {
        // 18 Dec 2026 is a Friday.
        XCTAssertEqual(WeekPlan.weekday(of: TestSupport.date(2026, 12, 18, 12, 0), calendar: calendar), 5)
        XCTAssertEqual(WeekPlan.weekday(from: "tuesday", today: 5), 2)
        XCTAssertEqual(WeekPlan.weekday(from: "on Thu", today: 5), 4)
        XCTAssertEqual(WeekPlan.weekday(from: "tomorrow", today: 7), 1)
        XCTAssertEqual(WeekPlan.weekday(from: "woensdag", today: 1), 3)
        XCTAssertNil(WeekPlan.weekday(from: "someday", today: 1))
    }

    func testSessionsFromWords() {
        let sessions = WeekPlan.sessions(from: "volleyball 90, stretch hips")
        XCTAssertEqual(sessions.map(\.kind), [.volleyball, .mobility])
        XCTAssertEqual(sessions[0].minutes, 90)
        XCTAssertEqual(sessions[1].routineID, "hips")
        XCTAssertEqual(WeekPlan.sessions(from: "gym upper").first?.workoutID, "upper-shoulders")
        XCTAssertEqual(WeekPlan.sessions(from: "leg day").first?.workoutID, "lower-power")
        XCTAssertEqual(WeekPlan.sessions(from: "rest").first?.kind, .rest)
        XCTAssertEqual(WeekPlan.sessions(from: "calisthenic shoulders, tennis power, recovery day, tennis").map(\.workoutID),
                       ["calisthenic-shoulders", "tennis-power", "recovery", nil])
    }

    func testOnlyAFewWorkoutsOnThePageAndNoneIsLost() {
        XCTAssertEqual(TrainingLibrary.featured.count, 8)
        XCTAssertEqual(Set((TrainingLibrary.featured + TrainingLibrary.more).map(\.id)), Set(TrainingLibrary.workouts.map(\.id)))
        for workout in TrainingLibrary.workouts { XCTAssertTrue(workout.movementIDs.contains(workout.coverID), workout.id) }
        let covers = TrainingLibrary.workouts.compactMap { $0.cover?.id }
        XCTAssertEqual(Set(covers).count, TrainingLibrary.workouts.count, "Every workout has its own picture: \(covers)")
    }

    func testTheCalisthenicsDaysCoverEveryMuscle() {
        let ids = ["calisthenic-shoulders", "calisthenic-chest", "calisthenic-back", "calisthenics"]
        let trained = Set(ids.flatMap { GymFocus.trained(by: $0) ?? [] })
        XCTAssertEqual(trained, [.shoulders, .chest, .triceps, .back, .biceps, .lower, .core])
        XCTAssertEqual(ids.map { TrainingLibrary.workout($0)?.title.hasPrefix("Calisthenics: ") }, [true, true, true, true])
        for id in ids {
            XCTAssertEqual(WeekPlan.sessions(from: TrainingLibrary.workout(id)?.title ?? "").first?.workoutID, id)
        }
    }

    func testAddingAWorkoutToTheRow() {
        var ids: [String] = []
        TrainingLibrary.togglePin("tennis-power", in: &ids)
        TrainingLibrary.togglePin("calisthenic-back", in: &ids)
        TrainingLibrary.togglePin("not-a-workout", in: &ids)
        XCTAssertEqual(ids, ["tennis-power", "calisthenic-back"])
        TrainingLibrary.togglePin("tennis-power", in: &ids)
        XCTAssertEqual(TrainingLibrary.pinned(ids + ["gone"]).map(\.id), ["calisthenic-back"])
        XCTAssertEqual(Set(TrainingLibrary.addable.map(\.id)), Set(TrainingLibrary.workouts.map(\.id)))
    }

    func testARecoveryDayStaysLight() throws {
        var care = TrainingCare()
        care.profile.focus = Set(TrainingProfile.Focus.allCases)
        let recovery = try XCTUnwrap(TrainingLibrary.workout("recovery"))
        let moves = SessionBuilder.build(recovery, care: care)
        XCTAssertEqual(moves.map(\.id), recovery.movementIDs, "Your focus adds nothing to it")
        XCTAssertFalse(moves.contains { [.power, .strength].contains($0.movement.category) })
        let red = TrainingDay.make(weekday: 1, plan: WeekPlan(days: [1: WeekPlan.sessions(from: "recovery")]), recovery: 20, yesterdayStrain: nil)
        XCTAssertEqual(red.sessions.first?.workoutID, "recovery", "Light enough for a red day")
    }

    func testLowRecoverySwapsHeavyLifting() {
        let day = TrainingDay.make(weekday: 1, plan: .starter, recovery: 25, yesterdayStrain: nil)
        XCTAssertEqual(day.intensity, .easy)
        XCTAssertEqual(day.sessions.first?.workoutID, "prehab")
    }

    func testHighRecoveryPushes() {
        let day = TrainingDay.make(weekday: 1, plan: .starter, recovery: 80, yesterdayStrain: 8)
        XCTAssertEqual(day.intensity, .push)
        XCTAssertEqual(day.warmUp?.id, "warmup-gym")
        XCTAssertEqual(day.coolDown?.id, "post-lower")
        let afterHardDay = TrainingDay.make(weekday: 1, plan: .starter, recovery: 80, yesterdayStrain: 18)
        XCTAssertEqual(afterHardDay.intensity, .normal)
    }

    func testSportDaysGetTheirWarmUpAndRestDaysGetMobility() {
        let tennis = TrainingDay.make(weekday: 6, plan: .starter, recovery: 50, yesterdayStrain: nil)
        XCTAssertEqual(tennis.warmUp?.id, "warmup-tennis")
        XCTAssertEqual(tennis.coolDown?.id, "post-tennis")
        let rest = TrainingDay.make(weekday: 4, plan: .starter, recovery: nil, yesterdayStrain: nil)
        XCTAssertEqual(rest.intensity, .rest)
        XCTAssertEqual(rest.coolDown?.id, "rest-day")
        var plan = WeekPlan.starter
        plan.days[2] = [PlannedSession(kind: .volleyball)]
        XCTAssertEqual(TrainingDay.make(weekday: 2, plan: plan, recovery: 50, yesterdayStrain: nil).warmUp?.id, "warmup-volleyball")
    }

    func testStretchStreakAndConsistency() {
        let today = DayKey(year: 2026, month: 12, day: 18)
        func entry(_ day: Int) -> TrainingLog.Entry {
            .init(date: TestSupport.date(2026, 12, day, 20, 0), kind: .mobility, title: "Full body", minutes: 6, isStretch: true)
        }
        let log = TrainingLog(entries: [entry(15), entry(16), entry(17)])
        XCTAssertEqual(log.stretchStreak(today: today, calendar: calendar), 3, "Today is still open")
        let withToday = TrainingLog(entries: log.entries + [entry(18)])
        XCTAssertEqual(withToday.stretchStreak(today: today, calendar: calendar), 4)
        XCTAssertEqual(withToday.stretchConsistency(today: today, calendar: calendar, days: 14), 29)
        XCTAssertEqual(TrainingLog().stretchStreak(today: today, calendar: calendar), 0)
    }

    func testADaysEntriesRunFromMidnightToMidnight() {
        func entry(_ id: String, _ day: Int, _ hour: Int, _ minute: Int) -> TrainingLog.Entry {
            .init(id: id, date: TestSupport.date(2026, 12, day, hour, minute), kind: .gym, title: "Gym", minutes: 60, isStretch: false)
        }
        let log = TrainingLog(entries: [entry("a", 17, 23, 59), entry("b", 18, 0, 0), entry("c", 18, 23, 59), entry("d", 19, 0, 0)])
        XCTAssertEqual(log.entries(on: DayKey(year: 2026, month: 12, day: 18), calendar: calendar).map(\.id), ["b", "c"])
    }

    func testSavedPlanRoundTrips() throws {
        let data = try JSONEncoder().encode(WeekPlan.starter)
        XCTAssertEqual(try JSONDecoder().decode(WeekPlan.self, from: data), .starter)
    }

    func testEmptyWeekHasNothingPlanned() {
        XCTAssertTrue(WeekPlan.empty.isEmpty)
        XCTAssertFalse(WeekPlan.starter.isEmpty)
        var plan = WeekPlan.empty
        plan.days[4] = [PlannedSession(kind: .rest)]
        XCTAssertFalse(plan.isEmpty, "a rest day is still a plan")
        let day = TrainingDay.make(weekday: 2, plan: .empty, recovery: 70, yesterdayStrain: nil)
        XCTAssertTrue(day.sessions.allSatisfy { $0.kind == .rest } || day.sessions.isEmpty)
    }
}
