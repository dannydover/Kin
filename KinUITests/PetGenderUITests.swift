import XCTest

final class PetGenderUITests: XCTestCase {
    @MainActor
    func testNewPetSuggestionIsEditableAndExistingPetIsNotReguessed() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--kin-test-notebook", UUID().uuidString, "--kin-ui-fixture", "named-friend"]
        app.launch()
        addTeardownBlock { app.terminate() }
        let profile = app.staticTexts["Synthetic Named"]
        XCTAssertTrue(profile.waitForExistence(timeout: 10))
        profile.tap()
        let add = app.buttons["add-pet"]
        for _ in 0..<9 where !add.isHittable { app.swipeUp() }
        XCTAssertTrue(add.isHittable)
        add.tap()
        let bar = app.navigationBars["Add pet"]
        XCTAssertTrue(bar.waitForExistence(timeout: 5))
        let name = app.textFields["pet-name"]
        let gender = app.buttons["pet-gender-choice"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.tap()
        name.typeText("Luna")
        XCTAssertEqual(gender.value as? String, "Female")
        gender.tap()
        app.buttons["Unspecified"].tap()
        name.tap()
        name.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 4) + "Milo")
        XCTAssertEqual(gender.value as? String, "Unspecified")

        app.buttons["pet-species"].tap()
        app.buttons["Dog"].tap()
        bar.buttons["Save"].tap()
        requireDismissal(bar, destination: app.navigationBars["Synthetic Named"].buttons["Edit"])
        let pet = app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH %@ AND label CONTAINS %@", "pet-profile-row-", "Milo"
        )).firstMatch
        for _ in 0..<9 where !pet.isHittable { app.swipeUp() }
        XCTAssertTrue(pet.isHittable)
        pet.tap()
        let edit = app.navigationBars["Edit pet"]
        XCTAssertTrue(edit.waitForExistence(timeout: 5))
        name.tap()
        name.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 4) + "Luna")
        XCTAssertEqual(gender.value as? String, "Unspecified")
        edit.buttons["Cancel"].tap()
        requireDismissal(edit, destination: app.navigationBars["Synthetic Named"].buttons["Edit"])
    }
}
