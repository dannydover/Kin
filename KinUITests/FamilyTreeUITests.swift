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
        app.buttons["people-menu"].tap(); app.buttons["Family Tree"].tap()
        XCTAssertTrue(app.navigationBars["Family tree"].waitForExistence(timeout: 5))
    }

    @MainActor func testGroupedQuickActionsAtBothTextSizes() {
        for large in [false, true] {
            let app = launch(largestText: large)
            defer { app.terminate() }
            openTree(app)
            if large {
                // Switch from the default List to see the pinned bar without scrolling past every generation.
                app.segmentedControls["family-tree-mode"].buttons["Tree"].tap()
                let chooser = app.buttons["Add relative"]
                XCTAssertTrue(chooser.waitForExistence(timeout: 5))
                XCTAssertFalse(app.buttons["quick-partner"].exists)
                capture("Family tree add chooser at largest text", app)
                chooser.tap()
                XCTAssertTrue(app.buttons["Add parent"].waitForExistence(timeout: 5))
                XCTAssertTrue(app.buttons["Add child"].exists)
                app.buttons["Add partner"].tap()
                let editor = app.navigationBars["Add partner"]
                XCTAssertTrue(editor.waitForExistence(timeout: 5))
                editor.buttons["Cancel"].tap()
                XCTAssertTrue(chooser.waitForExistence(timeout: 5))
            } else {
                let parent = app.buttons["quick-parent"]
                XCTAssertTrue(parent.waitForExistence(timeout: 5))
                let first = parent.frame
                for kind in ["parent", "partner", "child"] {
                    let action = app.buttons["quick-" + kind]
                    XCTAssertTrue(action.isHittable)
                    XCTAssertEqual(action.label, "Add " + kind)
                    let frame = action.frame
                    XCTAssertGreaterThanOrEqual(frame.height, 44 - 0.01)
                    XCTAssertEqual(frame.width, first.width, accuracy: 1)
                    XCTAssertEqual(frame.midY, first.midY, accuracy: 1)
                }
            }
        }
    }

    @MainActor func testTreeOpensOnYouShowsRecordedLinksAndOpensExistingEntries() {
        let app = launch(); defer { app.terminate() }
        openTree(app)
        let you = element(app, "family-tree-node-", labelled: "Synthetic You. You")
        XCTAssertTrue(you.waitForExistence(timeout: 5))
        let brother = element(app, "family-tree-node-", labelled: "Synthetic Brother. Brother")
        XCTAssertTrue(brother.exists)
        XCTAssertTrue(element(app, "family-tree-node-", labelled: "Synthetic River. Nephew").exists)
        XCTAssertTrue(element(app, "family-tree-node-", labelled: "Synthetic Stepfather. Stepfather").exists)
        XCTAssertTrue(element(app, "family-tree-node-", labelled: "Synthetic Cousin. First cousin").exists)
        // An unnamed person keeps a placeholder; an unlinked person is not invented into the tree.
        XCTAssertTrue(element(app, "family-tree-node-", labelled: "Person 11. Partner (status unknown)").exists)
        XCTAssertFalse(element(app, "family-tree-node-", labelled: "Synthetic Unconnected Friend").exists)
        XCTAssertTrue(you.label.contains("Parent (step): Synthetic Stepfather"))
        capture("Family tree", app)

        app.buttons["family-tree-options"].tap(); app.buttons["Zoom out"].tap()
        capture("Family tree zoomed out", app)

        // The line key is its own screen, so the tree keeps the focus.
        XCTAssertTrue(app.links["See the line key"].exists)
        app.buttons["family-tree-options"].tap(); app.buttons["Line key"].tap()
        XCTAssertTrue(app.navigationBars["Line key"].waitForExistence(timeout: 5))
        for entry in ["Biological parent", "Adoptive parent", "Step-parent", "Parent, type not specified",
                      "Former partner", "No parents recorded"] {
            let row = app.staticTexts[entry]
            for _ in 0..<4 where !row.exists { app.swipeUp() }
            XCTAssertTrue(row.exists, entry)
        }
        capture("Family tree line key", app)
        app.buttons["Done"].tap()
        XCTAssertTrue(you.waitForExistence(timeout: 5))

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

    @MainActor func testCurrentPartnersRelativesAppearInTreeAndList() {
        let app = launch(); defer { app.terminate() }
        openTree(app)
        app.buttons["family-tree-options"].tap(); app.buttons["Change center"].tap()
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap(); search.typeText("Synthetic Partner")
        element(app, "choose-person-", labelled: "Synthetic Partner").tap()
        XCTAssertTrue(element(app, "family-tree-node-", labelled: "Synthetic Partner. Center").waitForExistence(timeout: 5))
        for label in ["Synthetic Mother. Mother-in-law", "Synthetic Father. Father-in-law",
                      "Synthetic Brother. Brother-in-law", "Synthetic River. Nephew"] {
            XCTAssertTrue(element(app, "family-tree-node-", labelled: label).exists, label)
        }
        app.segmentedControls["family-tree-mode"].buttons["List"].tap()
        let mother = element(app, "family-tree-row-", labelled: "Synthetic Mother")
        for _ in 0..<5 where !mother.isHittable { app.swipeUp() }
        XCTAssertTrue(mother.label.contains("Mother-in-law"), mother.label)
        let nephew = element(app, "family-tree-row-", labelled: "Synthetic River")
        for _ in 0..<6 where !nephew.isHittable { app.swipeUp() }
        XCTAssertTrue(nephew.label.contains("Nephew"), nephew.label)
        capture("Family tree list centered on partner", app)
    }

    @MainActor func testDerivedKinshipIsExplainedAndFollowsLinkEdits() {
        let app = launch(); defer { app.terminate() }
        app.buttons["people-menu"].tap(); app.buttons["All People"].tap()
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

    @MainActor func testKinshipEditFollowsItsExplanationAtLargestText() {
        let app = launch(largestText: true)
        defer { app.terminate() }
        func reveal(_ item: XCUIElement) {
            for _ in 0..<16 {
                if item.exists && item.isHittable && item.frame.midY < app.frame.maxY - 44 { return }
                let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.7))
                start.press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.45)))
            }
            XCTFail("Could not reveal \(item)")
        }
        app.buttons["people-menu"].tap()
        app.buttons["All People"].tap()
        let brother = app.staticTexts["Synthetic Brother"]
        reveal(brother)
        brother.tap()
        let relationship = app.buttons["relationship-to-you"]
        reveal(relationship)
        relationship.tap()
        XCTAssertTrue(app.navigationBars["Kinship"].waitForExistence(timeout: 5))
        let fact = app.staticTexts["Synthetic Mother is Synthetic Brother’s biological parent."]
        let edit = app.buttons["Edit relationship between Synthetic Mother and Synthetic Brother"]
        reveal(fact)
        reveal(edit)
        XCTAssertTrue(fact.exists)
        XCTAssertGreaterThanOrEqual(edit.frame.minY + 1, fact.frame.maxY)
        XCTAssertGreaterThanOrEqual(edit.frame.width, app.frame.width - 80)
        capture("Kinship edit at largest text", app)
        edit.tap()
        let editor = app.navigationBars["Edit relationship"]
        XCTAssertTrue(editor.waitForExistence(timeout: 5))
        editor.buttons["Cancel"].tap()
        XCTAssertTrue(edit.waitForExistence(timeout: 5))
    }

    @MainActor func testLargestTextDefaultsToListAndKeepsActionsReachable() {
        let app = launch(largestText: true); defer { app.terminate() }
        openTree(app)
        XCTAssertTrue(app.segmentedControls["family-tree-mode"].buttons["List"].isSelected)
        let firstRow = element(app, "family-tree-row-", labelled: "Synthetic Grandmother")
        XCTAssertTrue(firstRow.waitForExistence(timeout: 5))
        // The intro and add actions scroll with the list, so people show under the first heading.
        XCTAssertTrue(firstRow.isHittable, "The first generation's people should be on screen")
        capture("Family tree list at largest text", app)
        app.navigationBars.buttons.firstMatch.tap()
        app.buttons["people-menu"].tap(); app.buttons["All People"].tap()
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

    @MainActor func testThreeBiologicalParentsAreAllListedForReview() {
        let app = launch(); defer { app.terminate() }
        openTree(app)
        element(app, "family-tree-node-", labelled: "Synthetic You. You").tap()
        XCTAssertTrue(app.navigationBars["Synthetic You"].waitForExistence(timeout: 5))
        let addParent = app.buttons["Add parent"]
        for _ in 0..<12 where !addParent.isHittable { app.swipeUp() }
        addParent.tap()
        // Parentage starts as biological, so a third parent conflicts with Mother and Father.
        let link = app.buttons["Link an existing person"]
        for _ in 0..<6 where !link.isHittable { app.swipeUp() }
        link.tap()
        let aunt = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@ AND label == %@", "existing-person-", "Synthetic Aunt")).firstMatch
        for _ in 0..<12 where !aunt.isHittable { app.swipeUp() }
        aunt.tap()
        XCTAssertTrue(app.navigationBars["Add relationship"].waitForExistence(timeout: 5))
        app.buttons["Save"].tap()
        XCTAssertTrue(app.navigationBars["Synthetic You"].waitForExistence(timeout: 5))

        let father = app.staticTexts["Synthetic Father"].firstMatch
        for _ in 0..<12 where !father.isHittable { app.swipeUp() }
        father.tap()
        XCTAssertTrue(app.navigationBars["Synthetic Father"].waitForExistence(timeout: 5))
        app.buttons["relationship-to-you"].tap()
        XCTAssertTrue(app.navigationBars["Kinship"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Synthetic You has more than two biological parents recorded. Check which parent links are biological."].exists)
        // All three conflicting links are listed for editing, not only the Father link on the path.
        for parent in ["Synthetic Mother", "Synthetic Father", "Synthetic Aunt"] {
            XCTAssertTrue(app.buttons["Edit relationship between \(parent) and Synthetic You"].exists, parent)
        }
        capture("Kinship conflict lists every biological parent", app)
    }

    @MainActor func testYoungerParentShowsBothBirthdaysForReview() {
        let app = launch(); defer { app.terminate() }
        openTree(app)
        // Record Partner (31) as a parent of Grandmother (80): the parent isn't older.
        element(app, "family-tree-node-", labelled: "Synthetic Grandmother").tap()
        XCTAssertTrue(app.navigationBars["Synthetic Grandmother"].waitForExistence(timeout: 5))
        let addParent = app.buttons["Add parent"]
        for _ in 0..<12 where !addParent.isHittable { app.swipeUp() }
        addParent.tap()
        let link = app.buttons["Link an existing person"]
        for _ in 0..<6 where !link.isHittable { app.swipeUp() }
        link.tap()
        let partner = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@ AND label == %@", "existing-person-", "Synthetic Partner")).firstMatch
        for _ in 0..<12 where !partner.isHittable { app.swipeUp() }
        partner.tap()
        XCTAssertTrue(app.navigationBars["Add relationship"].waitForExistence(timeout: 5))
        app.buttons["Save"].tap()
        XCTAssertTrue(app.navigationBars["Synthetic Grandmother"].waitForExistence(timeout: 5))

        let parentRow = app.staticTexts["Synthetic Partner"].firstMatch
        for _ in 0..<12 where !parentRow.isHittable { app.swipeUp() }
        parentRow.tap()
        XCTAssertTrue(app.navigationBars["Synthetic Partner"].waitForExistence(timeout: 5))
        let relation = app.buttons["relationship-to-you"]
        for _ in 0..<6 where !relation.isHittable { app.swipeUp() }
        relation.tap()
        XCTAssertTrue(app.navigationBars["Kinship"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Synthetic Partner is recorded as a parent of Synthetic Grandmother but isn’t older. Check their birthdays or this parent link."].exists)
        // Both birthdays and the parent link sit beside the problem, each editable here.
        for control in ["Edit Synthetic Partner’s birthday", "Edit Synthetic Grandmother’s birthday",
                        "Edit relationship between Synthetic Partner and Synthetic Grandmother"] {
            XCTAssertTrue(app.buttons[control].exists, control)
        }
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@ AND label ENDSWITH %@", "Born", "31 years")).firstMatch.exists)
        capture("Kinship conflict shows both birthdays", app)
        app.buttons["Edit Synthetic Grandmother’s birthday"].tap()
        XCTAssertTrue(app.navigationBars["Edit person"].waitForExistence(timeout: 5))
        app.buttons["Cancel"].tap()
        XCTAssertTrue(app.navigationBars["Kinship"].waitForExistence(timeout: 5))
    }

    @MainActor func testQuickEntryBuildsPartnerAndChildrenFromAnEmptyNotebook() {
        let app = XCUIApplication()
        app.launchArguments = ["--kin-preview", "empty"]
        app.launch(); defer { app.terminate() }
        XCTAssertTrue(app.buttons["people-menu"].waitForExistence(timeout: 10))
        openTree(app)
        // The shared primary button spans the content width, as on the home screen.
        let addFirst = app.buttons["Add your first person"]
        XCTAssertTrue(addFirst.waitForExistence(timeout: 5))
        XCTAssertGreaterThanOrEqual(addFirst.frame.height, 44)
        XCTAssertGreaterThanOrEqual(addFirst.frame.width, app.frame.width - 80)
        capture("Family tree empty state", app)
        addFirst.tap()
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
        XCTAssertTrue(kid.label.contains("Parent (biological): Synthetic Root"))
        XCTAssertTrue(element(app, "family-tree-node-", labelled: "Synthetic Kid B. Child").exists)
        capture("Quick entry result", app)

        // The same people are ordinary Kin entries; linked additions stay off the Main list.
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Synthetic Root"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["Partner 2"].exists)
        app.buttons["people-menu"].tap(); app.buttons["All People"].tap()
        XCTAssertTrue(app.staticTexts["Partner 2"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.cells.count, 4)
    }
}
