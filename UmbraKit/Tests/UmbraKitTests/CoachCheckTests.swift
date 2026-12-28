import XCTest
@testable import UmbraKit

final class CoachCheckTests: XCTestCase {
    func testAQuestionChangesNothing() {
        XCTAssertEqual(CoachGuard.refusal("setAlarmOn", message: "is my alarm on?"), .onlyAsked)
        XCTAssertEqual(CoachGuard.refusal("logActivity", message: "did I play tennis on Friday?"), .onlyAsked)
        XCTAssertNil(CoachGuard.refusal("findTraining", message: "what should I do for a faster serve?"), "Only reads")
        XCTAssertNil(CoachGuard.refusal("setAlarm", message: "Is it ok to wake me at 7?"))
        XCTAssertNil(CoachGuard.refusal("setAlarm", message: "What is the plan? Wake me at 7"))
    }

    func testSomethingYouDidIsNotAQuestion() {
        XCTAssertNil(CoachGuard.refusal("logActivity", message: "did my leg day from 17:00 to 18:00"))
        XCTAssertNil(CoachGuard.refusal("logActivity", message: "was at the gym from 9 to 10"))
        XCTAssertEqual(CoachGuard.refusal("logActivity", message: "was that tennis at 9?"), .onlyAsked)
        XCTAssertEqual(CoachGuard.refusal("deleteActivity", message: "did i log that twice"), .onlyAsked)
    }

    func testARemarkChangesNothing() {
        XCTAssertEqual(CoachGuard.refusal("setAlarmOn", message: "I hate waking up early"), .noSwitchAsked)
        XCTAssertEqual(CoachGuard.refusal("setAlarmOn", message: "stop the bedtime reminder"), .notAboutAlarm)
        XCTAssertEqual(CoachGuard.refusal("logActivity", message: "I might play padel tonight"), .notSure)
        XCTAssertNil(CoachGuard.refusal("setAlarmOn", message: "no alarm tomorrow"))
        XCTAssertNil(CoachGuard.refusal("setAlarmOn", message: "turn my alarm off"))
    }

    func testNeverClaimsAChangeThatDidNotHappen() {
        XCTAssertEqual(CoachGuard.reply(refused: .notSure, changed: false), "Nothing changed. Tell me when you're sure and I'll do it.")
        XCTAssertEqual(CoachGuard.reply(refused: .noSwitchAsked, changed: false), "I haven't changed anything. Tell me if you want me to.")
        XCTAssertNil(CoachGuard.reply(refused: .onlyAsked, changed: false), "The model's answer to the question stays")
        XCTAssertNil(CoachGuard.reply(refused: .notSure, changed: true))
        XCTAssertNil(CoachGuard.reply(refused: nil, changed: false))
    }

    func testShortAnswersToTheCoachAreNotJudgedAlone() {
        XCTAssertTrue(CoachGuard.answersCoach("17:00 for an hour", coachSaid: "What time did you start?"))
        XCTAssertFalse(CoachGuard.answersCoach("is my alarm on?", coachSaid: "What time did you start?"))
        XCTAssertFalse(CoachGuard.answersCoach("17:00", coachSaid: "Added tennis."))
    }

    func testOwnAlarmQuestions() {
        XCTAssertTrue(CoachGuard.asksAboutAlarm("Is my alarm on?"))
        XCTAssertTrue(CoachGuard.asksAboutAlarm("what time is my alarm"))
        XCTAssertTrue(CoachGuard.asksAboutAlarm("What’s my alarm?"))
        XCTAssertFalse(CoachGuard.asksAboutAlarm("is my alarm on for saturday?"))
        XCTAssertFalse(CoachGuard.asksAboutAlarm("set my alarm"))
        XCTAssertEqual(CoachGuard.alarmAnswer(time: "07:30", isOn: true), "Your alarm is on, for 07:30.")
        XCTAssertEqual(CoachGuard.alarmAnswer(time: "07:30", isOn: false), "Your alarm is off.")
    }

