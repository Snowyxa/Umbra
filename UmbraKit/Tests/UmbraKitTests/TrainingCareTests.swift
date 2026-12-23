import XCTest
@testable import UmbraKit

/// Injuries, sessions built around them, progress, stretching and the guided check.
final class TrainingCareTests: XCTestCase {
    private let calendar = TestSupport.calendar
    private let now = TestSupport.date(2026, 12, 22, 12, 0)

    private func care(_ injuries: Injury..., minutes: Int = 120) -> TrainingCare {
        var care = TrainingCare()
        care.injuries = injuries
        care.profile.sessionMinutes = minutes
        return care
    }

    // MARK: The library

    func testEveryIDExists() {
        let known = Set(TrainingLibrary.movements.map(\.id))
        for ladder in TrainingLibrary.ladders { XCTAssertTrue(known.isSuperset(of: ladder.steps), ladder.id) }
        for workout in TrainingLibrary.workouts { XCTAssertTrue(Set(workout.movementIDs).isSuperset(of: workout.extraIDs), workout.id) }
        for area in InjuryArea.allCases {
            XCTAssertEqual(area.rebuild.count, 3, area.title)
            XCTAssertTrue(known.isSuperset(of: area.rebuild.joined()), area.title)
            XCTAssertTrue(area.allStress.isSuperset(of: area.highStress))
        }
        XCTAssertTrue(known.isSuperset(of: MoveSafety.stresses.keys))
        XCTAssertTrue(known.isSuperset(of: MoveSafety.swaps.keys))
        XCTAssertTrue(known.isSuperset(of: MoveSafety.swaps.values.joined()))
    }

    // MARK: Sessions

    func testNoSessionEverHasABlockedMove() {
        for workout in TrainingLibrary.workouts {
            for area in InjuryArea.allCases {
                for pain in [2, 5, 7] {
                    let injury = Injury(area: area, pain: pain, at: now)
                    let moves = SessionBuilder.build(workout, care: care(injury))
                    let blocked = MoveSafety.blocked(by: [injury])
                    XCTAssertTrue(moves.allSatisfy { MoveSafety.isSafe($0.id, blocked: blocked) }, "\(workout.id) with \(area.title) \(pain)")
                    XCTAssertGreaterThanOrEqual(moves.count, 3, "\(workout.id) with \(area.title) \(pain)")
                    XCTAssertEqual(Set(moves.map(\.id)).count, moves.count, "Nothing twice")
                }
            }
        }
    }

    func testKneePainSwapsJumpsAndAddsHolds() throws {
        let lower = try XCTUnwrap(TrainingLibrary.workout("lower-power"))
        let moves = SessionBuilder.build(lower, care: care(Injury(area: .knee, side: .left, pain: 5, at: now)))
        XCTAssertEqual(moves.first?.id, "wall-sit")
        XCTAssertEqual(moves.first?.note, "For your left knee")
        XCTAssertFalse(moves.contains { $0.id == "box-jump" })
    }

    func testMobileWristsPressOnHandles() throws {
        var mine = care()
        mine.profile.hypermobile = [.wrists]
        let moves = SessionBuilder.build(try XCTUnwrap(TrainingLibrary.workout("upper-shoulders")), care: mine)
        XCTAssertTrue(moves.contains { $0.id == "push-up-handles" })
        XCTAssertFalse(moves.contains { $0.id == "incline-push-up" })
        XCTAssertTrue(BendMeter.avoided(mine).contains("wrist-flexor"), "Loose joints get no more stretching")
    }

    func testSessionsFitTheTime() {
        for workout in TrainingLibrary.workouts {
            for minutes in TrainingProfile.minuteChoices {
                let moves = SessionBuilder.build(workout, care: care(Injury(area: .knee, pain: 2, at: now), minutes: minutes))
                XCTAssertTrue(SessionBuilder.minutes(moves) <= minutes || moves.count <= 3, "\(workout.id) in \(minutes): \(SessionBuilder.minutes(moves))")
            }
        }
    }

    // MARK: Progress

