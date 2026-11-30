import XCTest

final class SharedPetUITests: XCTestCase {
    @MainActor func testDefaultFamilyPetIsSharedAndEditsReachParent() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--kin-preview", "index-alignment"]
        app.launch()
        defer { app.terminate() }

        let parentName = "Synthetic Index Parent"
        let parent = app.staticTexts[parentName]
        XCTAssertTrue(parent.waitForExistence(timeout: 10))
        parent.tap()
        XCTAssertTrue(app.navigationBars[parentName].waitForExistence(timeout: 5))
        let child = app.staticTexts["Synthetic Avery"]
        reveal(child, in: app)
        child.tap()
        XCTAssertTrue(app.navigationBars["Synthetic Avery"].waitForExistence(timeout: 5))
        let add = app.buttons["add-pet"]
        reveal(add, in: app)
        add.tap()
        let editor = app.navigationBars["Add pet"]
        XCTAssertTrue(editor.waitForExistence(timeout: 5))
        app.buttons["pet-species"].tap()
        app.buttons["Dog"].tap()
        let belongs = app.buttons["pet-belongs-to"]
        XCTAssertEqual(belongs.value as? String, "Family")
        let members = app.staticTexts["pet-sharing-members"]
        XCTAssertTrue(members.label.contains(parentName))
        XCTAssertFalse(members.label.contains("Synthetic Partner"), "A partner who is not a linked parent is not included implicitly.")
        XCTAssertTrue(members.label.contains("Synthetic Riley"))
        let editMembers = app.buttons["pet-edit-sharing"]
        reveal(editMembers, in: app)
        editMembers.tap()
        let shareBar = app.navigationBars["Who shares this pet?"]
        XCTAssertTrue(shareBar.waitForExistence(timeout: 5))
        XCTAssertFalse(app.switches["Synthetic Partner"].exists, "A parent’s partner without a direct or household link is not offered")
        XCTAssertTrue(app.switches[parentName].exists)
        let sibling = app.switches["Synthetic Riley"]
        XCTAssertEqual(sibling.value as? String, "1")
        sibling.coordinate(withNormalizedOffset: CGVector(dx: 0.94, dy: 0.5)).tap()
        XCTAssertEqual(sibling.value as? String, "0")
        sibling.coordinate(withNormalizedOffset: CGVector(dx: 0.94, dy: 0.5)).tap()
        XCTAssertEqual(sibling.value as? String, "1")
        shareBar.buttons["Add pet"].tap()
        XCTAssertTrue(editor.waitForExistence(timeout: 5))
        XCTAssertTrue(members.label.contains("Synthetic Riley"), members.label)

        let name = app.textFields["pet-name"]
        name.tap()
        name.typeText("Biscuit")
        editor.buttons["Save"].tap()
        requireDismissal(editor, destination: app.navigationBars["Synthetic Avery"].buttons["Edit"])
        reveal(pet("Biscuit", in: app), in: app)

        app.navigationBars.buttons[parentName].tap()
        let shared = pet("Biscuit", in: app)
        reveal(shared, in: app)
        XCTAssertTrue(shared.label.contains("Shared pet"))
        shared.tap()
        let edit = app.navigationBars["Edit pet"]
        XCTAssertTrue(edit.waitForExistence(timeout: 5))
        name.tap()
        name.typeText(" Junior")
        edit.buttons["Save"].tap()
        requireDismissal(edit, destination: app.navigationBars[parentName].buttons["Edit"])
        reveal(pet("Biscuit Junior", in: app), in: app)

