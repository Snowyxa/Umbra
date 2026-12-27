import XCTest
@testable import UmbraKit

/// Workouts with rests stay one session, and the Coach can combine, undo and switch things.
final class CoachControlTests: XCTestCase {
    private let calendar = TestSupport.calendar
    private func at(_ hour: Int, _ minute: Int = 0) -> Date { TestSupport.date(2026, 12, 24, hour, minute) }
    private var settings: ActivityDetector.Settings { .init(restingHeartRate: 52, maxHeartRate: 196) }

    private func activity(_ kind: ActivitySummary.Kind, _ start: Date, _ end: Date, auto: Bool = true) -> ActivitySummary {
        ActivitySummary(id: "\(auto ? "auto" : "manual")-\(start.timeIntervalSince1970)", kind: kind, start: start, end: end, strain: 3,
                        averageHeartRate: 125, maxHeartRate: 160, calories: 200, wasAutoDetected: auto)
    }

    /// The gym session from the screenshot: 13:55–14:41, 14:46–14:59 and 15:04–15:51.
    private var gym: [ActivitySummary] {
        [activity(.activity, at(13, 55), at(14, 41)), activity(.activity, at(14, 46), at(14, 59)), activity(.activity, at(15, 4), at(15, 51))]
    }

    /// 13:00 to 17:00, hard during `effort`, `pause` bpm between them.
    private func minutes(effort: [ActivitySummary], pause: Double) -> [MinuteHeartRate] {
        (0..<240).map { offset in
            let time = at(13).addingTimeInterval(Double(offset) * 60)
            let isHard = effort.contains { time >= $0.start && time < $0.end }
            let isBetween = time > effort.first!.start && time < effort.last!.end
            return MinuteHeartRate(time: time, bpm: isHard ? 135 : isBetween ? pause : 72)
        }
    }

    // MARK: One session

    func testGymRestsStayOneWorkout() {
        let heart = minutes(effort: gym, pause: 98)
        let pieces = ActivityDetector.detect(heart, settings: settings, calendar: calendar)
        XCTAssertEqual(pieces.count, 3, "Three pieces, as on the screenshot")
        let day = ActivityLog().merged(with: pieces, minutes: heart, settings: settings)
        XCTAssertEqual(day.count, 1)
        XCTAssertEqual(day[0].start.timeIntervalSince(at(13, 55)), 0, accuracy: 180)
        XCTAssertEqual(day[0].end.timeIntervalSince(at(15, 51)), 0, accuracy: 180)
        XCTAssertGreaterThan(day[0].strain, pieces.map(\.strain).max()!)
    }

    func testCalmOrLongBreaksStaySeparate() {
        let calm = minutes(effort: gym, pause: 62)
        XCTAssertEqual(ActivityDetector.joinedSessions(gym, minutes: calm, settings: settings).count, 3, "Sat down and calmed down")
        let far = [activity(.activity, at(13), at(13, 40)), activity(.activity, at(14), at(14, 30))]
        XCTAssertEqual(ActivityDetector.joinedSessions(far, minutes: minutes(effort: far, pause: 98), settings: settings).count, 2)
    }

    func testYourOwnEntryDoesNotHideTheRest() {
        // The Coach had logged the first part as weightlifting.
        let log = ActivityLog(manual: [activity(.weightlifting, at(13, 55), at(14, 41), auto: false)])
        let day = log.merged(with: gym, minutes: minutes(effort: gym, pause: 98), settings: settings)
        XCTAssertEqual(day.map(\.kind), [.weightlifting, .activity])
        XCTAssertEqual(day[1].start, at(14, 46))
        XCTAssertEqual(day[1].end, at(15, 51))
    }

    func testDeletedSessionStaysGone() {
        let heart = minutes(effort: gym, pause: 98)
        var log = ActivityLog()
        log.remove(log.merged(with: gym, minutes: heart, settings: settings)[0])
        XCTAssertTrue(log.merged(with: gym, minutes: heart, settings: settings).isEmpty)
    }

    // MARK: Combining

    private let said = "I want you to combine all those activities into one activity, which is weightlifting, and which is I, "
        + "I trained chest and triceps and abs. I worked out from 5 before 2 until 5 before 4"

