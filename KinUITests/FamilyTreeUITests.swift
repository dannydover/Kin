import XCTest

final class FamilyTreeUITests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }

    @MainActor private func launch(largestText: Bool = false) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["--kin-preview", "family-tree"]
            + (largestText ? ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"] : [])
        app.launch()
        XCTAssertTrue(app.buttons["people-menu"].waitForExistence(timeout: 10))
        return app
    }
    @MainActor private func capture(_ name: String, _ app: XCUIApplication) {
        #if targetEnvironment(simulator)
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = name; screenshot.lifetime = .keepAlways
        add(screenshot)
        #endif
    }
    @MainActor private func element(_ app: XCUIApplication, _ prefix: String, labelled label: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH %@ AND label BEGINSWITH %@", prefix, label)).firstMatch
    }
    @MainActor private func openTree(_ app: XCUIApplication) {
        app.buttons["people-menu"].tap(); app.buttons["Family tree"].tap()
        XCTAssertTrue(app.navigationBars["Family tree"].waitForExistence(timeout: 5))
    }

    @MainActor func testTreeOpensOnYouShowsRecordedLinksAndOpensExistingEntries() {
        let app = launch(); defer { app.terminate() }
        openTree(app)
        let you = element(app, "family-tree-node-", labelled: "Synthetic You. You")
        XCTAssertTrue(you.waitForExistence(timeout: 5))
        let brother = element(app, "family-tree-node-", labelled: "Synthetic Brother. Brother")
        XCTAssertTrue(brother.exists)
        XCTAssertTrue(element(app, "family-tree-node-", labelled: "Synthetic Stepfather. Stepfather").exists)
        XCTAssertTrue(element(app, "family-tree-node-", labelled: "Synthetic Cousin. First cousin").exists)
        // An unnamed person keeps a placeholder; an unlinked person is not invented into the tree.
        XCTAssertTrue(element(app, "family-tree-node-", labelled: "Person 11. Partner (status unknown)").exists)
        XCTAssertFalse(element(app, "family-tree-node-", labelled: "Synthetic Unconnected Friend").exists)
        XCTAssertTrue(you.label.contains("Parent (step): Synthetic Stepfather"))
        capture("Family tree", app)

        app.buttons["family-tree-options"].tap(); app.buttons["Zoom out"].tap()
        capture("Family tree zoomed out", app)

        brother.tap()
        XCTAssertTrue(app.navigationBars["Synthetic Brother"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["relationship-to-you"].exists)
        capture("Entry opened from tree", app)
        app.navigationBars.buttons["Family tree"].tap()
        XCTAssertTrue(you.waitForExistence(timeout: 5))

        app.segmentedControls["family-tree-mode"].buttons["List"].tap()
        XCTAssertTrue(app.staticTexts["2 generations older"].waitForExistence(timeout: 5))
        XCTAssertTrue(element(app, "family-tree-row-", labelled: "Synthetic Grandmother").exists)
        capture("Family tree list", app)
    }

    @MainActor func testDerivedKinshipIsExplainedAndFollowsLinkEdits() {
        let app = launch(); defer { app.terminate() }
        app.buttons["people-menu"].tap(); app.buttons["All people"].tap()
        app.staticTexts["Synthetic Brother"].tap()
        XCTAssertTrue(app.navigationBars["Synthetic Brother"].waitForExistence(timeout: 5))
        let relation = app.buttons["relationship-to-you"]
        XCTAssertTrue(relation.label.contains("Brother"))
        capture("Profile with derived kinship", app)
        relation.tap()
        XCTAssertTrue(app.navigationBars["Kinship"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Synthetic Brother and Synthetic You are brothers."].exists)
        XCTAssertTrue(app.staticTexts["The recorded parents don’t establish whether this is full or half."].exists)
        XCTAssertTrue(app.staticTexts["Synthetic Mother is Synthetic Brother’s biological parent."].exists)
        capture("Kinship explanation", app)

        // Removing a supporting link recomputes the result; nothing stale remains.
        app.buttons["Edit relationship between Synthetic Mother and Synthetic Brother"].tap()
        let remove = app.buttons["Remove relationship"]
        XCTAssertTrue(remove.waitForExistence(timeout: 5)); remove.tap()
        app.alerts.buttons.matching(identifier: "confirm-unlink").firstMatch.tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "No connection is recorded between")).firstMatch.waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["Synthetic Brother and Synthetic You are brothers."].exists)
        capture("Kinship after removing link", app)
    }

    @MainActor func testLargestTextDefaultsToListAndKeepsActionsReachable() {
        let app = launch(largestText: true); defer { app.terminate() }
        openTree(app)
        XCTAssertTrue(app.segmentedControls["family-tree-mode"].buttons["List"].isSelected)
        XCTAssertTrue(element(app, "family-tree-row-", labelled: "Synthetic Grandmother").waitForExistence(timeout: 5))
        capture("Family tree list at largest text", app)
        app.navigationBars.buttons.firstMatch.tap()
        app.buttons["people-menu"].tap(); app.buttons["All people"].tap()
        app.staticTexts["Synthetic Aunt"].tap()
        // "This is me" lives at the bottom of Edit person, not on the profile.
        XCTAssertTrue(app.navigationBars["Synthetic Aunt"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["This is me"].exists)
        app.navigationBars.buttons["Edit"].tap()
        XCTAssertTrue(app.navigationBars["Edit person"].waitForExistence(timeout: 5))
        let action = app.buttons["This is me"]
        for _ in 0..<12 where !action.isHittable { app.swipeUp() }
        XCTAssertTrue(action.isHittable)
        capture("Profile at largest text", app)
        action.tap()
        XCTAssertTrue(app.alerts["Change who you are in Kin?"].waitForExistence(timeout: 5))
        app.alerts.buttons["Cancel"].tap()
        XCTAssertTrue(action.exists)
        XCTAssertTrue(app.navigationBars["Edit person"].exists)
    }

    @MainActor func testQuickEntryBuildsPartnerAndChildrenFromAnEmptyNotebook() {
        let app = XCUIApplication()
        app.launchArguments = ["--kin-preview", "empty"]
        app.launch(); defer { app.terminate() }
        XCTAssertTrue(app.buttons["people-menu"].waitForExistence(timeout: 10))
        openTree(app)
        app.buttons["Add your first person"].tap()
        let first = app.textFields["First name (optional)"]
        XCTAssertTrue(first.waitForExistence(timeout: 5))
        first.tap(); first.typeText("Synthetic Root"); app.buttons["Save"].tap()
        XCTAssertTrue(element(app, "family-tree-node-", labelled: "Synthetic Root. Center").waitForExistence(timeout: 5))

        // A partner with no name keeps a placeholder, and the status is not assumed.
        app.buttons["quick-partner"].tap()
        XCTAssertTrue(app.navigationBars["Add partner"].waitForExistence(timeout: 5))
        app.buttons["Save"].tap()
        XCTAssertTrue(element(app, "family-tree-node-", labelled: "Partner 2. Partner (status unknown)").waitForExistence(timeout: 5))

        app.buttons["quick-child"].tap()
        XCTAssertTrue(first.waitForExistence(timeout: 5))
        first.tap(); first.typeText("Synthetic Kid A"); app.buttons["Save and add another"].tap()
        XCTAssertTrue(app.staticTexts["Added"].waitForExistence(timeout: 5))
        first.tap(); first.typeText("Synthetic Kid B"); app.buttons["Save"].tap()
        let kid = element(app, "family-tree-node-", labelled: "Synthetic Kid A. Child")
        XCTAssertTrue(kid.waitForExistence(timeout: 5))
        XCTAssertTrue(kid.label.contains("Parent (type unspecified): Synthetic Root"))
        XCTAssertTrue(element(app, "family-tree-node-", labelled: "Synthetic Kid B. Child").exists)
        capture("Quick entry result", app)

        // The same people are ordinary Kin entries; linked additions stay off the Main list.
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Synthetic Root"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["Partner 2"].exists)
        app.buttons["people-menu"].tap(); app.buttons["All people"].tap()
        XCTAssertTrue(app.staticTexts["Partner 2"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.cells.count, 4)
    }
}