    func testTwoEasySessionsMoveUpAndPainMovesDown() {
        var progress = TrainingProgress()
        XCTAssertEqual(progress.current("push-up")?.id, "incline-push-up", "Starts easy")
        XCTAssertEqual(progress.record(.easy, for: "incline-push-up"), .same)
        XCTAssertEqual(progress.record(.easy, for: "incline-push-up"), .up("Push-up"))
        XCTAssertEqual(progress.current("push-up")?.id, "push-up")
        XCTAssertEqual(progress.record(.hard, for: "push-up"), .same)
        XCTAssertEqual(progress.record(.good, for: "push-up"), .same)
        XCTAssertEqual(progress.record(.pain, for: "push-up"), .down("Incline push-up"))
        progress.record(.easy, for: "trap-bar-deadlift")
        XCTAssertEqual(progress.record(.easy, for: "trap-bar-deadlift"), .addLoad)
    }

    // MARK: Injuries

    func testAdviceFollowsThePain() {
        func level(_ pain: Int) -> InjuryAdvice.Level { InjuryAdvice.make(for: Injury(area: .knee, pain: pain, at: now), now: now).level }
        XCTAssertEqual([1, 3, 4, 5, 6, 8].map(level), [.trainOn, .trainOn, .adapt, .adapt, .rest, .professional])
        XCTAssertNil(InjuryAdvice.sport(.tennis, injuries: [Injury(area: .knee, pain: 3, at: now)]))
        XCTAssertTrue(InjuryAdvice.sport(.tennis, injuries: [Injury(area: .knee, pain: 7, at: now)])?.hasPrefix("Sit tennis out") ?? false)
    }

    func testRebuildingMovesUpOnlyWhenItIsCalm() {
        var injury = Injury(area: .knee, pain: 5, at: now)
        func check(_ pain: Int, day: Double) { injury.check(pain: pain, at: now.addingTimeInterval(day * 86400), calendar: calendar) }
        check(3, day: 2); check(2, day: 4)
        XCTAssertEqual(injury.stage, 0)
        check(2, day: 6)
        XCTAssertEqual(injury.stage, 1)
        for day in 7...10 { check(1, day: Double(day)) }
        XCTAssertEqual(injury.stage, 2)
        check(5, day: 11)
        XCTAssertEqual(injury.stage, 0, "A flare-up goes back to holds")
        check(4, day: 11)
        XCTAssertEqual(injury.checks.filter { $0.pain == 5 }.count, 1, "One number a day")
    }

    func testStuckInjuryAsksForAPhysio() {
        var injury = Injury(area: .wrist, pain: 4, at: now)
        let later = now.addingTimeInterval(15 * 86400)
        injury.check(pain: 3, at: later, calendar: calendar)
        XCTAssertNotNil(InjuryAdvice.make(for: injury, now: later).seeSomeone)
        injury.check(pain: 2, at: later, calendar: calendar)
        XCTAssertNil(InjuryAdvice.make(for: injury, now: later).seeSomeone)
    }

    func testFindsAreasInWords() {
        XCTAssertEqual(InjuryArea.find(in: "my left knee hurts"), .knee)
        XCTAssertEqual(InjuryArea.find(in: "pijn aan mijn pols"), .wrist)
        XCTAssertNil(InjuryArea.find(in: "I feel great"))
    }

    // MARK: The guided check

    func testEveryCheckCanPointAtEveryCause() throws {
        for check in BodyCheck.all {
            let ids = Set(check.causes.map(\.id))
            for option in check.tests.flatMap(\.options) { XCTAssertTrue(ids.isSuperset(of: option.points.keys), check.id) }
            for cause in check.causes {
                // Always give the answer that fits this cause best.
                let answers = Dictionary(uniqueKeysWithValues: check.tests.map { test in
                    (test.id, test.options.indices.max { (test.options[$0].points[cause.id] ?? 0) < (test.options[$1].points[cause.id] ?? 0) } ?? 0)
                })
                XCTAssertEqual(check.result(answers)?.cause.id, cause.id, check.id)
            }
            XCTAssertNil(check.result([:]), "No answers, no result")
            XCTAssertGreaterThanOrEqual(check.dangerSigns.count, 4)
        }
    }

