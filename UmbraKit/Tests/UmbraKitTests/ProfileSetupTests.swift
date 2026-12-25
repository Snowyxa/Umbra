import XCTest
@testable import UmbraKit

final class ProfileSetupTests: XCTestCase {
    private func answered() -> ProfileSetup {
        var setup = ProfileSetup()
        setup.birthYear = 1998
        setup.sex = .female
        setup.heightCm = 168
        setup.weightKg = 62
        return setup
    }

    func testNothingIsFilledInBeforehand() {
        XCTAssertNil(ProfileSetup().profile)
        XCTAssertFalse(ProfileSetup().isComplete)
    }

    func testEveryAnswerButTheNameIsNeeded() {
        let missing: [(inout ProfileSetup) -> Void] = [
            { $0.birthYear = nil }, { $0.sex = nil }, { $0.heightCm = nil }, { $0.weightKg = nil },
        ]
        for clear in missing {
            var setup = answered()
            clear(&setup)
            XCTAssertFalse(setup.isComplete)
        }
        XCTAssertTrue(answered().isComplete)
    }

    func testAnswersBecomeTheProfile() {
        var setup = answered()
        setup.name = "  Sam Lee "
        XCTAssertEqual(setup.profile, UserProfile(name: "Sam Lee", birthYear: 1998, sex: .female, heightCm: 168, weightKg: 62))
    }

    func testTheWheelsOpenOnAChoiceTheyHave() {
        XCTAssertTrue(ProfileSetup.birthYears.contains(ProfileSetup.suggestedBirthYear))
        XCTAssertTrue(ProfileSetup.heightsCm.contains(ProfileSetup.suggestedHeightCm))
        XCTAssertTrue(ProfileSetup.weightsKg.contains(ProfileSetup.suggestedWeightKg))
    }
}
