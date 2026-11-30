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
        let pencil = app.buttons["Edit pet Biscuit"]
        reveal(pencil, in: app)
        pencil.tap()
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
