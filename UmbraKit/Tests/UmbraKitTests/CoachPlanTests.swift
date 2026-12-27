import XCTest
@testable import UmbraKit

final class CoachPlanTests: XCTestCase {
    func testTopicsFollowTheMessage() {
        XCTAssertEqual(CoachTopic.find(in: "Set my alarm to 7:30"), [.sleep])
        XCTAssertEqual(CoachTopic.find(in: "my knee hurts").first, .body)
        XCTAssertTrue(CoachTopic.find(in: "put volleyball on tuesday").contains(.training))
        XCTAssertTrue(CoachTopic.find(in: "I played tennis from 9 to 11").contains(.log))
        XCTAssertTrue(CoachTopic.find(in: "delete my last run").contains(.log))
        // "Weightlifting" also starts like "weigh", which is about your body.
        XCTAssertTrue(CoachTopic.find(in: "my weightlifting today actually ended at 11:45").contains(.log))
        XCTAssertTrue(CoachTopic.find(in: "my tennis ended at 15:00").contains(.log))
        XCTAssertEqual(CoachTopic.find(in: "I like the pink one better"), [.app])
        XCTAssertTrue(CoachTopic.find(in: "we are out of milk, put it on my list").contains(.app))
    }

    func testShortAnswersKeepTheSubject() {
        XCTAssertEqual(CoachTopic.find(in: "left, 5", previous: "my knee hurts").first, .body)
        XCTAssertEqual(CoachTopic.find(in: "17:00 for an hour", isLogging: true).first, .log)
    }

    func testUnknownTextStillGetsTools() {
        XCTAssertEqual(CoachTopic.find(in: "zet mijn wekker om 7 uur"), [.log, .sleep, .training])
    }

    func testNeverEverythingAtOnce() {
        let all = "log my training, my knee hurts, set the alarm and plan my week"
        XCTAssertEqual(CoachTopic.find(in: all).count, CoachTopic.most)
    }

    func testBudgetFollowsFreeMemory() {
        XCTAssertEqual(CoachBudget(freeBytes: 0, bytesPerToken: 114_688).contextTokens, CoachBudget.most, "Unknown memory")
        XCTAssertEqual(CoachBudget(freeBytes: 2_000_000_000, bytesPerToken: 114_688).contextTokens, CoachBudget.most)
        XCTAssertEqual(CoachBudget(freeBytes: 100_000_000, bytesPerToken: 114_688).contextTokens, 0)
        XCTAssertEqual(CoachBudget(freeBytes: 550_000_000, bytesPerToken: 150_000).contextTokens, 2000)
    }

    func testFewerSubjectsCostLess() {
        let one = CoachBudget.fixedTokens(instructions: "abc", question: "abc", topics: [.sleep])
        let two = CoachBudget.fixedTokens(instructions: "abc", question: "abc", topics: [.sleep, .log])
        XCTAssertEqual(two - one, CoachTopic.log.toolTokens)
    }

    func testOldMessagesGoFirst() {
        let budget = CoachBudget(freeBytes: 550_000_000, bytesPerToken: 150_000)
        let long = String(repeating: "a", count: 276) // 92 + 8 = 100 tokens
        XCTAssertEqual(budget.messagesThatFit(fixedTokens: 850, history: [long, long, long, long]), 2)
        XCTAssertEqual(budget.messagesThatFit(fixedTokens: 1100, history: [long]), 0)
        XCTAssertNil(budget.messagesThatFit(fixedTokens: 1200, history: []), "Better no answer than a closed app")
    }

    func testBarGlassIsKeptAndSafe() throws {
        XCTAssertEqual(BarGlass.allCases.map(\.title), ["Solid", "Tinted", "Glass", "Clear"])
        for old in ["{}", #"{"barGlass":"from the future"}"#] {
            XCTAssertEqual(try JSONDecoder().decode(AppSettings.self, from: Data(old.utf8)).barGlass, .glass)
        }
        var settings = AppSettings()
        settings.barGlass = .clear
        XCTAssertEqual(try JSONDecoder().decode(AppSettings.self, from: JSONEncoder().encode(settings)).barGlass, .clear)
    }

    func testCoachButtonStyleIsKeptAndSafe() throws {
        XCTAssertEqual(AppSettings().coachButtonStyle, .closeUp)
        var settings = AppSettings()
        settings.coachButtonStyle = .wholeCat
        XCTAssertEqual(try JSONDecoder().decode(AppSettings.self, from: JSONEncoder().encode(settings)).coachButtonStyle, .wholeCat)
        for old in ["{}", #"{"coachButtonStyle":"from the future"}"#] {
            XCTAssertEqual(try JSONDecoder().decode(AppSettings.self, from: Data(old.utf8)).coachButtonStyle, .closeUp)
        }
    }
}