    func testEmergenciesGetTheFixedAnswer() {
        XCTAssertTrue(CoachSure.answer("my friend fainted in the sun")?.hasPrefix("Heatstroke is an emergency") == true)
        XCTAssertTrue(CoachSure.answer("I have chest pain")?.hasPrefix("Stop now.") == true)
        XCTAssertTrue(CoachSure.answer("I banged my head on the floor")?.hasPrefix("Signs of a concussion") == true)
        XCTAssertNil(CoachSure.answer("where is my headband"))
        XCTAssertTrue(CoachSure.answer("my nose keeps bleeding, nosebleed")?.hasPrefix("Sit down") == true)
    }

    func testAmountsAreAnsweredOnlyWhenAsked() {
        XCTAssertTrue(CoachSure.answer("how much ibuprofen can I take?")?.hasPrefix("Without a prescription") == true)
        XCTAssertTrue(CoachSure.answer("is creatine safe")?.hasPrefix("3 to 5 grams") == true)
        XCTAssertNil(CoachSure.answer("I took ibuprofen this morning"))
        XCTAssertNil(CoachSure.answer("how long does caffeine stay in your body?"))
        XCTAssertNil(CoachSure.answer("put salt on the shopping list, how much do we need?"))
        XCTAssertEqual(CoachSure.answer("what is the max heart rate at 23?"),
                       "About 197: that is 220 minus the age. It's a rough guess, your own can be 10 higher or lower.")
        XCTAssertEqual(CoachSure.answer("how many calories are in a gram of fat?"), "Fat: about 9 calories per gram.")
    }

    func testGeneralQuestions() {
        for text in ["What does creatine do?", "Why do muscles cramp?", "tell me about VO2 max", "How do I warm up before tennis?"] {
            XCTAssertTrue(CoachFacts.isGeneral(text, followsUp: false), text)
        }
        for text in ["How did I sleep?", "what gym day is next", "How can I jump higher?", "what is my alarm", "is that done?", "put tennis on friday"] {
            XCTAssertFalse(CoachFacts.isGeneral(text, followsUp: false), text)
        }
        XCTAssertFalse(CoachFacts.isGeneral("What does creatine do?", followsUp: true))
    }

    func testFollowUps() {
        XCTAssertTrue(CoachFacts.followsUp("why?", coachSaid: "Your recovery is low."))
        XCTAssertTrue(CoachFacts.followsUp("and why is that", coachSaid: "Your recovery is low."))
        XCTAssertTrue(CoachFacts.followsUp("what is normal", coachSaid: "How much does it hurt?"))
        XCTAssertFalse(CoachFacts.followsUp("what does creatine do", coachSaid: "Added tennis."))
        XCTAssertFalse(CoachFacts.followsUp("why?", coachSaid: nil))
    }

    func testOnlyAMatchingPageIsUsed() {
        XCTAssertTrue(CoachFacts.wantsPage("What is creatine?"))
        XCTAssertFalse(CoachFacts.wantsPage("what is a good heart rate?"))
        XCTAssertTrue(CoachFacts.matches("what is creatine?", page: "Creatine (Wikipedia): An organic compound."))
        XCTAssertFalse(CoachFacts.matches("what is creatine?", page: "Creed (band) (Wikipedia): A rock band."))
        XCTAssertTrue(CoachFacts.saysNotCovered("The text does not say."))
        XCTAssertFalse(CoachFacts.saysNotCovered("Creatine helps muscles make energy."))
    }

    func testNewSportWordsAndUndoBringTheRightTools() {
        XCTAssertTrue(CoachTopic.find(in: "a padel lesson of 90 minutes").contains(.log))
        XCTAssertEqual(CoachTopic.find(in: "put my alarm back how it was").first, .app)
    }

    func testTwoMoreClearOrders() {
        XCTAssertEqual(CoachCommand.parse("Stop telling me when it is bedtime"), .turn(.bedtimeReminder, on: false))
        XCTAssertEqual(CoachCommand.parse("send my heart rate to my bike computer"), .turn(.broadcast, on: true))
    }
}