    func testReadsTheRealRequest() {
        let request = CombineRequest.read(said)
        XCTAssertEqual(request?.kind, .weightlifting)
        XCTAssertEqual(request?.start, ClockTime(hour: 1, minute: 55, isExact: false))
        XCTAssertEqual(request?.end, ClockTime(hour: 3, minute: 55, isExact: false))
        XCTAssertFalse(ActivityDialog.wantsToLog(said), "Not a new workout")
    }

    func testCombinesThemAndPutsThemBack() throws {
        let mine = activity(.weightlifting, at(13, 55), at(14, 41), auto: false)
        let before = ActivityLog(manual: [mine])
        let recent = [activity(.running, at(8), at(8, 40)), mine, gym[1], gym[2], activity(.nap, at(16), at(16, 30))]
        for text in [said, "combine my last workouts", "merge these activities"] {
            let request = try XCTUnwrap(CombineRequest.read(text))
            let found = try XCTUnwrap(request.resolve(in: recent, now: at(18), calendar: calendar), text)
            XCTAssertEqual(found.parts, [mine, gym[1], gym[2]], text)
            XCTAssertEqual(found.kind, .weightlifting, text)
            XCTAssertEqual(found.start, at(13, 55))
            XCTAssertEqual(found.end, at(15, 51))

            var log = before
            log.combine(found.parts, into: activity(found.kind, found.start, found.end, auto: false))
            XCTAssertEqual(log.merged(with: gym).count, 1, "Only the whole one is left")
            XCTAssertFalse(log.hasSameEntries(as: before))
        }
    }

    func testNothingToCombine() throws {
        let request = try XCTUnwrap(CombineRequest.read("combine my workouts"))
        XCTAssertNil(request.resolve(in: [gym[0]], now: at(18), calendar: calendar))
        XCTAssertNil(request.resolve(in: [activity(.running, at(8), at(9)), gym[0]], now: at(18), calendar: calendar))
    }

    func testOtherMessagesAreNotCombining() {
        for text in ["Should I combine these workouts?", "I trained chest today", "combine all these exercises into a plan",
                     "I want to join a tennis club", "How do I combine all of them?"] {
            XCTAssertNil(CombineRequest.read(text), text)
        }
    }

    func testSpokenTimes() {
        XCTAssertEqual(ActivityDialog.spokenTimes("from 5 before 2 until ten past four"), "from 1:55 until 4:10")
        XCTAssertEqual(ActivityDialog.spokenTimes("quarter to 3 till half past five"), "2:45 till 5:30")
        XCTAssertEqual(ActivityDialog.spokenTimes("5 before 1"), "12:55")
        XCTAssertEqual(ActivityDialog.spokenTimes("tennis from 5 to 7"), "tennis from 5 to 7")
    }

    // MARK: Finding and changing one

    func testPicksTheOneAtThatTime() {
        let recent = [activity(.sleep, TestSupport.date(2026, 12, 23, 23, 30), at(7))] + gym
        let quarterTo = ClockTime(hour: 14, minute: 46, isExact: true)
        XCTAssertEqual(ActivityPicker.find(.activity, at: quarterTo, in: recent, calendar: calendar), gym[1])
        XCTAssertEqual(ActivityPicker.find(.tennis, at: quarterTo, in: recent, calendar: calendar), gym[1], "The time wins")
        XCTAssertEqual(ActivityPicker.find(.activity, at: nil, in: recent, calendar: calendar), gym[2])
        XCTAssertEqual(ActivityPicker.find(.sleep, at: nil, in: recent, calendar: calendar)?.kind, .sleep)
        XCTAssertNil(ActivityPicker.find(nil, at: ClockTime(hour: 10, minute: 0, isExact: true), in: recent, calendar: calendar))
    }

    func testChangesOnlyWhatWasSaid() {
        func clock(_ hour: Int, _ minute: Int) -> ClockTime { ClockTime(hour: hour, minute: minute, isExact: true) }
        let late = ActivityPicker.times(of: gym[0], start: nil, end: clock(15, 0), now: at(18), calendar: calendar)
        XCTAssertEqual(late?.start, at(13, 55))
        XCTAssertEqual(late?.end, at(15))
        let night = activity(.sleep, at(0, 10), at(7))
        let earlier = ActivityPicker.times(of: night, start: clock(23, 30), end: nil, now: at(18), calendar: calendar)
        XCTAssertEqual(earlier?.start, TestSupport.date(2026, 12, 23, 23, 30))
        XCTAssertNil(ActivityPicker.times(of: gym[0], start: clock(15, 0), end: nil, now: at(18), calendar: calendar), "Starts after its end")
        XCTAssertNil(ActivityPicker.times(of: gym[2], start: nil, end: clock(17, 0), now: at(16), calendar: calendar), "In the future")
    }

