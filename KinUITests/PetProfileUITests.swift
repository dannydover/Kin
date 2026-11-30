import XCTest

final class PetProfileUITests: XCTestCase {
    @MainActor
    func testProfilePetAddEditCancelRemoveAndRelaunch() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        let notebook = UUID().uuidString
        app.launchArguments = ["--kin-test-notebook", notebook, "--kin-ui-fixture", "named-friend"]
        app.launch()
        addTeardownBlock { app.terminate() }
        let card = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label == %@ OR label BEGINSWITH %@",
                                  "Synthetic Named", "Synthetic Named.")).firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 5))
        XCTAssertFalse(card.label.contains("Pets"), "A pet-free card has no Pets section")
        openProfile(app)

        tapVisible(app.buttons["add-pet"], in: app)
        let addBar = app.navigationBars["Add pet"]
        XCTAssertTrue(addBar.waitForExistence(timeout: 5))
        XCTAssertFalse(addBar.buttons["Save"].isEnabled)
        app.buttons["pet-species"].tap()
        XCTAssertTrue(app.buttons["Dog"].waitForExistence(timeout: 5))
        app.buttons["Dog"].tap()
        app.buttons["pet-age-information"].tap()
        XCTAssertTrue(app.buttons["Puppy"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Kitten"].exists)
        app.buttons["Puppy"].tap()
        enter("Biscuit", in: app.textFields["pet-name"])
        addBar.buttons["Save"].tap()
        requireDismissal(addBar, destination: app.navigationBars["Synthetic Named"].buttons["Edit"])
        let biscuit = pet("Biscuit", in: app)
        reveal(biscuit, in: app)
        XCTAssertTrue(biscuit.label.contains("Dog"))
        XCTAssertTrue(biscuit.label.contains("Puppy"))

        tapVisible(app.buttons["add-pet"], in: app)
        XCTAssertTrue(addBar.waitForExistence(timeout: 5))
        app.buttons["pet-species"].tap()
        XCTAssertTrue(app.buttons["Cat"].waitForExistence(timeout: 5))
        app.buttons["Cat"].tap()
        app.buttons["pet-age-information"].tap()
        XCTAssertTrue(app.buttons["Kitten"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Puppy"].exists)
        app.buttons["Exact birthday"].tap()
        let birthdayBar = app.navigationBars["Birthday"]
        XCTAssertTrue(birthdayBar.waitForExistence(timeout: 5))
        birthdayBar.buttons["Done"].tap()
        requireDismissal(birthdayBar, destination: app.textFields["pet-name"])
        enter("Cloud", in: app.textFields["pet-name"])
        addBar.buttons["Save"].tap()
        requireDismissal(addBar, destination: app.navigationBars["Synthetic Named"].buttons["Edit"])
        let cloud = pet("Cloud", in: app)
        reveal(cloud, in: app)
        XCTAssertTrue(cloud.label.contains("Cat"))
        XCTAssertTrue(cloud.label.contains("Birthday"))

        app.navigationBars.buttons["Main list"].tap()
        XCTAssertTrue(card.waitForExistence(timeout: 5))
        XCTAssertTrue(card.label.contains("Pets"))
        XCTAssertTrue(card.label.contains("Biscuit, Dog, Estimated age: Puppy"))
        XCTAssertTrue(card.label.contains("Cloud, Cat,"))

        app.terminate()
        app.launchArguments = ["--kin-test-notebook", notebook]
        app.launch()
        openProfile(app)
        tapVisible(app.buttons["Edit pet Biscuit"], in: app)
        let editBar = app.navigationBars["Edit pet"]
        XCTAssertTrue(editBar.waitForExistence(timeout: 5))
        app.buttons["pet-age-information"].tap()
        app.buttons["Elderly"].tap()
        editBar.buttons["Cancel"].tap()
        requireDismissal(editBar, destination: app.navigationBars["Synthetic Named"].buttons["Edit"])
        reveal(biscuit, in: app)
        XCTAssertTrue(biscuit.label.contains("Puppy"))

        tapVisible(app.buttons["Edit pet Biscuit"], in: app)
        XCTAssertTrue(editBar.waitForExistence(timeout: 5))
        app.buttons["pet-age-information"].tap()
        app.buttons["Elderly"].tap()
        editBar.buttons["Save"].tap()
        requireDismissal(editBar, destination: app.navigationBars["Synthetic Named"].buttons["Edit"])
        reveal(biscuit, in: app)
        XCTAssertTrue(biscuit.label.contains("Elderly"))

        tapVisible(app.buttons["Edit pet Cloud"], in: app)
        XCTAssertTrue(editBar.waitForExistence(timeout: 5))
        tapVisible(app.buttons["remove-pet"], in: app)
        let alert = app.alerts.firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: 5))
        // iOS 26 exposes both the UIKit alert control and its child as buttons.
        let confirm = alert.buttons.matching(identifier: "confirm-remove-pet").firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 5) && confirm.isHittable)
        confirm.tap()
        requireDismissal(editBar, destination: app.navigationBars["Synthetic Named"].buttons["Edit"])
        reveal(biscuit, in: app)
        XCTAssertFalse(cloud.exists)

        app.navigationBars.buttons["Main list"].tap()
        XCTAssertTrue(card.waitForExistence(timeout: 5))
        XCTAssertTrue(card.label.contains("Biscuit, Dog, Estimated age: Elderly"))
        XCTAssertFalse(card.label.contains("Cloud"))
    }

    @MainActor
    func testPetPickerPresetsAndCustomSpecies() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--kin-test-notebook", UUID().uuidString, "--kin-ui-fixture", "named-friend"]
        app.launch()
        addTeardownBlock { app.terminate() }
        openProfile(app)
        tapVisible(app.buttons["add-pet"], in: app)

        let addBar = app.navigationBars["Add pet"]
        XCTAssertTrue(addBar.waitForExistence(timeout: 5))
        app.buttons["pet-species"].tap()
        for name in ["Dog", "Cat", "Turtle", "Rabbit", "Horse", "Other"] {
            XCTAssertTrue(app.buttons[name].exists)
        }
        app.buttons["Horse"].tap()
        XCTAssertFalse(app.textFields["pet-species-name"].exists)
        app.buttons["pet-age-information"].tap()
        XCTAssertTrue(app.buttons["Exact birthday"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Puppy"].exists)
        app.buttons["Unknown"].tap()
        enter("Comet", in: app.textFields["pet-name"])
        addBar.buttons["Save"].tap()
        requireDismissal(addBar, destination: app.navigationBars["Synthetic Named"].buttons["Edit"])
        let comet = pet("Comet", in: app)
        reveal(comet, in: app)
        XCTAssertTrue(comet.label.contains("Horse"))

        tapVisible(app.buttons["Edit pet Comet"], in: app)
        let editBar = app.navigationBars["Edit pet"]
        XCTAssertTrue(editBar.waitForExistence(timeout: 5))
        app.buttons["pet-species"].tap()
        app.buttons["Other"].tap()
        enter("Parrot", in: app.textFields["pet-species-name"])
        editBar.buttons["Save"].tap()
        requireDismissal(editBar, destination: app.navigationBars["Synthetic Named"].buttons["Edit"])
        reveal(comet, in: app)
        XCTAssertTrue(comet.label.contains("Parrot"))
    }

    @MainActor
    private func openProfile(_ app: XCUIApplication) {
        let profile = app.staticTexts["Synthetic Named"]
        XCTAssertTrue(profile.waitForExistence(timeout: 5))
        profile.tap()
        XCTAssertTrue(app.navigationBars["Synthetic Named"].waitForExistence(timeout: 5))
    }

    @MainActor
    private func enter(_ name: String, in field: XCUIElement) {
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText(name)
    }

    @MainActor
    private func pet(_ name: String, in app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@ AND label CONTAINS %@", "pet-profile-row-", name)).firstMatch
    }

    @MainActor
    private func tapVisible(_ item: XCUIElement, in app: XCUIApplication) {
        reveal(item, in: app)
        item.tap()
    }

    @MainActor
    private func reveal(_ item: XCUIElement, in app: XCUIApplication) {
        let top = app.frame.minY + 100
        let bottom = app.frame.maxY - 35
        for _ in 0..<9 {
            if item.exists {
                let frame = item.frame
                if item.isHittable && (top...bottom).contains(frame.midY) { return }
                if frame.midY < top {
                    app.swipeDown()
                    continue
                }
            }
            app.swipeUp()
        }
        XCTAssertTrue(item.exists && item.isHittable && (top...bottom).contains(item.frame.midY),
                      "Expected a visible, tappable pet control: \(item)")
    }
}
