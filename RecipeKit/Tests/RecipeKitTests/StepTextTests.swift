import XCTest
@testable import RecipeKit

final class StepTextTests: XCTestCase {
    func testCopyingSeveralStepsNumbersThem() {
        XCTAssertEqual(StepText.forCopying("1\tCook the rice.\n2\tFry the chicken."), "1. Cook the rice.\n2. Fry the chicken.")
    }

    func testCopyingAPartKeepsWhatYouSelected() {
        XCTAssertEqual(StepText.forCopying("the rice.\n2\tFry"), "the rice.\n2. Fry")
        XCTAssertEqual(StepText.forCopying("\tCook"), "Cook")
        XCTAssertEqual(StepText.forCopying("chicken"), "chicken")
        XCTAssertEqual(StepText.forCopying(""), "")
    }

    func testBreaksInsideAStepComeBackWhenCopied() {
        let step = StepText.onePiece("Mix:\n- flour\r\n-\tmilk")
        XCTAssertFalse(step.contains("\n") || step.contains("\t"))
        XCTAssertEqual(StepText.forCopying("1\t" + step), "1. Mix:\n- flour\n- milk")
    }
}
