import XCTest
@testable import UmbraKit

/// Your own list of exercises for a gym day.
final class GymPlanTests: XCTestCase {
    private let today = DayKey(year: 2026, month: 12, day: 26)
    private var plan: GymPlan { GymPlan(lifts: ["lat-pulldown", "cable-row", "biceps-curl"]) }

    func testAddAndRemove() {
        var plan = self.plan
        plan.remove("cable-row")
        plan.add("pull-up")
        plan.add("pull-up")
        plan.add("not-an-exercise")
        XCTAssertEqual(plan.lifts, ["lat-pulldown", "biceps-curl", "pull-up"])
        XCTAssertEqual(GymPlan(lifts: ["dip", "dip", "nothing"]).lifts, ["dip"])
        for lift in plan.lifts { plan.remove(lift) }
        XCTAssertTrue(plan.steps.isEmpty)
    }

    func testSwapKeepsThePlace() {
        var plan = self.plan
        plan.swap("lat-pulldown", for: "pull-up")
        XCTAssertEqual(plan.lifts, ["pull-up", "cable-row", "biceps-curl"])
        plan.swap("biceps-curl", for: "pull-up")
        XCTAssertEqual(plan.lifts, ["cable-row", "pull-up"], "Already in it: it moves, never twice")
        plan.swap("dip", for: "push-up")
        XCTAssertEqual(plan.lifts, ["cable-row", "pull-up"], "The old one isn't in it")
    }

    func testPullUpsAndMuscleUpsTogether() {
        var plan = GymPlan(lifts: ["pull-up", "cable-row", "muscle-up"])
        plan.combine("pull-up", with: "muscle-up")
        XCTAssertEqual(plan.steps, [GymStep("pull-up", "muscle-up"), GymStep("cable-row")])
        XCTAssertEqual(plan.steps[0].title, "Pull-up + Muscle-up")
        XCTAssertFalse(plan.restsAfter("pull-up"), "First a set of the other one")
        XCTAssertTrue(plan.restsAfter("muscle-up"))
        XCTAssertTrue(plan.restsAfter("cable-row"))
        plan.combine("muscle-up", with: "pull-up")
        XCTAssertEqual(plan.steps[0], GymStep("pull-up", "muscle-up"), "They already are")
        plan.combine("pull-up", with: "chin-up")
        plan.combine("pull-up", with: "dip")
        XCTAssertEqual(plan.steps[0].lifts, ["pull-up", "muscle-up", "chin-up"], "Three at most")
        XCTAssertNil(plan.index(of: "dip"))
        plan.split(plan.steps[0])
        XCTAssertEqual(plan.steps, [GymStep("pull-up"), GymStep("muscle-up"), GymStep("chin-up"), GymStep("cable-row")])
    }

    func testRemovingOneOfTwoKeepsTheOther() {
        var plan = self.plan
        plan.combine("lat-pulldown", with: "pull-up")
        plan.remove("lat-pulldown")
        XCTAssertEqual(plan.lifts, ["pull-up", "cable-row", "biceps-curl"])
    }

    func testMoveCountsLikeAList() {
        var plan = self.plan
        plan.move(from: [0], to: 3)
        XCTAssertEqual(plan.lifts, ["cable-row", "biceps-curl", "lat-pulldown"])
        plan.move(from: [2], to: 0)
        XCTAssertEqual(plan.lifts, self.plan.lifts)
        plan.move(from: [1], to: 1)
        plan.move(from: [9], to: 0)
        XCTAssertEqual(plan.lifts, self.plan.lifts)
    }

    func testItOpensWhereYouWere() {
        var log = StrengthLog()
        XCTAssertEqual(plan.current(in: log, on: today), 0)
        log.add(.init(kg: 40, reps: 8), of: "cable-row", on: today)
        log.add(.init(kg: 40, reps: 8), of: "dip", on: today)
        XCTAssertEqual(plan.current(in: log, on: today), 1, "An exercise that's not in the list doesn't count")
    }

    func testYourListIsRememberedPerGymDay() throws {
        let tomorrow = DayKey(year: 2026, month: 12, day: 27)
        var plans = GymPlans()
        XCTAssertEqual(plans.plan(for: .back, on: today, usual: ["cable-row"]).lifts, ["cable-row"])
        var mine = GymPlan(lifts: ["pull-up", "cable-row"])
        mine.combine("pull-up", with: "muscle-up")
        plans.save(mine, for: .back, on: today)
        plans.save(GymPlan(lifts: ["squat"]), for: nil, on: today)
        plans = try JSONDecoder().decode(GymPlans.self, from: JSONEncoder().encode(plans))
        XCTAssertEqual(plans.plan(for: .back, on: tomorrow, usual: ["lat-pulldown"]), mine)
        XCTAssertEqual(plans.plan(for: .chest, on: today, usual: ["dip"]).lifts, ["dip"])
        XCTAssertEqual(plans.plan(for: nil, on: today, usual: []).lifts, ["squat"])
        XCTAssertTrue(plans.plan(for: nil, on: tomorrow, usual: []).steps.isEmpty, "Something else is only for that day")
        XCTAssertTrue(plans.isYours(.back))
        plans.reset(.back)
        XCTAssertFalse(plans.isYours(.back))
        XCTAssertEqual(plans.plan(for: .back, on: today, usual: ["lat-pulldown"]).lifts, ["lat-pulldown"])
    }
}
