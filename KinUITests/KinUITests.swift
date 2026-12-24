import XCTest
import Contacts
import UIKit

/// Details is the last profile section. Load its rows before checking optional facts.
@MainActor func revealProfileDetails(in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
    let visibility = app.staticTexts["List visibility"]
    for _ in 0..<5 where !visibility.isHittable { app.swipeUp() }
    XCTAssertTrue(visibility.isHittable, file: file, line: line)
    XCTAssertTrue(app.staticTexts["Details"].exists, file: file, line: line)
}

final class KinUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
        let status = CNContactStore.authorizationStatus(for: .contacts)
        let label: String
        switch status {
        case .notDetermined: label = "notDetermined"
        case .restricted: label = "restricted"
        case .denied: label = "denied"
        case .authorized: label = "authorized"
        case .limited: label = "limited"
        @unknown default: label = "unknown"
        }
        print("KIN_CI_AUTH \(label)")
    }
    @MainActor func testNormalColdLaunchCreatesAndPersistsUncategorizedPerson() throws {
        #if targetEnvironment(simulator)
        // Exercise the actual normal notebook, without fixture or test-store arguments.
        let app = XCUIApplication()
        app.launchArguments = []
        addTeardownBlock { app.terminate() }
        app.launch()
        XCTAssertTrue(app.buttons["Add person"].waitForExistence(timeout: 15))
        XCTAssertFalse(app.staticTexts["Notebook locked"].exists)
        let name = "Synthetic Cold Launch " + String(UUID().uuidString.prefix(8))
        let add = app.buttons.matching(identifier: "Add person")
        guard requireTestState(app, "Add person action ready", {
            add.count == 1 && add.element.isHittable
        }) else { return }
        add.element.tap()
        let editor = app.navigationBars["Add person"]
        let firstName = app.textFields["First name (optional)"]
        guard requireTestState(app, "New person editor ready", {
            editor.exists && editor.isHittable && firstName.isHittable
        }) else { return }
        firstName.tap(); firstName.typeText(name)
        guard requireTestState(app, "New person name entered", {
            firstName.value as? String == name
        }) else { return }
        let save = editor.buttons.matching(identifier: "Save")
        guard requireTestState(app, "Save enabled", {
            save.count == 1 && save.element.isEnabled && save.element.isHittable
        }) else { return }
        save.element.tap()
        guard requireTestState(app, "Direct save opens saved profile", {
            app.navigationBars[name].exists && !editor.exists
        }) else { return }
        app.navigationBars.buttons["Main list"].tap()
        guard requireTestState(app, "Saved person returned to exact index row", {
            !editor.exists && app.staticTexts[name].exists
                && app.cells.containing(.staticText, identifier: name).count == 1
        }) else { return }
        app.terminate(); app.launch()
        XCTAssertTrue(app.staticTexts[name].waitForExistence(timeout: 15))
        XCTAssertFalse(app.staticTexts["Notebook locked"].exists)
        XCTAssertEqual(app.cells.containing(.staticText, identifier: name).count, 1)
        app.staticTexts[name].tap()
        XCTAssertTrue(app.navigationBars[name].waitForExistence(timeout: 5))
        #else
        throw XCTSkip("Normal notebook startup regression requires an isolated simulator.")
        #endif
    }

    // Retained in the manual broad UI suite: includes the real Friend toggle.
    @MainActor func testNormalColdLaunchOpensNotebookAndPreservesSavedPerson() throws {
        #if targetEnvironment(simulator)
        // Run only in a fresh isolated simulator: exercise the normal notebook,
        // with no preview/test-store arguments, including in Release builds.
        let app = XCUIApplication()
        app.launchArguments = []
        addTeardownBlock { app.terminate() }
        app.launch()
        XCTAssertTrue(app.buttons["Add person"].waitForExistence(timeout: 15))
        XCTAssertFalse(app.staticTexts["Notebook locked"].exists)
        let name = "Synthetic Cold Launch " + String(UUID().uuidString.prefix(8))
        addPerson(app, name: name)
        app.terminate()
        app.launch()
        XCTAssertTrue(app.staticTexts[name].waitForExistence(timeout: 15))
        XCTAssertFalse(app.staticTexts["Notebook locked"].exists)
        app.staticTexts[name].tap()
        XCTAssertTrue(app.navigationBars[name].waitForExistence(timeout: 5))
        #else
        throw XCTSkip("Normal notebook startup regression requires an isolated simulator.")
        #endif
    }
    @MainActor func testSyntheticUnnamedDraftReviewOmitsTemporaryIdentityInEveryCreationFlow() throws {
        let app = XCUIApplication(); app.launchArguments = ["--kin-test-notebook", UUID().uuidString, "--kin-ui-fixture", "named-friend", "--kin-ui-synthetic-contact"]
        app.launch(); addTeardownBlock { app.terminate() }
        XCTAssertTrue(app.staticTexts["Synthetic Named"].waitForExistence(timeout: 5))
        let routes = ["Add person","Add child","Add partner","Add parent"]
        for route in routes {
            if route == "Add person" { app.buttons[route].tap() }
            else {
                app.staticTexts["Synthetic Named"].tap(); reveal(app.buttons[route],in: app); app.buttons[route].tap()
                app.buttons["Create new person"].tap()
            }
            app.buttons["Import from Contacts"].tap()
            let fixture = app.buttons["synthetic-contact-selection"]
            XCTAssertTrue(fixture.waitForExistence(timeout: 10)); fixture.tap()
            XCTAssertTrue(app.navigationBars["Contact birth information"].waitForExistence(timeout: 10))
            // Preserve XCTest's identifier/title/label/value/placeholder match
            // semantics while resolving the five absent identities together.
            let excluded = ["contact-current-draft", "Person 0", "Parent 0", "Child 0", "Partner 0"] as NSArray
            let absentIdentities = NSPredicate(format:
                "identifier IN %@ OR title IN %@ OR label IN %@ OR value IN %@ OR placeholderValue IN %@",
                excluded, excluded, excluded, excluded, excluded)
            XCTAssertEqual(app.staticTexts.matching(absentIdentities).count, 0,
                           "The import review must not expose a temporary draft identity.")
            XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "contact-selected-contact").firstMatch.label.contains("John Appleseed"))
            if route == "Add parent" { capture(app,"New unnamed parent import review has no temporary identity") }
            app.buttons["contact-cancel"].tap()
            requireDismissal(app.navigationBars["Contact birth information"], destination: app.navigationBars["Add person"].buttons["Cancel"])
            XCTAssertEqual(app.textFields["First name (optional)"].value as? String,"First name")
            app.navigationBars["Add person"].buttons["Cancel"].tap()
            if route != "Add person" {
                app.navigationBars[route].buttons["Cancel"].tap(); app.navigationBars.buttons["Main list"].tap()
            }
        }
        openAllPeople(app); XCTAssertEqual(app.cells.count,1)
        app.staticTexts["Synthetic Named"].tap(); reveal(app.buttons["Add parent"],in: app); app.buttons["Add parent"].tap()
        app.buttons["Create new person"].tap(); app.buttons["Save"].tap()
        // Review/cancel never creates an identity or consumes the next saved reference.
        XCTAssertTrue(app.staticTexts["Parent 2"].waitForExistence(timeout: 5))
    }
    @MainActor func testRelationshipRoleLabelsFromBothDirectionsAndForPartners() {
        let app = XCUIApplication(); app.launchArguments = ["--kin-test-notebook", UUID().uuidString, "--kin-ui-fixture", "role-label-friends"]
        app.launch(); addTeardownBlock { app.terminate() }
        XCTAssertTrue(app.staticTexts["Synthetic A"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Synthetic B"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Synthetic Child"].waitForExistence(timeout: 5))
        app.staticTexts["Synthetic A"].tap(); app.buttons["Add child"].tap(); chooseExistingPerson(app,name: "Synthetic Child")
        assertParentRoles(app,parent: "Synthetic A",child: "Synthetic Child")
        capture(app,"Add child clearly labels parent and child")
        app.buttons["Save"].tap(); app.buttons["Edit relationship with Synthetic Child"].tap()
        assertParentRoles(app,parent: "Synthetic A",child: "Synthetic Child")
        app.navigationBars["Edit relationship"].buttons["Cancel"].tap()
        app.staticTexts["Synthetic Child"].tap()
        app.buttons["Edit relationship with Synthetic A"].tap()
        assertParentRoles(app,parent: "Synthetic A",child: "Synthetic Child")
        app.navigationBars["Edit relationship"].buttons["Cancel"].tap()
        reveal(app.buttons["Add parent"],in: app); app.buttons["Add parent"].tap(); chooseExistingPerson(app,name: "Synthetic B")
        assertParentRoles(app,parent: "Synthetic B",child: "Synthetic Child")
        capture(app,"Add parent clearly labels selected parent and current child")
        app.navigationBars["Add relationship"].buttons["Cancel"].tap(); backToRelationshipOptions(app,title: "Add parent"); app.navigationBars["Add parent"].buttons["Cancel"].tap()
        app.navigationBars.buttons["Synthetic A"].tap()
        app.buttons["Add partner"].tap(); chooseExistingPerson(app,name: "Synthetic B")
        assertPartnerRoles(app,names: ["Synthetic A","Synthetic B"])
        capture(app,"Partner labels are symmetric")
        app.buttons["Save"].tap(); app.buttons["Edit relationship with Synthetic B"].tap()
        assertPartnerRoles(app,names: ["Synthetic A","Synthetic B"])
        app.navigationBars["Edit relationship"].buttons["Cancel"].tap()
        app.staticTexts["Synthetic B"].tap(); app.buttons["Edit relationship with Synthetic A"].tap()
        assertPartnerRoles(app,names: ["Synthetic A","Synthetic B"])
    }
    @MainActor func testRelationshipRoleLabelsWrapLongNamesAtLargestDynamicType() {
        let app = XCUIApplication(); app.launchArguments = ["--kin-test-notebook", UUID().uuidString]
        let parent = "Alexandria Synthetic Parent With A Long Family Name"
        let child = "Christopher Synthetic Child With A Long Family Name"
        app.launch(); addTeardownBlock { app.terminate() }; addPerson(app,name: parent); addPerson(app,name: child)
        app.terminate(); app.launchArguments += ["-UIPreferredContentSizeCategoryName","UICTContentSizeCategoryAccessibilityXXXL"]; app.launch()
        app.staticTexts[parent].tap(); reveal(app.buttons["Add child"],in: app); app.buttons["Add child"].tap()
        chooseExistingPerson(app,name: child)
        for (role,name) in [("Parent",parent),("Child",child)] {
            let row = app.descendants(matching: .any).matching(identifier: "relationship-" + role.lowercased()).firstMatch
            revealPrecisely(row,in: app)
            XCTAssertEqual(row.label,role + ": " + name)
            XCTAssertTrue(row.isHittable)
            XCTAssertGreaterThan(row.frame.height,100)
            XCTAssertGreaterThanOrEqual(row.frame.minY,145)
            XCTAssertLessThanOrEqual(row.frame.maxY,app.frame.maxY - 100)
            capture(app,"Largest Dynamic Type complete long " + role + " name and role")
        }
        XCTAssertTrue(app.navigationBars["Add relationship"].buttons["Save"].isHittable)
        XCTAssertTrue(app.navigationBars["Add relationship"].buttons["Cancel"].isHittable)
        app.navigationBars["Add relationship"].buttons["Cancel"].tap()
        backToRelationshipOptions(app,title: "Add child")
        app.navigationBars["Add child"].buttons["Cancel"].tap()
        XCTAssertFalse(app.buttons["Edit relationship with " + child].exists)
    }
    @MainActor private func cancelRelationshipDraft(_ app: XCUIApplication, parent: String, child: String) throws {
        assertParentRoles(app, parent: parent, child: child)
        let bar = app.navigationBars["Add relationship"]
        XCTAssertTrue(bar.waitForExistence(timeout: 5))
        let matches = bar.buttons.matching(identifier: "Cancel")
        // Navigation transitions can temporarily expose both cancellation items.
        // Never choose arbitrarily if more than one remains actionable.
        let unique = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            matches.allElementsBoundByIndex.filter { $0.isHittable }.count == 1
        }, object: bar)
        let result = XCTWaiter.wait(for: [unique], timeout: 10)
        let actionable = matches.allElementsBoundByIndex.filter { $0.isHittable }
        guard result == .completed && actionable.count == 1 else {
            capture(app, "Relationship cancellation did not settle uniquely")
            let hierarchy = XCTAttachment(string: app.debugDescription)
            hierarchy.name = "Ambiguous relationship Cancel hierarchy"
            hierarchy.lifetime = .keepAlways; add(hierarchy)
            XCTFail("Expected exactly one hittable Cancel in Add relationship; found \(actionable.count).")
            throw NSError(domain: "KinUITests.RelationshipCancel", code: 1)
        }
        actionable[0].tap()
        backToRelationshipOptions(app,title: "Add parent")
        XCTAssertTrue(app.navigationBars["Add parent"].waitForExistence(timeout: 5))
    }
    @MainActor private func assertParentRoles(_ app: XCUIApplication,parent: String,child: String) {
        let parentRow = app.descendants(matching: .any).matching(identifier: "relationship-parent").firstMatch
        let childRow = app.descendants(matching: .any).matching(identifier: "relationship-child").firstMatch
        XCTAssertTrue(parentRow.waitForExistence(timeout: 5)); XCTAssertTrue(childRow.exists)
        XCTAssertEqual(parentRow.label,"Parent: " + parent); XCTAssertEqual(childRow.label,"Child: " + child)
        XCTAssertLessThan(parentRow.frame.minY,childRow.frame.minY)
    }
    @MainActor private func assertPartnerRoles(_ app: XCUIApplication,names: Set<String>) {
        let first = app.descendants(matching: .any).matching(identifier: "relationship-partner-first").firstMatch
        let second = app.descendants(matching: .any).matching(identifier: "relationship-partner-second").firstMatch
        XCTAssertTrue(first.waitForExistence(timeout: 5)); XCTAssertTrue(second.exists)
        XCTAssertEqual(Set([first.label,second.label]),Set(names.map { "Partner: " + $0 }))
        XCTAssertFalse(app.descendants(matching: .any).matching(identifier: "relationship-parent").firstMatch.exists)
        XCTAssertFalse(app.descendants(matching: .any).matching(identifier: "relationship-child").firstMatch.exists)
    }
    // Separate complete scenarios keep the unchanged per-test runtime bound meaningful.
    @MainActor private func prepareYoungPersonAndExistingParent() -> XCUIApplication {
        let app = XCUIApplication(); addTeardownBlock { app.terminate() }; app.launchArguments = ["--kin-test-notebook", UUID().uuidString, "--kin-ui-fixture", "young-parent-friends"]
        app.launch(); XCTAssertTrue(app.staticTexts["Synthetic Young"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["Synthetic Existing Parent"].waitForExistence(timeout: 10))
        app.staticTexts["Synthetic Young"].tap(); app.navigationBars.buttons["Edit"].tap()
        let birth = editorBirthInformation(app, expected: "Birth information, Unknown")
        birth.tap(); app.buttons["Estimated age"].tap()
        XCTAssertTrue(app.navigationBars["Age in years"].waitForExistence(timeout: 5))
        app.navigationBars["Age in years"].buttons["Cancel"].tap()
        XCTAssertTrue(birth.label.contains("Unknown"))
        birth.tap(); app.buttons["Estimated age"].tap()
        XCTAssertTrue(app.navigationBars["Age in years"].waitForExistence(timeout: 5))
        chooseAge(app,value: 3); app.buttons["Save"].tap()
        XCTAssertFalse(app.buttons["Add child"].exists); XCTAssertFalse(app.buttons["Add partner"].exists)
        return app
    }
    @MainActor private func linkExistingBiologicalParent(_ app: XCUIApplication) {
        app.buttons["Add parent"].tap(); app.buttons["relationship-details"].tap(); app.buttons["Parent relationship, Biological"].tap(); app.buttons["Biological"].tap()
        chooseExistingPerson(app,name: "Synthetic Existing Parent"); app.buttons["Save"].tap()
        XCTAssertTrue(app.staticTexts["Biological parent"].waitForExistence(timeout: 5))
    }
    @MainActor func testAddParentsReuseAndCancel() throws {
        let app = prepareYoungPersonAndExistingParent()
        app.buttons["Add parent"].tap()
        XCTAssertTrue(app.buttons["relationship-details"].exists)
        XCTAssertFalse(app.buttons["Parent relationship, Biological"].exists)
        XCTAssertFalse(app.buttons["Synthetic Young"].exists)
        chooseExistingPerson(app,name: "Synthetic Existing Parent")
        try cancelRelationshipDraft(app, parent: "Synthetic Existing Parent", child: "Synthetic Young")
        app.navigationBars["Add parent"].buttons["Cancel"].tap()
        XCTAssertFalse(app.buttons["Edit relationship with Synthetic Existing Parent"].exists)
        app.buttons["Add parent"].tap(); app.buttons["relationship-details"].tap(); app.buttons["Parent relationship, Biological"].tap(); app.buttons["Biological"].tap()
        chooseExistingPerson(app,name: "Synthetic Existing Parent"); app.buttons["Save"].tap()
        XCTAssertTrue(app.staticTexts["Biological parent"].waitForExistence(timeout: 5))
    }
    @MainActor func testAddParentsDuplicateRejectionPreservesBothPeople() throws {
        let app = prepareYoungPersonAndExistingParent()
        linkExistingBiologicalParent(app)
        // Re-selecting a linked person must reject the duplicate without changing either person.
        app.buttons["Add parent"].tap(); chooseExistingPerson(app,name: "Synthetic Existing Parent"); app.buttons["Save"].tap()
        XCTAssertTrue(app.alerts["Couldn’t finish"].waitForExistence(timeout: 5)); app.alerts.buttons["OK"].tap()
        try cancelRelationshipDraft(app, parent: "Synthetic Existing Parent", child: "Synthetic Young"); app.navigationBars["Add parent"].buttons["Cancel"].tap()
    }
    @MainActor func testAddParentsReverseCycleRejectionAndDraftCancellation() throws {
        let app = prepareYoungPersonAndExistingParent()
        linkExistingBiologicalParent(app)
        app.staticTexts["Synthetic Existing Parent"].tap()
        XCTAssertTrue(app.navigationBars["Synthetic Existing Parent"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Synthetic Young"].exists)
        // The reverse link would create a cycle and must also fail visibly.
        reveal(app.buttons["Add parent"],in: app); app.buttons["Add parent"].tap()
        chooseExistingPerson(app,name: "Synthetic Young"); app.buttons["Save"].tap()
        XCTAssertTrue(app.alerts["Couldn’t finish"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.alerts.staticTexts["This would make someone their own ancestor. Check the parent and child you selected."].exists)
        app.alerts.buttons["OK"].tap(); try cancelRelationshipDraft(app, parent: "Synthetic Young", child: "Synthetic Existing Parent"); app.navigationBars["Add parent"].buttons["Cancel"].tap()
        app.navigationBars.buttons["Synthetic Young"].tap()
        XCTAssertTrue(app.navigationBars["Synthetic Young"].waitForExistence(timeout: 5))
    }
    @MainActor func testAddParentsCreatePersistNavigateAndUnlink() throws {
        let app = prepareYoungPersonAndExistingParent()
        linkExistingBiologicalParent(app)
        app.buttons["Add parent"].tap(); app.buttons["relationship-details"].tap(); app.buttons["Parent relationship, Biological"].tap(); app.buttons["Step"].tap()
        app.buttons["Create new person"].tap(); app.buttons["Save"].tap()
        XCTAssertTrue(app.staticTexts["Parent 3"].waitForExistence(timeout: 5)); XCTAssertTrue(app.staticTexts["Step parent"].exists)
        capture(app,"Young profile with two explicitly added parents")
        app.terminate(); app.launch()
        let youngRow = app.cells.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Synthetic Young"))
        XCTAssertEqual(youngRow.count,1); youngRow.element.tap()
        let oldParent = app.buttons["Edit relationship with Synthetic Existing Parent"]
        let stepParent = app.staticTexts["Parent 3"]
        let relationshipEditor = app.navigationBars["Edit relationship"]
        let removeAlert = app.alerts["Remove relationship?"]
        let remove = app.buttons["Remove relationship"]
        oldParent.tap()
        remove.tap()
        removeAlert.buttons["Cancel"].tap()
        XCTAssertTrue(removeAlert.waitForNonExistence(timeout: 5))
        XCTAssertTrue(remove.isHittable)
        remove.tap()
        // The native alert exposes nested button copies with the same identifier.
        let confirm = removeAlert.buttons.matching(identifier: "confirm-unlink").firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        XCTAssertTrue(confirm.isHittable)
        confirm.tap()
        requireDismissal(relationshipEditor, destination: stepParent)
        XCTAssertTrue(oldParent.waitForNonExistence(timeout: 5))
        XCTAssertTrue(stepParent.exists)

        app.terminate()
        app.launch()
        XCTAssertTrue(youngRow.firstMatch.waitForExistence(timeout: 10))
        XCTAssertEqual(youngRow.count, 1); youngRow.element.tap()
        XCTAssertTrue(stepParent.waitForExistence(timeout: 5))
        XCTAssertFalse(oldParent.exists)
        app.navigationBars.buttons["Main list"].tap(); openAllPeople(app)
        XCTAssertTrue(app.staticTexts["Synthetic Existing Parent"].exists); XCTAssertTrue(app.staticTexts["Parent 3"].exists)
    }
    @MainActor func testSyntheticAddParentUsesSharedContactsReviewAndKeepsNewParentUnlisted() throws {
        let app = XCUIApplication(); app.launchArguments = ["--kin-test-notebook", UUID().uuidString, "--kin-ui-fixture", "named-friend", "--kin-ui-synthetic-contact"]
        app.launch(); addTeardownBlock { app.terminate() }
        XCTAssertTrue(app.staticTexts["Synthetic Named"].waitForExistence(timeout: 5))
        app.staticTexts["Synthetic Named"].tap(); reveal(app.buttons["Add parent"],in: app); app.buttons["Add parent"].tap()
        app.buttons["Create new person"].tap()
        XCTAssertTrue(app.buttons["Save"].isEnabled)
        app.buttons["gender-choice"].tap(); app.buttons["Unspecified"].tap()
        func selectSample() throws {
            app.buttons["Import from Contacts"].tap()
            let selection = app.buttons["synthetic-contact-selection"]
            XCTAssertTrue(selection.waitForExistence(timeout: 5)); selection.tap()
            XCTAssertTrue(app.navigationBars["Contact birth information"].waitForExistence(timeout: 10))
            XCTAssertFalse(app.staticTexts["contact-current-draft"].exists)
            XCTAssertFalse(app.staticTexts["Person 0"].exists)
            let gender = app.buttons["contact-gender-choice"]; reveal(gender,in: app)
            XCTAssertEqual(gender.value as? String,"Unspecified", "An explicit earlier draft choice survives import review")
        }
        try selectSample(); app.buttons["contact-cancel"].tap()
        requireDismissal(app.navigationBars["Contact birth information"], destination: app.navigationBars["Add person"].buttons["Cancel"])
        XCTAssertEqual(app.buttons["gender-choice"].value as? String,"Unspecified")
        XCTAssertEqual(app.textFields["First name (optional)"].value as? String,"First name")
        try selectSample(); reveal(app.buttons["Import and Save without photo"],in: app)
        app.buttons["Import and Save without photo"].tap()
        XCTAssertTrue(app.staticTexts["John Appleseed"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Biological parent"].exists)
        app.staticTexts["John Appleseed"].tap()
        XCTAssertTrue(app.navigationBars["John Appleseed"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Family"].exists)
        XCTAssertTrue(app.staticTexts["Synthetic Named"].exists)
        capture(app,"Imported parent links back to the original child")
        revealProfileDetails(in: app)
        XCTAssertFalse(app.staticTexts["Gender"].exists)
        XCTAssertFalse(app.staticTexts["Unspecified"].exists)
        app.navigationBars.buttons["Edit"].tap()
        XCTAssertEqual(app.buttons["gender-choice"].value as? String, "Unspecified")
        app.navigationBars["Edit person"].buttons["Cancel"].tap()
        app.terminate(); app.launch()
        XCTAssertFalse(app.staticTexts["John Appleseed"].exists)
        app.staticTexts["Synthetic Named"].tap(); reveal(app.staticTexts["John Appleseed"],in: app)
        XCTAssertTrue(app.staticTexts["John Appleseed"].exists)
        app.navigationBars.buttons["Main list"].tap(); openAllPeople(app)
        XCTAssertEqual(app.staticTexts.matching(identifier: "John Appleseed").count,1)
    }
    @MainActor func testSharedEditorUnlistedRecoveryCancelAndRelaunch() {
        let app = XCUIApplication()
        app.launchArguments = ["--kin-test-notebook", UUID().uuidString]
        app.launch(); addTeardownBlock { app.terminate() }
        app.buttons["Add person"].tap()
        XCTAssertTrue(app.buttons["Save"].isEnabled)
        app.textFields["First name (optional)"].tap()
        app.textFields["First name (optional)"].typeText("Synthetic Parent")
        editorToggle("Friend", in: app).tap()
        XCTAssertTrue(app.buttons["Save"].isEnabled)
        app.buttons["Save"].tap()
        XCTAssertTrue(app.navigationBars["Synthetic Parent"].waitForExistence(timeout: 5))
        let parentEdits = app.navigationBars["Synthetic Parent"].buttons.matching(
            NSPredicate(format: "label == %@ AND identifier BEGINSWITH %@", "Edit", "edit-person-"))
        XCTAssertEqual(parentEdits.count, 1)
        let parentEditID = parentEdits.element.identifier
        XCTAssertNotNil(UUID(uuidString: String(parentEditID.dropFirst("edit-person-".count))))
        app.buttons["Add child"].tap()
        app.buttons["Create new person"].tap()
        XCTAssertFalse(app.staticTexts["Name unknown"].exists)
        XCTAssertEqual(app.textFields["First name (optional)"].value as? String, "First name")
        app.buttons["Save"].tap()
        let childLabel = "Synthetic Parent’s child"
        XCTAssertTrue(app.staticTexts[childLabel].waitForExistence(timeout: 5))
        app.staticTexts[childLabel].tap()
        let childBars = app.navigationBars.matching(identifier: childLabel)
        XCTAssertEqual(childBars.count, 1)
        let childEdits = childBars.element.buttons.matching(NSPredicate(
            format: "label == %@ AND identifier BEGINSWITH %@ AND identifier != %@",
            "Edit", "edit-person-", parentEditID))
        XCTAssertEqual(childEdits.count, 1)
        let childEditID = childEdits.element.identifier
        XCTAssertNotNil(UUID(uuidString: String(childEditID.dropFirst("edit-person-".count))))
        let priorParentEdit = childBars.element.buttons.matching(identifier: parentEditID)
        XCTAssertLessThanOrEqual(priorParentEdit.count, 1)
        // Retained accessibility nodes may be ignored only when not actionable.
        XCTAssertFalse(priorParentEdit.count == 1 && priorParentEdit.element.isHittable)
        XCTAssertTrue(childEdits.element.isHittable)
        childEdits.element.tap()
        if !app.textFields["First name (optional)"].waitForExistence(timeout: 5) {
            XCTFail("Person editor did not open"); return
        }
        XCTAssertEqual(app.textFields["First name (optional)"].value as? String, "First name")
        app.textFields["First name (optional)"].tap()
        app.textFields["First name (optional)"].typeText("Canceled Name")
        app.buttons["Cancel"].tap()
        XCTAssertTrue(app.navigationBars[childLabel].exists)
        XCTAssertEqual(childBars.count, 1)
        let sameChildEdit = childBars.element.buttons.matching(identifier: childEditID)
        XCTAssertEqual(sameChildEdit.count, 1)
        XCTAssertLessThanOrEqual(priorParentEdit.count, 1)
        XCTAssertFalse(priorParentEdit.count == 1 && priorParentEdit.element.isHittable)
        XCTAssertTrue(sameChildEdit.element.isHittable)
        sameChildEdit.element.tap()
        if !app.textFields["First name (optional)"].waitForExistence(timeout: 5) {
            XCTFail("Person editor did not open"); return
        }
        XCTAssertEqual(app.textFields["First name (optional)"].value as? String, "First name")
        app.textFields["First name (optional)"].tap()
        app.textFields["First name (optional)"].typeText("Synthetic Child")
        app.buttons["Save"].tap()
        XCTAssertTrue(app.navigationBars["Synthetic Child"].waitForExistence(timeout: 5))
        app.terminate(); app.launch()
        XCTAssertTrue(app.staticTexts["Synthetic Parent"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.cells.count, 1) // Child is a preview inside the parent row, not another index entry.
        openAllPeople(app)
        XCTAssertTrue(app.staticTexts["Synthetic Child"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["Canceled Name"].exists)
    }
    @MainActor func testReuseExistingPartnerUnlinkAndDeletePreservesOtherPerson() {
        let app = XCUIApplication()
        let notebookID = UUID().uuidString
        app.launchArguments = ["--kin-test-notebook", notebookID, "--kin-ui-fixture", "partner-friends"]
        app.launch(); addTeardownBlock { app.terminate() }
        XCTAssertTrue(app.staticTexts["Synthetic A"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["Synthetic B"].waitForExistence(timeout: 10))
        app.staticTexts["Synthetic A"].tap()
        app.buttons["Add partner"].tap()
        chooseExistingPerson(app,name: "Synthetic B")
        app.buttons["Save"].tap()
        XCTAssertTrue(app.staticTexts["Synthetic B"].waitForExistence(timeout: 5))
        // The edit action must open only the relationship editor, not navigate.
        app.buttons["Edit relationship with Synthetic B"].tap()
        XCTAssertTrue(app.navigationBars["Edit relationship"].waitForExistence(timeout: 5))
        app.buttons["Remove relationship"].tap()
        let unlinkWarning = app.alerts["Remove relationship?"]
        XCTAssertTrue(unlinkWarning.buttons["Cancel"].isHittable); unlinkWarning.buttons["Cancel"].tap()
        XCTAssertTrue(app.navigationBars["Edit relationship"].exists)
        app.buttons["Remove relationship"].tap()
        app.buttons.matching(identifier: "confirm-unlink").allElementsBoundByIndex.last!.tap()
        XCTAssertTrue(app.navigationBars["Synthetic A"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["Synthetic B"].exists)
        // Deleting from Edit person closes the editor and leaves the deleted profile.
        app.navigationBars.buttons["Edit"].tap()
        XCTAssertTrue(app.navigationBars["Edit person"].waitForExistence(timeout: 5))
        let delete = app.buttons["Delete person"]
        reveal(delete, in: app, requireHittable: true)
        delete.tap()
        app.buttons.matching(identifier: "confirm-delete-person").allElementsBoundByIndex.last!.tap()
        XCTAssertTrue(app.staticTexts["Synthetic B"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.navigationBars["Edit person"].exists)
        XCTAssertFalse(app.staticTexts["Synthetic A"].exists)
        app.terminate()
        // Reopen the same notebook without reseeding after deleting a fixture person.
        app.launchArguments = ["--kin-test-notebook", notebookID]
        app.launch()
        openAllPeople(app)
        XCTAssertTrue(app.staticTexts["Synthetic B"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["Synthetic A"].exists)
    }
    @MainActor func testNewPartnerDefaultsCurrentAndSelectionRemainsUnsaved() {
        let app = XCUIApplication(); app.launchArguments = ["--kin-test-notebook", UUID().uuidString, "--kin-ui-fixture", "partner-friends"]
        app.launch(); addTeardownBlock { app.terminate() }; XCTAssertTrue(app.staticTexts["Synthetic A"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["Synthetic B"].waitForExistence(timeout: 10))
        app.staticTexts["Synthetic A"].tap(); app.buttons["Add partner"].tap()
        XCTAssertTrue(app.buttons["Partner status, Current"].exists)
        chooseExistingPerson(app,name: "Synthetic B")
        XCTAssertTrue(app.navigationBars["Add relationship"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Partner status, Current"].exists)
        capture(app, "New existing-person partner draft defaults Current")
        app.navigationBars["Add relationship"].buttons["Cancel"].tap()
        backToRelationshipOptions(app,title: "Add partner")
        app.navigationBars["Add partner"].buttons["Cancel"].tap()
        XCTAssertFalse(app.buttons["Edit relationship with Synthetic B"].exists)
        app.buttons["Add partner"].tap(); chooseExistingPerson(app,name: "Synthetic B")
        app.buttons["Partner status, Current"].tap()
        XCTAssertTrue(app.buttons["Unknown"].exists); app.buttons["Former"].tap()
        app.buttons["Save"].tap(); app.buttons["Edit relationship with Synthetic B"].tap()
        XCTAssertTrue(app.buttons["Partner status, Former"].exists)
        capture(app, "Existing Former relationship and red Remove relationship")
        app.buttons["Cancel"].tap()
        app.buttons["Add partner"].tap()
        XCTAssertTrue(app.buttons["Partner status, Current"].exists)
        app.buttons["Create new person"].tap(); app.buttons["Save"].tap()
        app.buttons["Edit relationship with Partner 3"].tap()
        XCTAssertTrue(app.buttons["Partner status, Current"].exists)
        app.buttons["Cancel"].tap()
        app.buttons["Add partner"].tap(); app.buttons["Partner status, Current"].tap(); app.buttons["Unknown"].tap()
        app.buttons["Create new person"].tap(); app.buttons["Save"].tap()
        app.buttons["Edit relationship with Partner 4"].tap()
        XCTAssertTrue(app.buttons["Partner status, Unknown"].exists)
        app.buttons["Cancel"].tap(); app.terminate(); app.launch()
        app.staticTexts["Synthetic A"].tap(); app.buttons["Edit relationship with Synthetic B"].tap()
        XCTAssertTrue(app.buttons["Partner status, Former"].exists)
    }
    @MainActor func testChildOrderCancelSaveAndReturnToAutomatic() {
        let app = XCUIApplication()
        app.launchArguments = ["--kin-preview", "relationship-actions"]
        app.launch()
        defer { app.terminate() }
        let parent = app.staticTexts["Synthetic Source"]
        XCTAssertTrue(parent.waitForExistence(timeout: 10))
        parent.tap()
        let add = app.buttons["Add child"]
        reveal(add, in: app, requireHittable: true)
        add.tap()
        app.buttons["Create new person"].tap()
        let personEditor = app.navigationBars["Add person"]
        personEditor.buttons["Save"].tap()

        // The fixture already has a named child. Both ages are unknown.
        let first = "Synthetic Source’s first child"
        let second = "Synthetic Source’s second child"
        requireDismissal(personEditor, destination: app.staticTexts[second])
        func chooseOrder(for label: String, choice: String, save: Bool, expected: String) {
            let pencil = app.buttons["Edit relationship with " + label]
            reveal(pencil, in: app, requireHittable: true)
            pencil.tap()
            let editor = app.navigationBars["Edit relationship"]
            XCTAssertTrue(editor.waitForExistence(timeout: 5))
            let order = app.buttons["child-order"]
            XCTAssertTrue(order.waitForExistence(timeout: 5))
            order.tap()
            app.buttons[choice].tap()
            editor.buttons[save ? "Save" : "Cancel"].tap()
            requireDismissal(editor, destination: app.staticTexts[expected])
            XCTAssertTrue(app.staticTexts["Synthetic Blair Example"].exists)
        }
        chooseOrder(for: second, choice: "First", save: false, expected: second)
        chooseOrder(for: second, choice: "First", save: true, expected: first)
        chooseOrder(for: first, choice: "Automatic - Second", save: true, expected: second)
    }
    @MainActor func testSharedChildReuseAndRenameAcrossBothParents() {
        let app = XCUIApplication()
        app.launchArguments = ["--kin-test-notebook", UUID().uuidString, "--kin-ui-fixture", "partner-friends"]
        app.launch(); addTeardownBlock { app.terminate() }
        XCTAssertTrue(app.staticTexts["Synthetic A"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["Synthetic B"].waitForExistence(timeout: 10))
        app.staticTexts["Synthetic A"].tap()
        app.buttons["Add child"].tap(); app.buttons["Create new person"].tap(); app.buttons["Save"].tap()
        let firstLabel = "Synthetic A’s child"
        XCTAssertTrue(app.staticTexts[firstLabel].waitForExistence(timeout: 5))
        app.buttons["Edit relationship with " + firstLabel].tap()
        let order = app.buttons["child-order"]
        XCTAssertTrue(order.waitForExistence(timeout: 5))
        XCTAssertTrue(order.label.contains("Child order for Synthetic A"))
        XCTAssertTrue(order.label.contains("Automatic - First") || (order.value as? String) == "Automatic - First")
        app.navigationBars["Edit relationship"].buttons["Cancel"].tap()
        requireDismissal(app.navigationBars["Edit relationship"], destination: app.staticTexts[firstLabel])
        app.navigationBars.buttons["Main list"].tap()
        app.staticTexts["Synthetic B"].tap(); app.buttons["Add child"].tap()
        chooseExistingPerson(app,name: firstLabel)
        app.buttons["Save"].tap()
        let secondLabel = "Synthetic B’s child"
        XCTAssertTrue(app.staticTexts[secondLabel].waitForExistence(timeout: 5))
        app.staticTexts[secondLabel].tap()
        let sharedLabel = "Child of Synthetic A and Synthetic B"
        XCTAssertTrue(app.navigationBars[sharedLabel].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["profile-name"].label, sharedLabel)
        XCTAssertTrue(app.staticTexts["Synthetic A"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Synthetic B"].exists)
        XCTAssertTrue(app.buttons["Edit relationship with Synthetic A"].exists)
        XCTAssertTrue(app.buttons["Edit relationship with Synthetic B"].exists)
        app.navigationBars.buttons["Edit"].tap()
        app.textFields["First name (optional)"].tap(); app.textFields["First name (optional)"].typeText("Synthetic Shared Child")
        app.buttons["Save"].tap()
        app.navigationBars.buttons["Synthetic B"].tap()
        XCTAssertTrue(app.staticTexts["Synthetic Shared Child"].waitForExistence(timeout: 5))
        app.navigationBars.buttons["Main list"].tap(); app.staticTexts["Synthetic A"].tap()
        XCTAssertTrue(app.staticTexts["Synthetic Shared Child"].waitForExistence(timeout: 5))
        app.navigationBars.buttons["Main list"].tap()
        let previews = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH %@", "child-preview-"))
        XCTAssertEqual(previews.count, 2)
        XCTAssertEqual(Set(previews.allElementsBoundByIndex.map(\.identifier)).count, 1)
        capture(app, "Family context index with one child shared by two parents")
        app.terminate(); app.launch(); openAllPeople(app)
        XCTAssertTrue(app.staticTexts["Synthetic Shared Child"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts.matching(identifier: "Synthetic Shared Child").count,1)
    }
    @MainActor func testAllPeopleOpensProfilesAndReturnsToSameIndex() {
        let app = XCUIApplication(); app.launchArguments = ["--kin-test-notebook", UUID().uuidString, "--kin-ui-fixture", "named-friend"]
        app.launch(); addTeardownBlock { app.terminate() }
        XCTAssertTrue(app.staticTexts["Synthetic Named"].waitForExistence(timeout: 5))
        app.staticTexts["Synthetic Named"].tap(); app.buttons["Add child"].tap()
        app.buttons["Create new person"].tap()
        app.textFields["First name (optional)"].tap(); app.textFields["First name (optional)"].typeText("Synthetic Unlisted")
        app.buttons["Save"].tap(); app.navigationBars.buttons["Main list"].tap()
        openAllPeople(app)
        for name in ["Synthetic Unlisted", "Synthetic Named", "Synthetic Unlisted"] {
            app.staticTexts[name].tap()
            XCTAssertTrue(app.navigationBars[name].waitForExistence(timeout: 5))
            XCTAssertTrue(app.buttons["Edit"].exists)
            let relative = name == "Synthetic Named" ? "Synthetic Unlisted" : "Synthetic Named"
            XCTAssertTrue(app.buttons["Edit relationship with " + relative].exists)
            capture(app, "All people opens selected profile " + name)
            revealProfileDetails(in: app)
            XCTAssertFalse(app.staticTexts["Gender"].exists)
            XCTAssertFalse(app.staticTexts["Unspecified"].exists)
            app.navigationBars.buttons["All people"].tap()
            XCTAssertTrue(app.navigationBars["All people"].exists)
        }
        app.searchFields.firstMatch.tap(); app.searchFields.firstMatch.typeText("Unlisted")
        app.staticTexts["Synthetic Unlisted"].tap()
        XCTAssertTrue(app.navigationBars["Synthetic Unlisted"].waitForExistence(timeout: 5))
        app.navigationBars.buttons["All people"].tap()
        // Active native search hides the title and toolbar; verify its filtered root.
        XCTAssertTrue(app.searchFields.firstMatch.exists)
        XCTAssertFalse(app.buttons["Edit"].exists)
        XCTAssertTrue(app.staticTexts["Synthetic Unlisted"].exists)
        XCTAssertFalse(app.staticTexts["Synthetic Named"].exists)
        if app.buttons["Cancel"].exists { app.buttons["Cancel"].tap() }
        else {
            let close = app.buttons.matching(NSPredicate(format: "label == %@ OR identifier == %@", "Close", "close")).firstMatch
            XCTAssertTrue(close.exists)
            close.tap()
        }
        XCTAssertTrue(app.navigationBars["All people"].exists)
        XCTAssertTrue(app.buttons["people-menu"].exists)
    }
    @MainActor func testAboutSectionOrderAtNormalAndLargestText() {
        let app = XCUIApplication()
        let token = UUID().uuidString
        for largest in [false,true] {
            app.launchArguments = ["--kin-test-notebook",token]
            if largest { app.launchArguments += ["-UIPreferredContentSizeCategoryName","UICTContentSizeCategoryAccessibilityXXXL"] }
            app.launch(); app.buttons["people-menu"].tap(); app.buttons["About"].tap()
            XCTAssertTrue(app.navigationBars["About Kin"].waitForExistence(timeout: 5))
            let version = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Kin, version")).firstMatch
            XCTAssertTrue(version.isHittable)
            let shot = XCTAttachment(screenshot: app.screenshot())
            shot.name = largest ? "Balanced About AX5" : "Balanced About standard"
            shot.lifetime = .keepAlways
            add(shot)
            // iOS 26 exposes SwiftUI Link through its legacy Button attribute;
            // iOS 27 exposes Link. Use the observed bounded native type on each.
            let policy: XCUIElement
            if #available(iOS 27, *) { policy = app.links["about-privacy-policy"] }
            else { policy = app.buttons["about-privacy-policy"] }
            let developer = app.staticTexts["Made by an indie developer, coded by AIs"]
            let top = app.navigationBars["About Kin"].frame.maxY + 4
            let bottom = app.frame.maxY - 20
            for _ in 0..<12 {
                let frame = policy.frame
                if policy.isHittable && frame.minY >= top && frame.maxY <= bottom { break }
                let up = frame.maxY > bottom
                let distance = min((bottom - top) * 0.7,max(44,up ? frame.maxY - bottom + 8 : top - frame.minY + 8))
                let mid = (top + bottom) / 2
                let start = app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: app.frame.midX,dy: mid + (up ? distance / 2 : -distance / 2)))
                let end = app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: app.frame.midX,dy: mid + (up ? -distance / 2 : distance / 2)))
                start.press(forDuration: 0.05,thenDragTo: end,withVelocity: .slow,thenHoldForDuration: 0.15)
            }
            let geometry = XCTAttachment(string: "Privacy link=\(policy.frame) viewport=\(app.frame) top=\(top) requiredBottom=\(bottom)")
            geometry.name = "Synthetic Privacy Policy geometry"; geometry.lifetime = .keepAlways; add(geometry)
            capture(app,largest ? "About Privacy Policy geometry largest" : "About Privacy Policy geometry standard")
            XCTAssertTrue(policy.isHittable)
            XCTAssertLessThanOrEqual(policy.frame.maxY,app.frame.maxY - 20)
            XCTAssertTrue(developer.exists)
            XCTAssertLessThanOrEqual(developer.frame.maxY,policy.frame.minY)
            XCTAssertGreaterThanOrEqual(policy.frame.height,44)
            let privacyHeading = app.staticTexts["Privacy & data"]
            let suggestionsHeading = app.staticTexts["Name-based gender suggestions"]
            XCTAssertLessThanOrEqual(developer.frame.maxY, privacyHeading.frame.minY)
            XCTAssertLessThanOrEqual(privacyHeading.frame.maxY, policy.frame.minY)
            XCTAssertLessThanOrEqual(policy.frame.maxY, suggestionsHeading.frame.minY)
            let disclosure = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Optional name-based gender suggestions")).firstMatch
            for _ in 0..<4 where !disclosure.isHittable { app.swipeUp() }
            XCTAssertTrue(disclosure.isHittable)
            XCTAssertLessThanOrEqual(suggestionsHeading.frame.maxY, disclosure.frame.minY)
            app.buttons["Done"].tap(); app.terminate()
        }
    }
    @MainActor func testEmptyPeopleAddActionOpensEditorAndCancels() {
        let app = XCUIApplication()
        app.launchArguments = ["--kin-test-notebook", UUID().uuidString]
        app.launch()
        defer { app.terminate() }
        let add = app.buttons["Add your first person"]
        XCTAssertTrue(add.waitForExistence(timeout: 5))
        reveal(add, in: app, requireHittable: true)
        XCTAssertGreaterThanOrEqual(add.frame.height, 44)
        XCTAssertGreaterThanOrEqual(add.frame.width, app.frame.width - 80)
        let image = XCTAttachment(screenshot: app.screenshot())
        image.name = "Empty People add action"
        image.lifetime = .keepAlways
        self.add(image)
        add.tap()
        let editor = app.navigationBars["Add person"]
        XCTAssertTrue(editor.waitForExistence(timeout: 5))
        editor.buttons["Cancel"].tap()
        XCTAssertTrue(add.waitForExistence(timeout: 5))
    }

    @MainActor func testIllustratedEmptyStateMenuAndSearch() {
        let app = XCUIApplication(); app.launchArguments = ["--kin-test-notebook", UUID().uuidString]
        app.launch(); addTeardownBlock { app.terminate() }
        XCTAssertTrue(app.staticTexts["Keep your people close."].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Add your first person"].isHittable)
        XCTAssertFalse(app.buttons["All people (including unlisted)"].exists)
        capture(app, "After illustrated empty notebook")
        app.buttons["people-menu"].tap()
        for item in ["Main List", "All People", "Family Tree", "About", "Data Management"] {
            XCTAssertTrue(app.buttons[item].exists, "Missing navigation menu item: \(item)")
        }
        XCTAssertFalse(app.buttons["Delete all people"].exists)
        let main = app.buttons["Main List"].frame
        let all = app.buttons["All People"].frame
        let tree = app.buttons["Family Tree"].frame
        XCTAssertEqual(main.midY, all.midY, accuracy: 4)
        XCTAssertEqual(all.midY, tree.midY, accuracy: 4)
        XCTAssertGreaterThan(all.midX, main.midX)
        XCTAssertGreaterThan(tree.midX, all.midX)
        #if targetEnvironment(simulator)
        XCTAssertTrue(app.launchArguments.contains("--kin-test-notebook"))
        let menuScreenshot = XCTAttachment(screenshot: app.screenshot())
        menuScreenshot.name = "Compact navigation menu - synthetic"
        menuScreenshot.lifetime = .keepAlways
        add(menuScreenshot)
        #endif
        capture(app, "Compact navigation menu")
        app.buttons["About"].tap(); XCTAssertTrue(app.navigationBars["About Kin"].waitForExistence(timeout: 5))
        app.buttons["Done"].tap()
        addPerson(app, name: "Synthetic Visible")
        app.staticTexts["Synthetic Visible"].tap(); app.navigationBars.buttons["Edit"].tap()
        editorToggle("Friend", in: app).tap()
        editorToggle("index-inclusion", in: app).tap(); app.buttons["Save"].tap()
        app.navigationBars.buttons["Main list"].tap()
        XCTAssertTrue(app.staticTexts["Your main list is empty"].waitForExistence(timeout: 5))
        capture(app, "Unlisted people remain recoverable")
        openAllPeople(app); XCTAssertTrue(app.staticTexts["Synthetic Visible"].waitForExistence(timeout: 5))
        app.searchFields.firstMatch.tap(); app.searchFields.firstMatch.typeText("NoSuchSyntheticPerson")
        XCTAssertTrue(app.staticTexts["No matches"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["Keep your people close."].exists)
        capture(app, "Search with no matches")
        if app.buttons["Cancel"].exists {
            app.buttons["Cancel"].tap()
        } else {
            // The navigation-bar search drawer exposes the label "Close".
            let close = app.buttons.matching(NSPredicate(format: "identifier =[c] %@ OR label =[c] %@", "close", "close")).firstMatch
            XCTAssertTrue(close.isHittable)
            close.tap()
        }
    }
    @MainActor func testUnlistedPeopleMenuReturnAndRelaunch() {
        let app = XCUIApplication()
        app.launchArguments = ["--kin-test-notebook", UUID().uuidString, "--kin-ui-fixture", "named-friend"]
        app.launch(); addTeardownBlock { app.terminate() }
        XCTAssertTrue(app.staticTexts["Synthetic Named"].waitForExistence(timeout: 10))
        app.staticTexts["Synthetic Named"].tap(); app.navigationBars.buttons["Edit"].tap()
        editorToggle("index-inclusion", in: app).tap(); app.buttons["Save"].tap()
        app.navigationBars.buttons["Main list"].tap()
        XCTAssertTrue(app.staticTexts["Your main list is empty"].waitForExistence(timeout: 5))
        openAllPeople(app)
        XCTAssertTrue(app.staticTexts["Synthetic Named"].waitForExistence(timeout: 5))
        app.buttons["people-menu"].tap(); app.buttons["Main List"].tap()
        XCTAssertTrue(app.staticTexts["Your main list is empty"].waitForExistence(timeout: 5))
        app.terminate(); app.launch()
        XCTAssertTrue(app.navigationBars["Main list"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Your main list is empty"].exists)
    }
    @MainActor func testBlankNameEditsCancelAndLaterNamingPreserveEntry() {
        let app = XCUIApplication(); app.launchArguments = ["--kin-test-notebook", UUID().uuidString, "--kin-ui-fixture", "named-friend"]
        app.launch(); addTeardownBlock { app.terminate() }; XCTAssertTrue(app.staticTexts["Synthetic Named"].waitForExistence(timeout: 10))
        app.staticTexts["Synthetic Named"].tap(); app.navigationBars.buttons["Edit"].tap()
        XCTAssertFalse(app.staticTexts["Name unknown"].exists)
        let first = app.textFields["First name (optional)"]
        first.tap(); first.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: "Synthetic Named".count) + "   ")
        app.buttons["Cancel"].tap(); XCTAssertTrue(app.navigationBars["Synthetic Named"].exists)
        app.navigationBars.buttons["Edit"].tap(); first.tap()
        first.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: "Synthetic Named".count) + "   ")
        app.buttons["Save"].tap(); XCTAssertTrue(app.navigationBars["Person 1"].waitForExistence(timeout: 5))
        app.terminate(); app.launch(); app.staticTexts["Person 1"].tap(); app.navigationBars.buttons["Edit"].tap()
        first.tap(); first.typeText("Synthetic Renamed"); app.buttons["Save"].tap()
        XCTAssertTrue(app.navigationBars["Synthetic Renamed"].waitForExistence(timeout: 5))
    }
    @MainActor func testEmptyStateAtLargestDynamicType() {
        let app = XCUIApplication(); app.launchArguments = ["--kin-test-notebook", UUID().uuidString, "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launch(); addTeardownBlock { app.terminate() }; XCTAssertTrue(app.buttons["people-menu"].isHittable); XCTAssertTrue(app.buttons["Add person"].isHittable)
        capture(app, "Largest Dynamic Type illustrated empty state")
        app.swipeUp(); app.swipeUp(); capture(app, "Largest Dynamic Type first person action")
        XCTAssertTrue(app.buttons["Add your first person"].isHittable)
        app.buttons["Add your first person"].tap(); XCTAssertTrue(app.navigationBars["Add person"].waitForExistence(timeout: 5))
    }
    @MainActor func testFormSurfacesAndDestructiveControls() {
        let app = XCUIApplication(); app.launchArguments = ["--kin-test-notebook", UUID().uuidString, "--kin-ui-fixture", "named-friend"]
        app.launch(); addTeardownBlock { app.terminate() }
        XCTAssertTrue(app.staticTexts["Synthetic Named"].waitForExistence(timeout: 5))
        app.staticTexts["Synthetic Named"].tap(); capture(app, "Profile grouped surfaces")
        // The profile has no entry-level commands; they are at the bottom of Edit person.
        app.swipeUp(); app.swipeUp()
        XCTAssertFalse(app.buttons["Delete person"].exists); XCTAssertFalse(app.buttons["This is me"].exists)
        app.navigationBars.buttons["Edit"].tap()
        XCTAssertTrue(app.textFields["Last name (optional)"].isHittable)
        capture(app, "Editor adaptive row fill and placeholders")
        app.textFields["Last name (optional)"].tap(); capture(app, "Focused optional name field")
        let delete = app.buttons["Delete person"]
        reveal(delete, in: app, requireHittable: true)
        XCTAssertTrue(app.buttons["This is me"].exists)
        capture(app, "Edit person entry actions")
        delete.tap(); capture(app, "Delete person confirmation")
        let deletion = app.alerts["Delete Synthetic Named?"]
        XCTAssertTrue(deletion.buttons["Cancel"].isHittable); deletion.buttons["Cancel"].tap()
        XCTAssertTrue(app.navigationBars["Edit person"].exists)
        app.buttons["Cancel"].tap()
        XCTAssertTrue(app.navigationBars["Synthetic Named"].waitForExistence(timeout: 5))
    }
    @MainActor func testYoungProfileHidesPartnerAndChildSectionsButUnknownAgeDoesNot() {
        let app = XCUIApplication(); app.launchArguments = ["--kin-test-notebook", UUID().uuidString, "--kin-ui-fixture", "named-friend"]
        app.launch(); addTeardownBlock { app.terminate() }
        XCTAssertTrue(app.staticTexts["Synthetic Named"].waitForExistence(timeout: 5))
        app.staticTexts["Synthetic Named"].tap(); app.navigationBars.buttons["Edit"].tap()
        let initialBirthday = editorBirthInformation(app, expected: "Birth information, Unknown")
        initialBirthday.tap()
        app.buttons["Estimated age"].tap()
        chooseAge(app,value: 3)
        app.buttons["Save"].tap()
        XCTAssertTrue(app.staticTexts["Family"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Add parent"].exists)
        XCTAssertFalse(app.buttons["Add partner"].exists); XCTAssertFalse(app.buttons["Add child"].exists)
        XCTAssertFalse(app.staticTexts["Partners"].exists); XCTAssertFalse(app.staticTexts["Children"].exists)
        XCTAssertFalse(app.staticTexts["Parents"].exists)
        XCTAssertFalse(app.staticTexts["Add a link"].exists)
        capture(app, "Under sixteen profile keeps Add parent and hides Add partner and Add child")
        app.navigationBars.buttons["Edit"].tap()
        let birthday = editorBirthInformation(app, expected: "Birth information, Estimated age")
        birthday.tap()
        XCTAssertTrue(app.buttons["Unknown"].waitForExistence(timeout: 5))
        app.buttons["Unknown"].tap(); app.buttons["Save"].tap()
        XCTAssertTrue(app.buttons["Add partner"].waitForExistence(timeout: 5)); XCTAssertTrue(app.buttons["Add child"].exists)
        XCTAssertTrue(app.buttons["Add parent"].exists)
        XCTAssertFalse(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "Age unknown")).firstMatch.exists)
        XCTAssertFalse(app.staticTexts["Age estimate"].exists)
    }
    @MainActor func testEstimatedAgeWheelBoundariesAndCancel() {
        let app = XCUIApplication(); app.launchArguments = ["--kin-test-notebook", UUID().uuidString, "--kin-ui-fixture", "estimated-age-boundary"]
        app.launch(); addTeardownBlock { app.terminate() }; openEstimatedAdultFixture(app,name: "Synthetic Older")
        app.navigationBars.buttons["Edit"].tap()
        let age = app.buttons["choose-estimated-age"]
        reveal(age,in: app); age.tap()
        app.pickerWheels.firstMatch.adjust(toPickerWheelValue: "120")
        app.navigationBars["Age in years"].buttons["Cancel"].tap()
        XCTAssertEqual(age.value as? String,"80")
        chooseAge(app,value: 120); app.buttons["Save"].tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@","Estimated 120 as of")).firstMatch.waitForExistence(timeout: 5))
        app.navigationBars.buttons["Edit"].tap(); chooseAge(app,value: 0)
        app.navigationBars["Edit person"].buttons["Cancel"].tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@","Estimated 120 as of")).firstMatch.exists)
        app.navigationBars.buttons["Edit"].tap(); chooseAge(app,value: 0); app.buttons["Save"].tap()
        app.terminate(); app.launch(); app.staticTexts["Synthetic Older"].tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@","Estimated 0 as of")).firstMatch.exists)
    }
    @MainActor func testEstimatedAgeWheelAtLargestDynamicType() {
        let app = XCUIApplication(); app.launchArguments = ["--kin-test-notebook", UUID().uuidString, "--kin-ui-fixture", "estimated-age-largest"]
        app.launch(); addTeardownBlock { app.terminate() }; openEstimatedAdultFixture(app,name: "Synthetic Large Age")
        app.terminate(); app.launchArguments += ["-UIPreferredContentSizeCategoryName","UICTContentSizeCategoryAccessibilityXXXL"]; app.launch()
        app.staticTexts["Synthetic Large Age"].tap(); app.navigationBars.buttons["Edit"].tap()
        let age = app.buttons["choose-estimated-age"]
        reveal(age,in: app); revealPrecisely(age,in: app)
        XCTAssertTrue(age.isHittable)
        XCTAssertGreaterThanOrEqual(age.frame.minY,145)
        XCTAssertLessThanOrEqual(age.frame.maxY,app.frame.maxY - 100)
        // Avoid XCTest's large automatic scroll overshooting a dynamic-height row.
        age.coordinate(withNormalizedOffset: CGVector(dx: 0.5,dy: 0.5)).tap()
        XCTAssertTrue(app.navigationBars["Age in years"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.pickerWheels.firstMatch.waitForExistence(timeout: 5))
        app.pickerWheels.firstMatch.adjust(toPickerWheelValue: "120")
        capture(app,"Largest Dynamic Type native age wheel")
        XCTAssertTrue(app.navigationBars["Age in years"].buttons["Done"].isHittable)
        XCTAssertTrue(app.navigationBars["Age in years"].buttons["Cancel"].isHittable)
        app.navigationBars["Age in years"].buttons["Cancel"].tap()
        XCTAssertEqual(age.value as? String,"80")
        app.navigationBars["Edit person"].buttons["Cancel"].tap()
    }
    @MainActor func testPhotoRemovalAlertHasVisibleCancelAndPreservesSavedPhoto() throws {
        // This fixture starts with a saved synthetic PNG. The separate native
        // Photos-plus-Contacts journey still exercises picker selection and save.
        let app = XCUIApplication(); app.launchArguments = ["--kin-test-notebook", UUID().uuidString, "--kin-ui-fixture", "estimated-contact-photo"]
        app.launch(); addTeardownBlock { app.terminate() }; openEstimatedAdultFixture(app,name: "Synthetic Existing Draft")
        app.navigationBars.buttons["Edit"].tap(); app.swipeUp()
        XCTAssertTrue(app.buttons["Change photo"].waitForExistence(timeout: 10))
        // Return from the photo row to the age section before resolving it.
        app.swipeDown()
        let birthPicker = editorBirthInformation(app, expected: "Birth information, Estimated age")
        birthPicker.tap()
        app.buttons["Unknown"].tap(); app.buttons["Save"].tap()
        let warning = app.alerts["Remove the existing photo?"]
        XCTAssertTrue(warning.waitForExistence(timeout: 5)); XCTAssertTrue(warning.buttons["Cancel"].isHittable)
        capture(app, "Photo removal warning with visible Cancel")
        warning.buttons["Cancel"].tap(); app.navigationBars["Edit person"].buttons["Cancel"].tap()
        app.terminate(); app.launch(); app.staticTexts["Synthetic Existing Draft"].tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Estimated 80 as of")).firstMatch.exists)
        app.navigationBars.buttons["Edit"].tap(); app.swipeUp()
        XCTAssertTrue(app.buttons["Change photo"].exists)
        capture(app, "Visible Cancel preserves saved photo and age after relaunch")
    }
    @MainActor func testPhotoRemovalCancelKeepsSavedPhotoAndNoPhotoImportRemainsReachable() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--kin-test-notebook", UUID().uuidString, "--kin-ui-fixture",
                               "estimated-contact-photo", "--kin-ui-synthetic-contact-with-photo"]
        app.launch()
        defer { app.terminate() }
        openEstimatedAdultFixture(app, name: "Synthetic Existing Draft")
        let edit = app.navigationBars.buttons["Edit"]
        edit.tap()
        let remove = app.buttons["Remove photo"]
        reveal(remove, in: app, requireHittable: true)
        XCTAssertGreaterThanOrEqual(remove.frame.height, 44)
        capture(app, "Standalone remove photo")
        remove.tap()
        let alert = app.alerts["Remove photo?"]
        XCTAssertTrue(alert.waitForExistence(timeout: 5))
        XCTAssertTrue(alert.staticTexts["This removes the saved photo now. It won’t save your other edits."].exists)
        alert.buttons["Cancel"].tap()
        requireDismissal(alert, destination: remove)
        XCTAssertTrue(app.buttons["Change photo"].exists, "Cancel in the alert keeps the draft photo")
        let editor = app.navigationBars["Edit person"]
        editor.buttons["Cancel"].tap()
        XCTAssertTrue(edit.waitForExistence(timeout: 5))
        edit.tap()
        reveal(remove, in: app, requireHittable: true)
        XCTAssertTrue(app.buttons["Change photo"].exists, "Cancel leaves the stored photo intact")

        let importAction = app.buttons["Import from Contacts"]
        reveal(importAction, in: app, requireHittable: true)
        importAction.tap()
        let sample = app.buttons["synthetic-contact-with-photo-selection"]
        XCTAssertTrue(sample.waitForExistence(timeout: 5))
        sample.tap()
        let withoutPhoto = app.buttons["Continue without importing photo"]
        reveal(withoutPhoto, in: app, requireHittable: true)
        XCTAssertGreaterThanOrEqual(withoutPhoto.frame.height, 44)
        capture(app, "Standalone existing-person import without photo")
        withoutPhoto.tap()
        requireDismissal(app.navigationBars["Contact birth information"], destination: editor.buttons["Save"])
        // After the sheet dismisses, the editor may restore a point below the
        // name field. Verify the imported name on the saved profile instead.
        editor.buttons["Save"].tap()
        XCTAssertTrue(app.navigationBars["Synthetic No Birthday"].waitForExistence(timeout: 5))
        app.navigationBars.buttons["Edit"].tap()
        reveal(app.buttons["Add photo"], in: app, requireHittable: true)
        XCTAssertFalse(remove.exists, "Saving the photo-free import removes the previous photo")
    }

    @MainActor func testConfirmRemovesSavedPhotoWithoutSavingOtherEditsAtLargestText() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--kin-test-notebook", UUID().uuidString, "--kin-ui-fixture", "estimated-contact-photo",
                               "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launch()
        defer { app.terminate() }
        let person = "Synthetic Existing Draft"
        openEstimatedAdultFixture(app, name: person)
        let edit = app.navigationBars[person].buttons["Edit"]
        edit.tap()
        let lastName = app.textFields["Last name (optional)"]
        reveal(lastName, in: app, requireHittable: true)
        lastName.tap()
        lastName.typeText("Discarded\n")
        let remove = app.buttons["Remove photo"]
        // Short drags above the keyboard avoid skipping Photo after the
        // expanding Notes field, especially at the largest text size.
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.32, dy: 0.48))
        let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.32, dy: 0.32))
        for _ in 0..<22 where !remove.isHittable {
            start.press(forDuration: 0.05, thenDragTo: end)
        }
        XCTAssertTrue(remove.isHittable)
        remove.tap()
        let alert = app.alerts["Remove photo?"]
        let confirm = alert.buttons.matching(identifier: "confirm-remove-person-photo").firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        confirm.tap()
        let editor = app.navigationBars["Edit person"]
        requireDismissal(alert, destination: editor.buttons["Save"])
        editor.buttons["Cancel"].tap()
        requireDismissal(editor, destination: edit)
        XCTAssertTrue(app.navigationBars[person].exists, "Other draft edits were not saved")
        edit.tap()
        let addPhoto = app.buttons["Add photo"]
        reveal(addPhoto, in: app, requireHittable: true)
        XCTAssertTrue(addPhoto.isHittable)
        XCTAssertFalse(remove.exists)
    }

    private enum MissingBirthdayScenario {
        case reviewCancel, unknownCancel, realPhotoSave
    }
    @MainActor func testMissingBirthdayReviewCancelWithSavedPhoto() throws {
        try checkMissingBirthdayWithSavedPhoto(.reviewCancel)
    }
    @MainActor func testMissingBirthdayUnknownCancelWithSavedPhoto() throws {
        try checkMissingBirthdayWithSavedPhoto(.unknownCancel)
    }
    @MainActor func testRealPhotoContactEstimatedImportAndRelaunch() throws {
        try checkMissingBirthdayWithSavedPhoto(.realPhotoSave)
    }
    @MainActor private func checkMissingBirthdayWithSavedPhoto(_ scenario: MissingBirthdayScenario) throws {
        let useFixturePhoto = scenario != .realPhotoSave
        // Native Photos/Contacts interactions take longer on hosted simulators.
        executionTimeAllowance = 600
        #if targetEnvironment(simulator)
        let fixtureStore = CNContactStore()
        try XCTUnwrap(CNContactStore.authorizationStatus(for: .contacts) == .authorized ? true : nil,
                      "Grant Contacts access to the isolated UI test runner for synthetic fixtures.")
        let contactName = "Kin Synthetic No Birthday " + String(UUID().uuidString.prefix(8))
        let fixtureContact = CNMutableContact(); fixtureContact.givenName = contactName
        fixtureContact.imageData = UIGraphicsImageRenderer(size: CGSize(width: 64,height: 64)).image { context in
            UIColor.systemTeal.setFill(); context.fill(CGRect(x: 0,y: 0,width: 64,height: 64))
        }.pngData()
        var created: [CNMutableContact] = []
        var creationUncertain = false
        let cleanupScope: SyntheticContactsCleanupScope
        switch scenario {
        case .reviewCancel: cleanupScope = .missingBirthdayReviewCancel
        case .unknownCancel: cleanupScope = .missingBirthdayUnknownCancel
        case .realPhotoSave: cleanupScope = .missingBirthdayRealPhotoSave
        }
        addTeardownBlock { try cleanupOwnedSyntheticContacts(created, store: fixtureStore, scope: cleanupScope, creationUncertain: creationUncertain) }
        let create = CNSaveRequest(); create.add(fixtureContact,toContainerWithIdentifier: nil)
        creationUncertain = true
        try fixtureStore.execute(create); created.append(fixtureContact)
        creationUncertain = false
        let app = XCUIApplication()
        let notebookFixture = useFixturePhoto ? "estimated-contact-photo" : "estimated-contact-draft"
        app.launchArguments = ["--kin-test-notebook", UUID().uuidString, "--kin-ui-fixture", notebookFixture]
        if scenario == .unknownCancel { app.launchArguments.append("--kin-ui-synthetic-contact-with-photo") }
        app.launch(); openEstimatedAdultFixture(app,name: "Synthetic Existing Draft")
        app.navigationBars.buttons["Edit"].tap(); app.swipeUp()
        if !useFixturePhoto {
            app.buttons["Add photo"].tap()
            XCTAssertTrue(app.navigationBars["Photos"].waitForExistence(timeout: 15))
            let fixture = app.images.matching(identifier: "PXGGridLayout-Info").firstMatch
            guard fixture.waitForExistence(timeout: 10) else { throw XCTSkip("Seed an isolated simulator with a synthetic Photos image.") }
            fixture.coordinate(withNormalizedOffset: CGVector(dx: 0.5,dy: 0.5)).tap()
        }
        XCTAssertTrue(app.buttons["Change photo"].waitForExistence(timeout: 10))
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate(format: "enabled == true"),object: app.buttons["Save"])
        XCTAssertEqual(XCTWaiter.wait(for: [ready],timeout: 10),.completed); app.buttons["Save"].tap()
        app.navigationBars.buttons["Edit"].tap()
        func expectEditorName(_ expected: String) throws {
            let name = app.textFields["First name (optional)"]
            // The Contacts action sits below Photo. Lazy form rows can go
            // out of the accessibility tree when that action is on screen.
            for _ in 0..<12 where !name.isHittable { app.swipeDown() }
            _ = try XCTUnwrap(name.isHittable ? name : nil, "Scroll back to the person name in the editor.")
            XCTAssertEqual(name.value as? String, expected)
        }
        func selectSample() throws {
            let editor = app.navigationBars["Edit person"]
            guard requireTestState(app, "Contacts import editor ready", {
                editor.exists && editor.isHittable
                    && !app.navigationBars["Photos"].exists
                    && !app.navigationBars["Contact birth information"].exists
            }) else { return }
            try expectEditorName("Synthetic Existing Draft")
            let importButton = app.buttons["Import from Contacts"]
            reveal(importButton, in: app, requireHittable: true)
            guard requireTestState(app, "Contacts import button ready", {
                importButton.isHittable
            }) else { return }
            importButton.tap()
            if scenario == .unknownCancel {
                let candidates = app.buttons.matching(identifier: "synthetic-contact-with-photo-selection")
                XCTAssertTrue(candidates.firstMatch.waitForExistence(timeout: 30))
                XCTAssertEqual(candidates.count, 1)
                let card = candidates.element
                XCTAssertTrue(card.isHittable)
                card.tap()
            } else {
                let appeared = waitForNativeContactsPicker(app)
                if !appeared { recordTestState(app, stage: "Contacts picker did not appear") }
                XCTAssertTrue(appeared)
                let card = try requireSyntheticContactCard(app, name: contactName)
                card.tap()
            }
            XCTAssertTrue(app.navigationBars["Contact birth information"].waitForExistence(timeout: 10))
        }
        if scenario == .reviewCancel {
            try selectSample()
            XCTAssertTrue(app.staticTexts["contact-current-draft"].exists)
            XCTAssertTrue(app.staticTexts["Synthetic Existing Draft"].exists)
            capture(app, "Contact missing birthday asks for birth information")
            let birthPicker = app.buttons["contact-birth-information"]
            reveal(birthPicker,in: app); birthPicker.tap()
            XCTAssertTrue(app.buttons["Exact birthday"].exists)
            XCTAssertTrue(app.buttons["Unknown"].exists); app.buttons["Unknown"].tap()
            app.buttons["contact-cancel"].tap()
            requireDismissal(app.navigationBars["Contact birth information"], destination: app.navigationBars["Edit person"].buttons["Cancel"])
            try expectEditorName("Synthetic Existing Draft")
        }
        if scenario == .reviewCancel { return }
        if scenario == .unknownCancel {
            try selectSample()
            // Missing source data retains the saved estimate. Unknown is now a
            // deliberate reviewed edit, rather than an automatic import side effect.
            let retained = app.buttons["contact-birth-information"]
            reveal(retained,in: app); retained.tap(); app.buttons["Unknown"].tap()
            reveal(app.buttons["Continue without importing photo"],in: app)
            app.buttons["Continue without importing photo"].tap()
            requireDismissal(app.navigationBars["Contact birth information"], destination: app.navigationBars["Edit person"].buttons["Cancel"])
            try expectEditorName("Synthetic No Birthday")
            let unknownBirth = editorBirthInformation(app, expected: "Birth information, Unknown")
            unknownBirth.tap(); app.buttons["Estimated age"].tap()
            XCTAssertTrue(app.navigationBars["Age in years"].waitForExistence(timeout: 5))
            chooseAge(app,value: 19)
            reveal(app.buttons["Add photo"],in: app)
            XCTAssertTrue(app.buttons["Add photo"].exists)
            XCTAssertFalse(app.buttons["Change photo"].exists)
            app.navigationBars["Edit person"].buttons["Cancel"].tap()
            XCTAssertTrue(app.navigationBars["Synthetic Existing Draft"].waitForExistence(timeout: 5))
            XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@","Estimated 80 as of")).firstMatch.exists)
        }
        if scenario == .unknownCancel { return }
        try selectSample()
        let picker = app.buttons["contact-birth-information"]
        reveal(picker,in: app); picker.tap(); app.buttons["Estimated age"].tap()
        chooseAge(app,value: 19,contact: true)
        capture(app, "Contact import accepts a confirmed estimated age")
        app.buttons["contact-import"].tap()
        app.navigationBars["Edit person"].buttons["Save"].tap()
        XCTAssertTrue(app.navigationBars[contactName].waitForExistence(timeout: 5))
        app.terminate(); app.launch(); app.staticTexts[contactName].tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@","Estimated 19 as of")).firstMatch.exists)
        #else
        throw XCTSkip("Synthetic Contacts fixture creation is restricted to isolated simulators.")
        #endif
    }
    @MainActor private func openEstimatedAdultFixture(_ app: XCUIApplication, name: String) {
        let row = app.staticTexts[name]
        XCTAssertTrue(row.waitForExistence(timeout: 10)); row.tap()
        XCTAssertTrue(app.navigationBars[name].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Estimated 80 as of")).firstMatch.waitForExistence(timeout: 5))
    }
    @MainActor func testContactReviewToolbarAtStandardAndLargestText() {
        continueAfterFailure = false
        let app = XCUIApplication()
        defer { app.terminate() }
        for largest in [false, true] {
            app.launchArguments = ["--kin-preview", "empty", "--kin-ui-synthetic-contact"]
            if largest {
                app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
            }
            app.launch()
            app.buttons["Add person"].tap()
            app.buttons["Import from Contacts"].tap()
            app.buttons["synthetic-contact-selection"].tap()
            XCTAssertTrue(app.navigationBars["Contact birth information"].waitForExistence(timeout: 5))
            verifyContactActionGeometry(app, largest: largest)
            if largest {
                app.buttons["contact-cancel"].tap()
                XCTAssertTrue(app.navigationBars["Add person"].waitForExistence(timeout: 5))
            } else {
                app.buttons["contact-import"].tap()
                XCTAssertTrue(app.navigationBars["John Appleseed"].waitForExistence(timeout: 5))
            }
            app.terminate()
        }
    }

    @MainActor func testSyntheticImportSavesReviewedNamesForEveryEntryPoint() throws {
        try checkReviewedImportForEveryEntryPoint(useNativePicker: false)
    }
    @MainActor private func checkReviewedImportForEveryEntryPoint(useNativePicker: Bool) throws {
        executionTimeAllowance = 600
        let app = XCUIApplication(); app.launchArguments = ["--kin-test-notebook", UUID().uuidString, "--kin-ui-fixture", "named-friend"]
        if !useNativePicker { app.launchArguments.append("--kin-ui-synthetic-contact") }
        addTeardownBlock { app.terminate() }; app.launch()
        XCTAssertTrue(app.staticTexts["Synthetic Named"].waitForExistence(timeout: 5))
        // Exercise all four entry points with review, save, relationship,
        // visibility and relaunch assertions through the synthetic adapter.
        let routes = useNativePicker ? ["Add person"] : ["Add person","Add parent","Add child","Add partner"]
        for (index,route) in routes.enumerated() {
            if index == 0 { app.buttons[route].tap() }
            else {
                app.staticTexts["Synthetic Named"].tap()
                reveal(app.buttons[route],in: app); app.buttons[route].tap()
                if index == 1 {
                    app.buttons["relationship-details"].tap()
                    app.buttons["Parent relationship, Biological"].tap(); app.buttons["Step"].tap()
                }
                app.buttons["Create new person"].tap()
            }
            app.buttons["Import from Contacts"].tap()
            if useNativePicker {
                // Preserve the existing native path until its replacement is reviewed.
                selectSettledNativeContact(app,name: "John Appleseed",timeout: 10)
            } else {
                let fixture = app.buttons["synthetic-contact-selection"]
                XCTAssertTrue(fixture.waitForExistence(timeout: 10)); fixture.tap()
            }
            XCTAssertTrue(app.navigationBars["Contact birth information"].waitForExistence(timeout: 10))
            if index == 0 { XCTAssertTrue(app.buttons["Import and Save"].isEnabled) }
            let first = app.textFields["Imported first name (optional)"]
            revealPrecisely(first,in: app); first.tap()
            first.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue,count: "John".count) + "Synthetic Saved \(index)")
            XCTAssertTrue(app.buttons["Import and Save"].isEnabled)
            app.buttons["contact-import"].tap()
            XCTAssertFalse(app.navigationBars["Contact birth information"].waitForExistence(timeout: 1))
            let name = "Synthetic Saved \(index) Appleseed"
            XCTAssertTrue(app.staticTexts[name].waitForExistence(timeout: 10))
            XCTAssertFalse(app.navigationBars["Add person"].exists)
            if index == 0 {
                XCTAssertTrue(app.navigationBars[name].waitForExistence(timeout: 5))
                app.navigationBars.buttons["Edit"].tap()
                XCTAssertEqual(editorSwitchWrapper("Friend", in: app).value as? String,"0")
                app.navigationBars["Edit person"].buttons["Cancel"].tap()
            }
            if index == 1 { XCTAssertTrue(app.staticTexts["Step parent"].exists) }
            app.terminate(); app.launch()
        }
        XCTAssertEqual(app.cells.count,2, "Only the source and direct import are listed")
        openAllPeople(app)
        for index in routes.indices { XCTAssertTrue(app.staticTexts["Synthetic Saved \(index) Appleseed"].exists) }
        XCTAssertEqual(app.cells.count,routes.count + 1)
    }
    @MainActor func testChildSurnameIsEditableClearableAndNeverReapplied() {
        let app = XCUIApplication(); app.launchArguments = ["--kin-test-notebook", UUID().uuidString]
        app.launch(); addTeardownBlock { app.terminate() }; app.buttons["Add person"].tap()
        app.textFields["First name (optional)"].tap(); app.textFields["First name (optional)"].typeText("Synthetic")
        app.textFields["Last name (optional)"].tap(); app.textFields["Last name (optional)"].typeText("Vale-Smith")
        editorToggle("Friend", in: app).tap(); app.buttons["Save"].tap()
        XCTAssertTrue(app.navigationBars["Synthetic Vale-Smith"].waitForExistence(timeout: 5)); reveal(app.buttons["Add child"],in: app); app.buttons["Add child"].tap()
        XCTAssertTrue(app.buttons["relationship-details"].exists)
        app.buttons["Create new person"].tap()
        let surname = app.textFields["Last name (optional)"]
        XCTAssertEqual(surname.value as? String,"Vale-Smith")
        surname.tap(); surname.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue,count: "Vale-Smith".count))
        app.buttons["gender-choice"].tap(); app.buttons["Female"].tap()
        XCTAssertEqual(surname.value as? String,"Last name")
        app.buttons["Save"].tap()
        let childLabel = "Synthetic’s child"
        XCTAssertTrue(app.staticTexts[childLabel].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Child · Biological parentage"].exists)
        XCTAssertFalse(app.staticTexts["Age unknown"].exists)
        app.navigationBars.buttons["Main list"].tap()
        let unknown = app.staticTexts["Age unknown"].firstMatch
        XCTAssertTrue(unknown.exists)
        XCTAssertLessThan(unknown.frame.height,30)
        app.terminate(); app.launch()
        app.staticTexts["Synthetic Vale-Smith"].tap(); app.staticTexts[childLabel].tap()
        let childProfile = app.navigationBars[childLabel]
        XCTAssertTrue(childProfile.waitForExistence(timeout: 5))
        let editChild = childProfile.buttons["Edit"]
        XCTAssertTrue(editChild.waitForExistence(timeout: 5))
        XCTAssertTrue(editChild.isHittable)
        editChild.tap()
        XCTAssertEqual(surname.value as? String,"Last name")
    }
    @MainActor func testImportReviewRetainsFailedEditsAndAccessibilityHelpersWrap() throws {
        executionTimeAllowance = 600
        let app = XCUIApplication(); app.launchArguments = ["--kin-test-notebook", UUID().uuidString]
        app.launch(); addTeardownBlock { app.terminate() }; app.buttons["Add person"].tap(); app.buttons["Import from Contacts"].tap()
        selectSettledNativeContact(app,name: "John Appleseed")
        XCTAssertTrue(app.navigationBars["Contact birth information"].waitForExistence(timeout: 10))
        let friends = app.switches.matching(identifier: "contact-connection-friend")
        let friend = friends.firstMatch
        reveal(friend, in: app, requireHittable: true)
        XCTAssertEqual(friends.count, 1)
        revealPrecisely(friend,in: app)
        var previousFriendFrame = CGRect.null
        var friendStableSince = Date()
        let friendReady = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            guard friend.exists && friend.isHittable else { return false }
            let frame = friend.frame
            guard frame.minY >= 145 && frame.maxY < self.formContentBottom(app) else { return false }
            if abs(frame.minY - previousFriendFrame.minY) > 0.5 || abs(frame.height - previousFriendFrame.height) > 0.5 {
                previousFriendFrame = frame; friendStableSince = Date(); return false
            }
            return Date().timeIntervalSince(friendStableSince) >= 1
        },object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [friendReady],timeout: 10),.completed)
        XCTAssertTrue(friend.isHittable)
        let friendFrame = friend.frame
        let diagnostics = XCTAttachment(string: app.debugDescription)
        diagnostics.name = "Synthetic Friend row and toolbar geometry"; diagnostics.lifetime = .keepAlways; add(diagnostics)
        let geometryImage = XCTAttachment(screenshot: app.screenshot())
        geometryImage.name = "Synthetic Friend row before guarded tap"; geometryImage.lifetime = .keepAlways; add(geometryImage)
        XCTAssertGreaterThanOrEqual(friendFrame.minY,145)
        XCTAssertLessThan(friendFrame.maxY,formContentBottom(app))
        XCTAssertEqual(friend.value as? String,"0")
        // Tap the settled, visible row within the form after scrolling.
        app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: friendFrame.maxX - 35,dy: friendFrame.midY)).tap()
        assertSwitchImmediatelyOn(friend, in: app)
        XCTAssertTrue(app.navigationBars["Contact birth information"].exists)
        verifyContactActionGeometry(app, largest: false)
        verifyContactLowerRowsReachable(app, largest: false)
        let first = app.textFields["Imported first name (optional)"]
        revealPrecisely(first,in: app); first.tap()
        first.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue,count: 4) + String(repeating: "x",count: 201))
        XCTAssertEqual(first.value as? String,String(repeating: "x",count: 201))
        XCTAssertTrue(app.buttons["Import and Save"].isEnabled)
        app.buttons["contact-import"].tap()
        XCTAssertTrue(app.alerts["Couldn’t finish"].waitForExistence(timeout: 5)); app.alerts.buttons["OK"].tap()
        reveal(first,in: app,requireHittable: true)
        XCTAssertEqual(first.value as? String,String(repeating: "x",count: 201))
        // The retained ASCII fixture is horizontally scrolled. Place the caret
        // at its visible trailing edge, then delete its complete known length.
        // Hardware Select All can instead leave a native edit menu open.
        first.coordinate(withNormalizedOffset: CGVector(dx: 1,dy: 0.5))
            .withOffset(CGVector(dx: -1,dy: 0)).tap()
        // Observe each bounded deletion chunk before issuing the next one.
        // A bulk key event can return before the field's accessibility value settles.
        for _ in 0..<8 {
            let current = first.value as? String ?? ""
            if current.isEmpty || current == first.placeholderValue { break }
            print("KIN_CI_DELETE before=\(current.count)")
            first.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue,count: min(current.count,32)))
            let shortened = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
                let value = first.value as? String ?? ""
                return value.isEmpty || value == first.placeholderValue || value.count < current.count
            },object: nil)
            let shortenedResult = XCTWaiter.wait(for: [shortened],timeout: 5)
            print("KIN_CI_DELETE after=\((first.value as? String ?? "").count) completed=\(shortenedResult == .completed)")
            guard shortenedResult == .completed else {
                XCTFail("Import review name did not shorten after the deletion chunk"); return
            }
        }
        let cleared = first.value as? String ?? ""
        guard cleared.isEmpty || cleared == first.placeholderValue else {
            XCTFail("Import review name was not fully cleared before replacement"); return
        }
        first.typeText("Synthetic Retry")
        let replacementReady = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            first.value as? String == "Synthetic Retry"
        },object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [replacementReady],timeout: 5),.completed)
        XCTAssertEqual(first.value as? String,"Synthetic Retry", "Verify replacement before retrying Save")
        app.buttons["contact-import"].doubleTap()
        XCTAssertTrue(app.navigationBars["Synthetic Retry Appleseed"].waitForExistence(timeout: 10))
        app.navigationBars.buttons["Main list"].tap()
        XCTAssertEqual(app.cells.count,1)
        app.terminate()
        app.launchArguments += ["-UIPreferredContentSizeCategoryName","UICTContentSizeCategoryAccessibilityXXXL","-UIAccessibilityBoldTextEnabled","YES"]
        app.launch(); app.buttons["Add person"].tap(); app.buttons["Import from Contacts"].tap()
        selectSettledNativeContact(app,name: "John Appleseed")
        let reviewReady = app.navigationBars["Contact birth information"].waitForExistence(timeout: 10)
        if !reviewReady {
            #if targetEnvironment(simulator)
            XCTAssertTrue(app.launchArguments.contains("--kin-test-notebook"))
            let screenshot = XCTAttachment(screenshot: app.screenshot())
            screenshot.name = "Synthetic import accessibility failure"; screenshot.lifetime = .keepAlways; add(screenshot)
            let hierarchy = XCTAttachment(string: app.debugDescription)
            hierarchy.name = "Synthetic import accessibility hierarchy"; hierarchy.lifetime = .keepAlways; add(hierarchy)
            #endif
        }
        XCTAssertTrue(reviewReady)
        verifyContactActionGeometry(app, largest: true)
        let reviewImage = XCTAttachment(screenshot: app.screenshot())
        reviewImage.name = "Contacts review largest text - synthetic"; reviewImage.lifetime = .keepAlways; add(reviewImage)
        try app.performAccessibilityAudit(for: [.contrast,.hitRegion,.textClipped,.trait]) { issue in
            print("Contacts review audit: \(issue.compactDescription); \(issue.detailedDescription); element=\(issue.element?.label ?? "unresolved")")
            // The audit reports a contrast failure for the glass Cancel capsule
            // on iOS 26 and 27. The owner accepted that finding as non-blocking
            // after largest-text iPhone QA (#77). Ignore only that one finding;
            // every other issue, and any other Cancel issue, still fails.
            if issue.auditType == .contrast, issue.element?.identifier == "contact-cancel" { return true }
            return false
        }
        for title in ["What changes","Before importing a photo"] {
            // Section footers can be exposed as Other rather than StaticText.
            let helper = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@",title)).firstMatch
            for _ in 0..<12 {
                if helper.exists && helper.frame.intersects(app.frame) { break }
                app.swipeUp()
            }
            XCTAssertTrue(helper.exists)
            XCTAssertLessThanOrEqual(helper.frame.width,app.frame.width)
            XCTAssertGreaterThan(helper.frame.height,30)
            XCTAssertTrue(helper.label.contains("Import and Save"))
        }
        verifyContactLowerRowsReachable(app, largest: true)
        app.buttons["contact-cancel"].tap()
        requireDismissal(app.navigationBars["Contact birth information"], destination: app.navigationBars["Add person"].buttons["Cancel"])
        app.navigationBars["Add person"].buttons["Cancel"].tap()
        requireDismissal(app.navigationBars["Add person"], destination: app.buttons["people-menu"])
        XCTAssertTrue(app.staticTexts["Synthetic Retry Appleseed"].exists)
        XCTAssertEqual(app.cells.count,1)
    }
    @MainActor func testCompactUnknownAgeWithLongNamesAtStandardAndAccessibilitySizes() {
        let app = XCUIApplication(); app.launchArguments = ["--kin-test-notebook", UUID().uuidString, "--kin-ui-fixture", "long-friend"]
        let parent = "Synthetic Parent With A Long Compound Family Name"
        let child = "Synthetic Child With A Long Compound Family Name"
        app.launch(); addTeardownBlock { app.terminate() }; XCTAssertTrue(app.staticTexts[parent].waitForExistence(timeout: 10))
        app.staticTexts[parent].tap(); reveal(app.buttons["Add child"],in: app); app.buttons["Add child"].tap()
        app.buttons["Create new person"].tap()
        let first = app.textFields["First name (optional)"]; first.tap(); first.typeText(child)
        app.buttons["Save"].tap(); app.navigationBars.buttons["Main list"].tap()
        let status = app.staticTexts["Age unknown"].firstMatch
        XCTAssertTrue(status.exists)
        XCTAssertLessThan(status.frame.height,30)
        XCTAssertGreaterThan(status.frame.width,60)
        XCTAssertLessThanOrEqual(status.frame.maxX,app.frame.maxX)
        app.terminate()
        app.launchArguments += ["-UIPreferredContentSizeCategoryName","UICTContentSizeCategoryAccessibilityXXXL"]
        app.launch(); reveal(status,in: app)
        XCTAssertTrue(status.exists)
        XCTAssertLessThanOrEqual(status.frame.width,app.frame.width)
        XCTAssertGreaterThan(status.frame.height,25)
        XCTAssertTrue(app.staticTexts[parent].exists)
    }
    @MainActor func testDirectFriendTogglePersistsAcrossSaveAndRelaunch() {
        let app = XCUIApplication(); app.launchArguments = ["--kin-test-notebook", UUID().uuidString]
        app.launch(); addTeardownBlock { app.terminate() }
        addPerson(app, name: "Synthetic Friend Toggle")
        app.terminate(); app.launch()
        XCTAssertTrue(app.staticTexts["Synthetic Friend Toggle"].waitForExistence(timeout: 10))
        app.staticTexts["Synthetic Friend Toggle"].tap()
        XCTAssertTrue(app.navigationBars["Synthetic Friend Toggle"].waitForExistence(timeout: 5))
        app.navigationBars.buttons["Edit"].tap()
        XCTAssertEqual(editorSwitchWrapper("Friend", in: app).value as? String, "1")
        app.navigationBars["Edit person"].buttons["Cancel"].tap()
        XCTAssertTrue(app.navigationBars["Synthetic Friend Toggle"].waitForExistence(timeout: 5))
    }
    @MainActor func testBabyMonthLabelsFitIndexAndDetail() {
        let app = XCUIApplication(); app.launchArguments = ["--kin-preview","babies"]
        app.launch()
        for label in ["Age unknown","(Less than 1 month)","(1 month)","(11 months)"] {
            let age = app.staticTexts[label].firstMatch
            XCTAssertTrue(age.waitForExistence(timeout: 5))
            XCTAssertGreaterThanOrEqual(age.frame.minX,0)
            XCTAssertLessThanOrEqual(age.frame.maxX,app.frame.maxX)
            if label == "Age unknown" { XCTAssertLessThan(age.frame.height,30) }
        }
        app.staticTexts["Synthetic Parent"].tap()
        for label in ["Less than 1 month","1 month","11 months","1 year"] {
            // Lazy relationship rows can disappear above the viewport. Restart at
            // the top before finding each label rather than assuming fetch order.
            for _ in 0..<5 { app.swipeDown() }
            let age = app.staticTexts[label].firstMatch
            reveal(age,in: app)
            XCTAssertTrue(age.exists)
        }
        XCTAssertFalse(app.staticTexts["12 months"].exists)
        XCTAssertFalse(app.staticTexts["23 months"].exists)
        app.terminate()
    }
    @MainActor private func selectSettledNativeContact(_ app: XCUIApplication,name: String,timeout: TimeInterval = 45) {
        XCTAssertTrue(waitForNativeContactsPicker(app))
        // Compose the same list → named cell → named text path before one
        // indexed resolution. Multiple actual candidates still reach the
        // existing uniqueness and visibility policy; never choose firstMatch.
        func targets() -> [XCUIElement] {
            app.otherElements.matching(identifier: "ContactsListView")
                .descendants(matching: .cell).matching(identifier: name)
                .descendants(matching: .staticText).matching(identifier: name)
                .allElementsBoundByIndex
        }
        var chosen: XCUIElement?
        var policy = NativeContactRevealPolicy()
        var lastCandidateCount = 0
        var lastVisibleCount = 0
        let deadline = NativeContactRevealDeadline(start: ProcessInfo.processInfo.systemUptime, timeout: timeout)
        var result: XCTWaiter.Result = .timedOut
        while deadline.remaining(now: ProcessInfo.processInfo.systemUptime) > 0 {
            var reveal: (up: Bool, frame: CGRect)?
            let stable = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
                let candidates: [(XCUIElement, CGRect)] = targets().compactMap { target in
                    guard target.exists else { return nil }
                    let frame = target.frame
                    guard frame.minX.isFinite && frame.minY.isFinite && frame.width > 0 && frame.height > 0 else { return nil }
                    return (target, frame)
                }
                if timeout == 10 { print("KIN_CI_CONTACT count=\(candidates.count)") }
                let lowerBound = app.frame.maxY - 100
                let visible = candidates.filter { $0.1.minY >= 145 && $0.1.maxY <= lowerBound && $0.0.isHittable }
                lastCandidateCount = candidates.count
                lastVisibleCount = visible.count
                let decision = policy.observe(candidateCount: candidates.count, visibleCount: visible.count,
                    visibleFrame: visible.count == 1 ? visible[0].1 : nil,
                    soleFrame: candidates.count == 1 ? candidates[0].1 : nil,
                    lowerBound: lowerBound, now: ProcessInfo.processInfo.systemUptime)
                switch decision {
                case .select: chosen = visible[0].0; return true
                case .scrollUp, .scrollDown:
                    reveal = (decision == .scrollUp, candidates[0].1); return true
                case .wait: return false
                }
            },object: nil)
            let remaining = deadline.remaining(now: ProcessInfo.processInfo.systemUptime)
            guard remaining > 0 else { break }
            let observation = XCTWaiter.wait(for: [stable],timeout: remaining)
            guard observation == .completed else { result = observation; break }
            guard deadline.remaining(now: ProcessInfo.processInfo.systemUptime) > 0 else { break }
            if chosen != nil { result = .completed; break }
            guard let step = reveal, deadline.remaining(now: ProcessInfo.processInfo.systemUptime) > 0 else { break }
            // Act outside the predicate, only for a unique finite candidate.
            // A second drag requires an observed change to that candidate's frame.
            let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5,dy: step.up ? 0.72 : 0.38))
            let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5,dy: step.up ? 0.42 : 0.65))
            start.press(forDuration: 0.05,thenDragTo: end)
            policy.didScroll(from: step.frame)
        }
        if result != .completed {
            // Fixed numeric/boolean values captured during the existing wait;
            // do not issue another accessibility query or repeat an interaction.
            let observation = "candidates=\(lastCandidateCount) visible=\(lastVisibleCount) "
                + "scrolls=\(policy.scrolls) unsettled=\(policy.sawUnsettledFrame)"
            XCTContext.runActivity(named: "Synthetic native contact selection failure state") { activity in
                let attachment = XCTAttachment(string: observation)
                attachment.name = "Synthetic native contact selection state"
                attachment.lifetime = .keepAlways
                activity.add(attachment)
            }
        }
        XCTAssertEqual(result,.completed,
                       "Require one stable hittable native contact after bounded reveal")
        guard result == .completed, let largeContactName = chosen else { return }
        XCTAssertTrue(largeContactName.isHittable)
        XCTAssertGreaterThanOrEqual(largeContactName.frame.minY,145)
        XCTAssertLessThanOrEqual(largeContactName.frame.maxY,app.frame.maxY - 100)
        #if targetEnvironment(simulator)
        let targetImage = XCTAttachment(screenshot: app.screenshot())
        targetImage.name = "Synthetic native Contacts target before selection"; targetImage.lifetime = .keepAlways; add(targetImage)
        #endif
        let targetFrame = largeContactName.frame
        print("Synthetic native Contacts target frame: \(targetFrame)")
        app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: targetFrame.midX,dy: targetFrame.midY)).tap()
    }
    @MainActor private func chooseExistingPerson(_ app: XCUIApplication,name: String) {
        let link = app.buttons["Link an existing person"]
        reveal(link, in: app, requireHittable: true)
        XCTAssertTrue(link.isHittable)
        link.tap()
        XCTAssertTrue(app.navigationBars["Choose a person"].waitForExistence(timeout: 5))
        let choice = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@ AND label == %@","existing-person-",name)).firstMatch
        reveal(choice,in: app,requireHittable: true); choice.tap()
        XCTAssertTrue(app.navigationBars["Add relationship"].waitForExistence(timeout: 5))
    }
    @MainActor private func backToRelationshipOptions(_ app: XCUIApplication,title: String) {
        let chooser = app.navigationBars["Choose a person"]
        XCTAssertTrue(chooser.waitForExistence(timeout: 5))
        let back = chooser.buttons[title].exists ? chooser.buttons[title] : chooser.buttons["Back"]
        back.tap()
        XCTAssertTrue(app.navigationBars[title].waitForExistence(timeout: 5))
    }
    @MainActor private func chooseAge(_ app: XCUIApplication,value: Int,contact: Bool = false) {
        let button = app.buttons[(contact ? "contact-" : "") + "choose-estimated-age"]
        if !app.navigationBars["Age in years"].exists {
            reveal(button,in: app); button.tap()
        }
        XCTAssertTrue(app.pickerWheels.firstMatch.waitForExistence(timeout: 5))
        app.pickerWheels.firstMatch.adjust(toPickerWheelValue: String(value))
        capture(app,"Native age wheel selecting " + String(value))
        app.navigationBars["Age in years"].buttons["Done"].tap()
    }
    @MainActor private func verifyContactActionGeometry(_ app: XCUIApplication, largest: Bool) {
        let cancel = app.buttons["contact-cancel"], confirm = app.buttons["contact-import"]
        XCTAssertTrue(cancel.isHittable && confirm.isHittable)
        for button in [cancel,confirm] {
            XCTAssertGreaterThanOrEqual(button.frame.height,44)
            XCTAssertGreaterThanOrEqual(button.frame.width,44)
            XCTAssertGreaterThanOrEqual(button.frame.minX,app.frame.minX)
            XCTAssertLessThanOrEqual(button.frame.maxX,app.frame.maxX)
            XCTAssertLessThanOrEqual(button.frame.maxY,app.frame.maxY)
            XCTAssertTrue(["Cancel","Import and Save"].contains(button.label), "Full action label remains accessible; SwiftUI exposes it on the Button itself")
        }
        XCTAssertFalse(cancel.frame.intersects(confirm.frame))
        let bar = app.navigationBars["Contact birth information"]
        XCTAssertTrue(bar.buttons["contact-cancel"].exists && bar.buttons["contact-import"].exists)
        XCTAssertLessThanOrEqual(cancel.frame.maxX, confirm.frame.minX)
        let image = XCTAttachment(screenshot: app.screenshot())
        image.name = largest ? "Responsive Contacts actions largest - synthetic" : "Responsive Contacts actions standard - synthetic"
        image.lifetime = .keepAlways; add(image)
    }
    @MainActor private func verifyContactLowerRowsReachable(_ app: XCUIApplication, largest: Bool) {
        let selected = app.descendants(matching: .any).matching(identifier: "contact-selected-contact").firstMatch
        let date = app.descendants(matching: .any).matching(identifier: "contact-exact-birthday").firstMatch
        let rows = [(app.buttons["contact-birth-information"],true), (date,true), (selected,false), (app.buttons["Import and Save without photo"],true)]
        let top = max(CGFloat(145),app.navigationBars["Contact birth information"].frame.maxY + 4)
        for (index,pair) in rows.enumerated() {
            let element = pair.0
            var revealed = false
            for _ in 0..<40 {
                let bottom = formContentBottom(app)
                let span = bottom - top
                XCTAssertGreaterThan(span,80)
                var up = index != 0, distance = span * 0.8
                if element.exists {
                    let frame = element.frame
                    if frame.minY >= top && frame.maxY <= bottom {
                        XCTAssertLessThanOrEqual(frame.height,span)
                        if pair.1 { XCTAssertTrue(element.isHittable) }
                        revealed = true; break
                    }
                    up = frame.maxY > bottom
                    // A very short drag can be swallowed by the native Form's pan threshold.
                    distance = min(span * 0.8,max(44,up ? frame.maxY - bottom + 8 : top - frame.minY + 8))
                }
                // Keep the gesture entirely in the scrollable form, never on its fixed actions.
                let mid = (top + bottom) / 2
                let startY = mid + (up ? distance / 2 : -distance / 2)
                let endY = mid + (up ? -distance / 2 : distance / 2)
                app.coordinate(withNormalizedOffset: CGVector(dx: 0.5,dy: startY / app.frame.height))
                    .press(forDuration: 0.05,thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5,dy: endY / app.frame.height)),withVelocity: .slow,thenHoldForDuration: 0.15)
            }
            if !revealed {
                let diagnostic = XCTAttachment(string: "row=\(index) frame=\(element.frame) top=\(top) bottom=\(formContentBottom(app))\n" + app.debugDescription)
                diagnostic.name = "Synthetic lower-row reachability failure"; diagnostic.lifetime = .keepAlways; add(diagnostic)
                let image = XCTAttachment(screenshot: app.screenshot())
                image.name = "Synthetic lower-row failure"; image.lifetime = .keepAlways; add(image)
            }
            XCTAssertTrue(revealed,"Every lower review row must scroll fully into the visible form")
            if index == 2 { XCTAssertTrue(selected.label.contains("John Appleseed")) }
        }
        XCTAssertTrue(app.buttons["contact-cancel"].isHittable && app.buttons["contact-import"].isHittable)
        let image = XCTAttachment(screenshot: app.screenshot())
        image.name = largest ? "Lowest review row visible largest - synthetic" : "Lowest review row visible standard - synthetic"
        image.lifetime = .keepAlways; add(image)
    }
    @MainActor private func formContentBottom(_ app: XCUIApplication) -> CGFloat {
        let keyboard = app.keyboards.firstMatch
        if keyboard.exists { return keyboard.frame.minY - 12 }
        let reviewingContact = app.navigationBars["Contact birth information"].exists
        return app.frame.maxY - (reviewingContact ? 44 : 100)
    }
    /// The editor and Contacts review can expose identical visible labels while
    /// a sheet dismisses. Select the editor by its stable identifier and retain
    /// the same exact accessibility-label requirement as the former label query.
    @MainActor private func editorBirthInformation(_ app: XCUIApplication, expected: String) -> XCUIElement {
        let picker = app.buttons["birth-information"]
        reveal(picker, in: app)
        XCTAssertEqual(picker.label, expected)
        return picker
    }
    @MainActor private func reveal(_ element: XCUIElement, in app: XCUIApplication, requireHittable: Bool = false) {
        for _ in 0..<12 {
            if element.exists {
                let frame = element.frame
                if frame.minY >= 145 && frame.maxY <= formContentBottom(app)
                    && (!requireHittable || element.isHittable) { return }
                if frame.height > 0 && frame.minY < 145 { app.swipeDown(); continue }
            }
            app.swipeUp()
        }
    }
    @MainActor private func revealPrecisely(_ element: XCUIElement, in app: XCUIApplication) {
        for step in 0..<20 {
            guard element.exists else {
                if step < 10 { app.swipeDown() } else { app.swipeUp() }
                continue
            }
            let frame = element.frame
            if preciseFormFrameIsVisible(frame,lowerBound: 145,upperBound: formContentBottom(app)) { return }
            let movingUp = frame.maxY > formContentBottom(app)
            let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5,dy: movingUp ? 0.72 : 0.38))
            let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5,dy: movingUp ? 0.52 : 0.58))
            start.press(forDuration: 0.05,thenDragTo: end)
        }
        // The last permitted gesture can expose the target; check it once.
        if element.exists && preciseFormFrameIsVisible(element.frame,lowerBound: 145,upperBound: formContentBottom(app)) { return }
        XCTFail("Target did not enter the visible form area within the reveal limit")
    }
    @MainActor private func capture(_ app: XCUIApplication, _ name: String) {
        // Layout assertions provide review evidence without retaining screenshots.
        XCTAssertTrue(app.exists, name)
    }
    @MainActor private func openAllPeople(_ app: XCUIApplication) {
        app.buttons["people-menu"].tap(); app.buttons["All People"].tap()
    }
    @MainActor private func addPerson(_ app: XCUIApplication, name: String) {
        let add = app.buttons.matching(identifier: "Add person")
        guard requireTestState(app, "Add person action ready", {
            add.count == 1 && add.element.isHittable
        }) else { return }
        add.element.tap()
        let editor = app.navigationBars["Add person"]
        let firstName = app.textFields["First name (optional)"]
        guard requireTestState(app, "New person editor ready", {
            editor.exists && editor.isHittable && firstName.isHittable
        }) else { return }
        firstName.tap(); firstName.typeText(name)
        guard requireTestState(app, "New person name entered", {
            firstName.value as? String == name
        }) else { return }
        _ = editorToggle("Friend", in: app)
        let friends = app.switches.matching(identifier: "Friend")
        guard requireTestState(app, "Single named Friend control available", {
            friends.count == 1
        }) else { return }
        let controls = friends.element.switches
        guard requireTestState(app, "Friend control unique and initially off", {
            friends.count == 1 && controls.count == 1
                && friends.element.value as? String == "0"
                && controls.element.value as? String == "0"
        }) else { return }
        // The labeled accessibility wrapper spans the row; its nested switch
        // is the demonstrated action target. Let XCTest scroll it into view.
        func recordFriendStage(_ stage: String) -> Bool {
            func state(_ value: String?) -> String { value == "0" ? "off" : value == "1" ? "on" : "unknown" }
            let keyboard = app.keyboards.firstMatch.exists
            let wrapper = state(friends.element.value as? String)
            let control = state(controls.element.value as? String)
            let hittable = controls.element.isHittable
            print("KIN_CI_FRIEND \(stage) keyboard=\(keyboard) wrapper=\(wrapper) control=\(control) hittable=\(hittable)")
            return hittable
        }
        _ = recordFriendStage("before")
        controls.element.tap()
        let wasHittable = recordFriendStage("after")
        // The tap can scroll the switch out of view. Use at most one deliberate
        // reveal, within the same five-second readiness budget; never retap it.
        let readinessDeadline = ProcessInfo.processInfo.systemUptime + 5
        if !wasHittable && ProcessInfo.processInfo.systemUptime < readinessDeadline {
            app.swipeUp()
        }
        let save = editor.buttons.matching(identifier: "Save")
        guard requireTestState(app, "Friend on and Save enabled", {
            friends.count == 1 && controls.count == 1
                && friends.element.value as? String == "1" && controls.element.value as? String == "1"
                && friends.element.isHittable && controls.element.isHittable && save.count == 1
                && save.element.isEnabled && save.element.isHittable
        }, deadline: readinessDeadline) else { return }
        save.element.tap()
        guard requireTestState(app, "Direct save opens saved profile", {
            app.navigationBars[name].exists && !editor.exists
        }) else { return }
        app.navigationBars.buttons["Main list"].tap()
        // Use the original five-second outcome bound for both dismissal and row.
        guard requireTestState(app, "Saved person returned to exact index row", {
            !editor.exists && app.staticTexts[name].exists
                && app.cells.containing(.staticText, identifier: name).count == 1
        }) else { return }
        XCTAssertTrue(app.staticTexts[name].exists)
    }
    @MainActor private func requireTestState(_ app: XCUIApplication, _ stage: String,
                                             _ condition: @escaping () -> Bool,
                                             deadline: TimeInterval? = nil,
                                             file: StaticString = #filePath, line: UInt = #line) -> Bool {
        let initiallyReady = condition()
        if initiallyReady && (deadline == nil || ProcessInfo.processInfo.systemUptime < deadline!) { return true }
        let timeout = deadline.map { max(0, $0 - ProcessInfo.processInfo.systemUptime) } ?? 5
        let expected = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in condition() }, object: nil)
        let ready = timeout > 0 && XCTWaiter.wait(for: [expected], timeout: timeout) == .completed
            && (deadline == nil || ProcessInfo.processInfo.systemUptime < deadline!)
        if !ready {
            recordTestState(app, stage: stage)
            XCTFail("UI precondition failed: " + stage, file: file, line: line)
        }
        return ready
    }
    @MainActor private func recordTestState(_ app: XCUIApplication, stage: String) {
        // Fixed control-state flags only: no names, field contents, contact data,
        // screenshots, store paths, or full accessibility hierarchy.
        let saves = app.buttons.matching(identifier: "Save")
        _ = editorToggle("Friend", in: app)
        let friends = app.switches.matching(identifier: "Friend")
        let value = friends.count == 1 ? friends.element.value as? String : nil
        let friendState = value == "0" ? "off" : value == "1" ? "on" : "unavailable"
        let flags = "stage=\(stage); addEditor=\(app.navigationBars["Add person"].exists); "
            + "editEditor=\(app.navigationBars["Edit person"].exists); "
            + "photos=\(app.navigationBars["Photos"].exists); contacts=\(app.navigationBars["Contacts"].exists); "
            + "birthReview=\(app.navigationBars["Contact birth information"].exists); "
            + "friendUnique=\(friends.count == 1); friend=\(friendState); "
            + "friendHittable=\(friends.count == 1 && friends.element.isHittable); saveUnique=\(saves.count == 1); "
            + "saveEnabled=\(saves.count == 1 && saves.element.isEnabled); alert=\(app.alerts.count > 0)"
        let state = XCTAttachment(string: flags)
        state.name = "Bounded UI control state"; state.lifetime = .keepAlways; add(state)
        print("Kin UI state: " + flags)
    }

}