    func testMixedAnswersAreNotCalledClear() throws {
        let result = try XCTUnwrap(BodyCheck.knee.result(["where": 0, "squat": 1, "warm": 1, "jump": 0]))
        XCTAssertFalse(result.isClear)
        XCTAssertNotNil(result.second)
    }

    // MARK: Stretching, scale, shoes

    func testBendMeterRewardsTheWholeBodyAndFades() {
        let today = DayKey(now, calendar: calendar)
        func log(_ ids: [String], daysAgo: Double) -> TrainingLog.Entry {
            .init(date: now.addingTimeInterval(-daysAgo * 86400), kind: .mobility, title: "Daily bend", minutes: 8, isStretch: true, stretchIDs: ids)
        }
        XCTAssertEqual(BendMeter.reading(TrainingLog(), today: today, calendar: calendar).score, 0)
        let hamstrings = (0..<7).map { log(["hamstring-standing", "hamstring-standing"], daysAgo: Double($0)) }
        XCTAssertEqual(BendMeter.reading(TrainingLog(entries: hamstrings), today: today, calendar: calendar).score, 20, "One region is a fifth")

        // The daily routine every day fills the meter, and it drops after a week off.
        var entries: [TrainingLog.Entry] = []
        for back in (0..<7).reversed() {
            let reading = BendMeter.reading(TrainingLog(entries: entries), today: today, calendar: calendar)
            let routine = BendMeter.daily(reading, care: TrainingCare(), day: back)
            XCTAssertTrue((4...12).contains(routine.totalSeconds / 60), "\(routine.totalSeconds)")
            entries.append(log(routine.stretchIDs, daysAgo: Double(back)))
        }
        let full = BendMeter.reading(TrainingLog(entries: entries), today: today, calendar: calendar)
        XCTAssertGreaterThan(full.score, 70)
        XCTAssertTrue(full.stretchedToday)
        XCTAssertEqual(BendMeter.reading(TrainingLog(entries: entries), today: today.adding(days: 8, calendar: calendar), calendar: calendar).score, 0)
    }

    func testDailyBendLeavesASoreKneeAlone() {
        let reading = BendMeter.reading(TrainingLog(), today: DayKey(now, calendar: calendar), calendar: calendar)
        for day in 0..<12 {
            let routine = BendMeter.daily(reading, care: care(Injury(area: .knee, pain: 5, at: now)), day: day)
            XCTAssertTrue(Set(routine.stretchIDs).isDisjoint(with: ["pigeon", "child-pose", "quad-standing"]))
            XCTAssertEqual(routine.stretches.count, routine.stretchIDs.count)
        }
    }

    func testWhenToWeigh() {
        let woke = TestSupport.date(2026, 12, 22, 9, 30)
        func moment(_ hour: Int, wokeAt: Date?, last: Date? = nil) -> WeighInTiming.Moment {
            WeighInTiming.moment(now: TestSupport.date(2026, 12, 22, hour, 45), wokeAt: wokeAt, lastWeighIn: last, calendar: calendar)
        }
        XCTAssertEqual(moment(10, wokeAt: woke), .now)
        XCTAssertEqual(moment(10, wokeAt: nil), .tomorrow)
        XCTAssertEqual(moment(7, wokeAt: nil), .now)
        XCTAssertEqual(moment(20, wokeAt: woke), .tomorrow)
        XCTAssertEqual(moment(10, wokeAt: woke, last: woke), .done)
    }

    func testSavedCareSurvivesUnknownAndMissingParts() throws {
        var mine = care(Injury(area: .wrist, side: .right, pain: 4, at: now))
        mine.profile.focus = [.lowerAbs]
        XCTAssertEqual(try JSONDecoder().decode(TrainingCare.self, from: JSONEncoder().encode(mine)), mine)
        let odd = Data(#"{"profile":{"sessionMinutes":60,"focus":["lowerAbs","somethingNew"]}}"#.utf8)
        let read = try JSONDecoder().decode(TrainingCare.self, from: odd)
        XCTAssertEqual(read.profile.sessionMinutes, 60)
        XCTAssertEqual(read.profile.focus, [.lowerAbs])
        XCTAssertTrue(read.injuries.isEmpty)
    }
}