        app.navigationBars.buttons["Main list"].tap()
        let card = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", parentName + ".")).firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 5))
        XCTAssertEqual(card.label.components(separatedBy: "Biscuit Junior").count, 2)
    }

    @MainActor func testFamilyPetAppearsOnNewParentAndPartnerProfiles() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--kin-test-notebook", UUID().uuidString, "--kin-ui-fixture", "named-friend"]
        app.launch()
        defer { app.terminate() }
        let source = "Synthetic Named"
        let sourceRow = app.staticTexts[source]
        XCTAssertTrue(sourceRow.waitForExistence(timeout: 10))
        sourceRow.tap()
        let addPet = app.buttons["add-pet"]
        reveal(addPet, in: app)
        addPet.tap()
        app.buttons["pet-species"].tap()
        app.buttons["Dog"].tap()
        let belongs = app.buttons["pet-belongs-to"]
        reveal(belongs, in: app)
        XCTAssertEqual(belongs.value as? String, "Family")
        let petName = app.textFields["pet-name"]
        reveal(petName, in: app)
        petName.tap()
        petName.typeText("Biscuit")
        app.navigationBars["Add pet"].buttons["Save"].tap()
        requireDismissal(app.navigationBars["Add pet"], destination: app.navigationBars[source].buttons["Edit"])

        for (action, name) in [("Add parent", "Synthetic New Parent"), ("Add partner", "Synthetic New Partner")] {
            let add = app.buttons[action]
            reveal(add, in: app); add.tap()
            let create = app.buttons["Create new person"]
            XCTAssertTrue(create.waitForExistence(timeout: 5))
            create.tap()
            let first = app.textFields["First name (optional)"]
            XCTAssertTrue(first.waitForExistence(timeout: 5))
            first.tap(); first.typeText(name)
            app.navigationBars["Add person"].buttons["Save"].tap()
            XCTAssertTrue(app.navigationBars[action].waitForNonExistence(timeout: 5))
            let relative = app.staticTexts[name]
            reveal(relative, in: app); relative.tap()
            XCTAssertTrue(app.navigationBars[name].waitForExistence(timeout: 5))
            let shared = pet("Biscuit", in: app)
            reveal(shared, in: app)
            XCTAssertTrue(shared.label.contains("Shared pet"))
            app.navigationBars.buttons[source].tap()
            XCTAssertTrue(app.navigationBars[source].waitForExistence(timeout: 5))
        }
    }

    @MainActor func testFirstFamilyPetCanStayPersonalAtLargestText() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--kin-test-notebook", UUID().uuidString, "--kin-ui-fixture", "named-friend",
                               "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launch()
        defer { app.terminate() }
        let owner = "Synthetic Named"
        XCTAssertTrue(app.staticTexts[owner].waitForExistence(timeout: 10))
        app.staticTexts[owner].tap()
        let add = app.buttons["add-pet"]
        reveal(add, in: app); add.tap()
        let species = app.buttons["pet-species"]
        reveal(species, in: app); species.tap()
        let cat = app.buttons["Cat"]
        XCTAssertTrue(cat.waitForExistence(timeout: 5)); cat.tap()
        let belongs = app.buttons["pet-belongs-to"]
        reveal(belongs, in: app)
        XCTAssertEqual(belongs.value as? String, "Family")
        belongs.tap()
        let personal = app.buttons[owner]
        XCTAssertTrue(personal.waitForExistence(timeout: 5)); personal.tap()
        XCTAssertEqual(belongs.value as? String, owner)
        app.navigationBars["Add pet"].buttons["Cancel"].tap()
        XCTAssertTrue(app.navigationBars[owner].waitForExistence(timeout: 5))
    }

    @MainActor func testSharedPetRemovalNamesOnePersonAtBothTextSizes() {
        continueAfterFailure = false
        let app = XCUIApplication()
        defer { app.terminate() }
        for large in [false, true] {
            app.launchArguments = ["--kin-preview", "index-shared-pet"]
            if large {
                app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
            }
            app.launch()
            let owner = "Synthetic Index Parent"
            let card = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", owner + ".")).firstMatch
            let parent = app.staticTexts[owner]
            XCTAssertTrue(parent.waitForExistence(timeout: 10))
            reveal(parent, in: app); card.tap()
            let row = pet("Biscuit", in: app)
            reveal(row, in: app); row.tap()
            let edit = app.navigationBars["Edit pet"]
            XCTAssertTrue(edit.waitForExistence(timeout: 5))
            let one = app.buttons["remove-pet"]
            let everyone = app.buttons["Delete pet for everyone"]
            let explanation = "The pet stays with everyone else who shares it."
            reveal(one, in: app)
            XCTAssertEqual(one.label, "Remove from this person only")
            XCTAssertGreaterThanOrEqual(one.frame.height, 44)
            one.tap()
            let alert = app.alerts["Remove Biscuit?"]
            XCTAssertTrue(alert.waitForExistence(timeout: 5))
            XCTAssertTrue(alert.buttons["Remove from this person only"].exists)
            XCTAssertTrue(alert.staticTexts[explanation].exists)
            alert.buttons["Cancel"].tap()
            reveal(everyone, in: app)
            reveal(app.staticTexts[explanation], in: app)
            edit.buttons["Cancel"].tap()
            requireDismissal(edit, destination: app.navigationBars[owner].buttons["Edit"])
            XCTAssertTrue(row.exists)
            app.terminate()
        }
    }

    @MainActor private func pet(_ name: String, in app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@ AND label CONTAINS %@", "pet-profile-row-", name)).firstMatch
    }

    @MainActor private func reveal(_ item: XCUIElement, in app: XCUIApplication) {
        for _ in 0..<9 {
            if item.isHittable && item.frame.midY >= 100 && item.frame.midY <= app.frame.maxY - 35 { return }
            if item.exists && item.frame.midY < 100 { app.swipeDown() } else { app.swipeUp() }
        }
        XCTAssertTrue(item.isHittable)
    }
}