    // MARK: Orders

    func testClearOrders() {
        let orders: [(String, CoachCommand)] = [
            ("Undo that", .undo), ("put them back", .undo),
            ("Turn off the shopping list", .turn(.shoppingList, on: false)),
            ("Can you turn on injuries, please?", .turn(.injuries, on: true)),
            ("disable the bedtime reminder", .turn(.bedtimeReminder, on: false)),
            ("turn notifications off", .turn(.notifications, on: false)),
            ("Open the kitchen", .open(.kitchen)), ("go to training", .open(.training)),
            ("make the alarm buzz strong", .alarmStrength(.strong)),
            ("sync my band", .sync),
            ("Set my alarm to 7:30", .alarm(.set(hour: 7, minute: 30))), ("turn off the alarm", .alarm(.off))
        ]
        for (text, order) in orders { XCTAssertEqual(CoachCommand.parse(text), order, text) }
        guard case .theme? = CoachCommand.parse("Switch to the light theme") else { return XCTFail("Theme") }
    }

    func testUnclearOrdersGoToTheAI() {
        for text in ["How did I sleep?", "What's my recovery?", "I played tennis on Monday",
                     "turn off kitchen and set my alarm to 7", "don't turn off notifications", "my knee hurts when I turn on it",
                     "When should I go to bed?", "I slept from 23:30 to 7:15", "delete my last nap", "erase all my data"] {
            XCTAssertNil(CoachCommand.parse(text), text)
        }
    }

    func testEverySwitchWorks() {
        XCTAssertEqual(AppSwitch.allCases.filter { $0.caution != nil }, [.broadcast], "Only this one costs band battery")
        for item in AppSwitch.allCases {
            XCTAssertEqual(AppSwitch.find(in: item.rawValue), item)
            XCTAssertFalse(item.title.isEmpty)
            var settings = AppSettings()
            item.set(true, in: &settings)
            XCTAssertTrue(item.isOn(in: settings), item.rawValue)
            item.set(false, in: &settings)
            XCTAssertFalse(item.isOn(in: settings), item.rawValue)
        }
    }

    func testThemesByName() {
        var settings = AppSettings()
        XCTAssertEqual(settings.chooseTheme(named: "switch to the light theme"), "Pearl")
        XCTAssertEqual(settings.theme, .pearl)
        settings.save(CustomTheme(id: "x", name: "Sunset", background: 0, accent: 0xFFFFFF, sleep: 0xFF, strain: 0xFF))
        settings.choose(.umbra)
        XCTAssertEqual(settings.chooseTheme(named: "my sunset theme"), "Sunset")
        XCTAssertEqual(settings.customThemeID, "x")
        let before = settings
        XCTAssertNil(settings.chooseTheme(named: "a nicer theme"))
        XCTAssertEqual(settings, before)
    }

    func testTextFromTheInternetChangesNothing() {
        for tool in ["setAlarm", "deleteActivity", "changeSetting", "rememberFact", "addToShoppingList", "updateBody", "somethingNew"] {
            XCTAssertTrue(CoachSafety.allows(tool, afterReadingWeb: false), tool)
            XCTAssertFalse(CoachSafety.allows(tool, afterReadingWeb: true), tool)
        }
        XCTAssertTrue(CoachSafety.allows("lookUp", afterReadingWeb: true))
    }

    func testCoachGetsTheRightTools() {
        XCTAssertEqual(CoachTopic.find(in: "turn off the kitchen"), [.app])
        XCTAssertTrue(CoachTopic.find(in: "add milk to the shopping list").contains(.app))
        XCTAssertEqual(CoachTopic.find(in: said).first, .log)
        // The heaviest three subjects must leave room for the rules and today's numbers.
        let heaviest = CoachTopic.allCases.map(\.toolTokens).sorted(by: >).prefix(CoachTopic.most).reduce(0, +)
        XCTAssertLessThan(heaviest + CoachTopic.baseToolTokens, CoachBudget.most / 2)
    }
}
