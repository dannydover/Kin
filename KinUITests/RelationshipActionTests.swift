import XCTest

/// In-memory synthetic profiles only; never opens saved phone data or Contacts.
final class RelationshipActionTests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }
    @MainActor func testRemoveRelationshipIsASeparateActionAndKeepsConfirmation() {
        let app = XCUIApplication()
        defer { app.terminate() }
        for large in [false, true] {
            app.launchArguments = ["--kin-preview", "relationship-actions", "-UIPreferredContentSizeCategoryName",
                                   large ? "UICTContentSizeCategoryAccessibilityXXXL" : "UICTContentSizeCategoryL"]
            app.launch()
            let source = app.staticTexts["Synthetic Source"]
            XCTAssertTrue(source.waitForExistence(timeout: 10))
            source.tap()
            let pencil = app.buttons["Edit relationship with Synthetic Casey Example"]
            reveal(pencil, in: app)
            pencil.tap()
            let editor = app.navigationBars["Edit relationship"]
            XCTAssertTrue(editor.waitForExistence(timeout: 5))
            let action = app.buttons["Remove relationship"]
            reveal(action, in: app)
            XCTAssertGreaterThanOrEqual(action.frame.height, 44)
            let explanation = app.staticTexts["Removes only this relationship. Both people and their details stay."]
            reveal(explanation, in: app)
            // XCTest can calculate the same shared edge two ways. Allow
            // only floating-point noise, not visible overlap.
            XCTAssertGreaterThanOrEqual(explanation.frame.minY + 0.000001, action.frame.maxY)
            XCTAssertTrue(action.isHittable)
            capture(large ? "Remove relationship - largest text" : "Remove relationship - standard text", in: app)
            action.tap()
            let alert = app.alerts["Remove relationship?"]
            XCTAssertTrue(alert.waitForExistence(timeout: 5))
            alert.buttons["Cancel"].tap()
            XCTAssertTrue(editor.waitForExistence(timeout: 5))
            editor.buttons["Cancel"].tap()
            XCTAssertTrue(pencil.waitForExistence(timeout: 5))
            app.terminate()
        }
    }

    @MainActor func testStandaloneDestructiveActionsAtLargestText() {
        let app = XCUIApplication()
        app.launchArguments = ["--kin-preview", "index-pets", "-UIPreferredContentSizeCategoryName",
                               "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launch()
        defer { app.terminate() }
        let parent = app.staticTexts["Synthetic Index Parent"]
        XCTAssertTrue(parent.waitForExistence(timeout: 10))
        parent.tap()

        // Visit the pet editor first so the same profile starts near its top.
        let petRow = app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH %@ AND label CONTAINS %@", "pet-profile-row-", "Biscuit"
        )).firstMatch
        reveal(petRow, in: app)
        petRow.tap()
        let editor = app.navigationBars["Edit pet"]
        XCTAssertTrue(editor.waitForExistence(timeout: 5))
        let petAction = app.buttons["remove-pet"]
        reveal(petAction, in: app)
        XCTAssertGreaterThanOrEqual(petAction.frame.height, 44)
        petAction.tap()
        let petAlert = app.alerts["Remove Biscuit?"]
        XCTAssertTrue(petAlert.waitForExistence(timeout: 5))
        petAlert.buttons["Cancel"].tap()
        XCTAssertTrue(editor.waitForExistence(timeout: 5))
        editor.buttons["Cancel"].tap()

        app.navigationBars.buttons["Edit"].tap()
        let personEditor = app.navigationBars["Edit person"]
        XCTAssertTrue(personEditor.waitForExistence(timeout: 5))
        let personAction = app.buttons["Delete person"]
        reveal(personAction, in: app)
        XCTAssertGreaterThanOrEqual(personAction.frame.height, 44)
        personAction.tap()
        let personAlert = app.alerts["Delete Synthetic Index Parent?"]
        XCTAssertTrue(personAlert.waitForExistence(timeout: 5))
        personAlert.buttons["Cancel"].tap()
        XCTAssertTrue(personEditor.exists)
        personEditor.buttons["Cancel"].tap()
        XCTAssertTrue(app.navigationBars["Synthetic Index Parent"].waitForExistence(timeout: 5))
    }

    @MainActor private func reveal(_ control: XCUIElement, in app: XCUIApplication) {
        for _ in 0..<14 where !control.isHittable { app.swipeUp() }
        XCTAssertTrue(control.isHittable)
    }

    @MainActor private func capture(_ name: String, in app: XCUIApplication) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    @MainActor func testRelationshipActionsAtStandardSize() throws { try verify(large: false) }
    @MainActor func testRelationshipActionsAtLargestSize() throws { try verify(large: true) }

    @MainActor func testSharedActionAuditAtStandardSize() throws { try audit(large: false) }
    @MainActor func testSharedActionAuditAtLargestSize() throws { try audit(large: true) }
    @MainActor private func audit(large: Bool) throws {
        let app = XCUIApplication(); addTeardownBlock { app.terminate() }
        app.launchArguments = ["--kin-preview","relationship-action-control"]
        app.launchArguments += ["-UIPreferredContentSizeCategoryName",large ? "UICTContentSizeCategoryAccessibilityXXXL" : "UICTContentSizeCategoryL","-UIAccessibilityBoldTextEnabled",large ? "YES" : "NO"]
        app.launch()
        let action = app.buttons["Edit relationship with Synthetic Example"]
        XCTAssertTrue(action.waitForExistence(timeout: 10))
        XCTAssertTrue(action.isHittable)
        XCTAssertGreaterThanOrEqual(action.frame.height,44)
        let image = XCTAttachment(screenshot: app.screenshot())
        image.name = large ? "Shared control largest - synthetic" : "Shared control standard - synthetic"
        image.lifetime = .keepAlways; add(image)
        // No audit issues are filtered or marked as expected failures. Retain
        // native clipping diagnostics alongside real-profile layout assertions.
        try app.performAccessibilityAudit(for: [.contrast,.hitRegion,.textClipped,.trait]) { issue in
            print("Shared action audit: \(issue.compactDescription); \(issue.detailedDescription); element=\(issue.element?.label ?? "unresolved")")
            return false
        }
    }

    @MainActor private func verify(large: Bool) throws {
        let app = XCUIApplication()
        app.launchArguments = ["--kin-preview","relationship-actions"]
        app.launchArguments += ["-UIPreferredContentSizeCategoryName",large ? "UICTContentSizeCategoryAccessibilityXXXL" : "UICTContentSizeCategoryL","-UIAccessibilityBoldTextEnabled",large ? "YES" : "NO"]
        app.launch(); addTeardownBlock { app.terminate() }
        XCTAssertTrue(app.staticTexts["Synthetic Source"].waitForExistence(timeout: 10))
        app.staticTexts["Synthetic Source"].tap()
        let fixtures = [("Synthetic Casey Example","Partner status, Former"),
                        ("Synthetic Blair Example","Adoptive"),
                        ("Synthetic Alex Example","Step")]
        for (index,fixture) in fixtures.enumerated() {
            let action = app.buttons["Edit relationship with " + fixture.0]
            // Add actions now live together below every relationship. Returning
            // from one can leave this next edit row above the viewport.
            if large && index > 0 {
                for _ in 0..<5 { app.swipeDown() }
            }
            for _ in 0..<18 {
                if action.exists {
                    let frame = action.frame
                    if frame.minY >= 125 && frame.maxY <= app.frame.maxY - 65 && action.isHittable { break }
                }
                let origin = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5,dy: 0.72))
                origin.press(forDuration: 0.05,thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5,dy: 0.52)))
            }
            XCTAssertTrue(action.isHittable)
            let actionFrame = action.frame
            // Accessibility frames are converted between coordinate spaces and can
            // report a 44-point control as 43.99999999999994. Allow for that
            // rounding only; a genuinely shorter target still fails.
            XCTAssertGreaterThanOrEqual(actionFrame.height,44 - 0.01)
            XCTAssertGreaterThanOrEqual(actionFrame.width,44 - 0.01)
            XCTAssertGreaterThanOrEqual(actionFrame.minX,0)
            XCTAssertLessThanOrEqual(actionFrame.maxX,app.frame.maxX)
            if large { XCTAssertGreaterThan(actionFrame.height,44) }
            let addTitle = ["Add partner","Add child","Add parent"][index]
            let addAction = app.buttons[addTitle]
            // At accessibility sizes the add action can be below the fold.
            if !large && index == 1 { XCTAssertTrue(addAction.isHittable, "Preview shows both related actions together") }
            #if targetEnvironment(simulator)
            if index == 1 {
                XCTAssertTrue(app.launchArguments.contains("relationship-actions"))
                let image = XCTAttachment(screenshot: app.screenshot())
                image.name = large ? "Edit relationship button - largest text - synthetic" : "Edit relationship button - standard - synthetic"
                image.lifetime = .keepAlways; add(image)

            }
            #endif
            action.tap()
            XCTAssertTrue(app.navigationBars["Edit relationship"].waitForExistence(timeout: 5))
            if index == 0 { XCTAssertTrue(app.buttons[fixture.1].exists) }
            else {
                XCTAssertTrue(app.buttons["relationship-details"].label.contains(fixture.1))
                let parent = app.descendants(matching: .any).matching(identifier: "relationship-parent").firstMatch
                let child = app.descendants(matching: .any).matching(identifier: "relationship-child").firstMatch
                XCTAssertTrue(parent.label.contains(index == 1 ? "Synthetic Source" : fixture.0))
                XCTAssertTrue(child.label.contains(index == 1 ? fixture.0 : "Synthetic Source"))
            }
            app.navigationBars["Edit relationship"].buttons["Cancel"].tap()
            XCTAssertTrue(app.navigationBars["Synthetic Source"].waitForExistence(timeout: 5))
            XCTAssertTrue(action.exists, "Cancel preserves the same relationship action")
            for _ in 0..<20 {
                let visible = addAction.exists
                let frame = visible ? addAction.frame : .null
                if visible && addAction.isHittable && frame.minY >= 125 && frame.maxY <= app.frame.maxY - 65 { break }
                let movingUp = !visible || frame.maxY > app.frame.maxY - 65
                let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5,dy: movingUp ? 0.70 : 0.40))
                let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5,dy: 0.55))
                start.press(forDuration: 0.1,thenDragTo: end)
            }
            XCTAssertTrue(addAction.isHittable)
            XCTAssertGreaterThanOrEqual(addAction.frame.height,44)
            XCTAssertGreaterThanOrEqual(addAction.frame.width,44)
            addAction.tap()
            XCTAssertTrue(app.navigationBars[addTitle].waitForExistence(timeout: 5))
            app.navigationBars[addTitle].buttons["Cancel"].tap()
            XCTAssertTrue(app.navigationBars["Synthetic Source"].waitForExistence(timeout: 5))
        }
        app.navigationBars.buttons["Main list"].tap()
        app.buttons["people-menu"].tap(); app.buttons["Data Management"].tap()
        XCTAssertTrue(app.navigationBars["Data Management"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["5 people saved in this notebook."].exists,
                      "Opening and canceling relationship edits changes no people, including unlisted records")
        let scope = app.staticTexts.matching(NSPredicate(format: "label == %@","Delete every person saved in this Kin notebook, including people not on the Main list, and all their relationships, notes, photos, and pet records.")).firstMatch
        for _ in 0..<8 where !scope.exists { app.swipeUp() }
        XCTAssertTrue(scope.exists)
        XCTAssertFalse(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@","outside your main list")).firstMatch.exists)
        #if targetEnvironment(simulator)
        if !large {
            let image = XCTAttachment(screenshot: app.screenshot())
            image.name = "Delete scope sentence case - synthetic"; image.lifetime = .keepAlways; add(image)
        }
        #endif
        app.navigationBars["Data Management"].buttons.firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Main list"].waitForExistence(timeout: 5))
    }
}
