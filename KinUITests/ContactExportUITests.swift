import Contacts
import XCTest

final class ContactExportUITests: XCTestCase {
    @MainActor func testCreateOnceAndReviewTheSameContactOnRelaunch() throws {
        #if targetEnvironment(simulator)
        let contacts = CNContactStore()
        try XCTSkipUnless(CNContactStore.authorizationStatus(for: .contacts) == .authorized,
                          "Use an isolated synthetic-only simulator with Contacts access granted to the test runner and Kin.")
        let name = "Synthetic Kin Export " + UUID().uuidString
        func matching() throws -> [CNContact] {
            try contacts.unifiedContacts(matching: CNContact.predicateForContacts(matchingName: name),
                                         keysToFetch: [CNContactGivenNameKey as CNKeyDescriptor])
                .filter { $0.givenName == name }
        }
        XCTAssertTrue(try matching().isEmpty)
        addTeardownBlock {
            let request = CNSaveRequest()
            for contact in try matching() {
                if let mutable = contact.mutableCopy() as? CNMutableContact { request.delete(mutable) }
            }
            try contacts.execute(request)
            XCTAssertTrue(try matching().isEmpty)
        }
        let app = XCUIApplication()
        app.launchArguments = ["--kin-test-notebook", UUID().uuidString]
        app.launch()
        try tap(app.buttons["Add person"], in: app)
        XCTAssertTrue(app.buttons["Import from Contacts"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["Export to Contacts"].exists)
        let field = app.textFields["First name (optional)"]
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        field.tap()
        field.typeText(name)
        try tap(app.buttons["Save"], in: app)
        XCTAssertTrue(app.navigationBars[name].waitForExistence(timeout: 10))
        func openExport() throws {
            try tap(app.navigationBars.buttons["Edit"], in: app)
            let export = app.buttons["Export to Contacts"]
            for _ in 0..<6 where !export.isHittable { app.swipeUp() }
            XCTAssertTrue(app.buttons["Import from Contacts"].exists)
            try tap(export, in: app)
            try tap(app.buttons["Review contact"], in: app)
        }

        try openExport()
        try tap(app.buttons["Review a new contact"], in: app)
        XCTAssertTrue(try matching().isEmpty, "Preview must not create a contact")
        try tap(app.buttons["Back to fields"], in: app)
        XCTAssertTrue(try matching().isEmpty, "Backing out must not create a contact")
        try tap(app.buttons["Review a new contact"], in: app)
        try tap(app.buttons["Confirm and create contact"], in: app)
        XCTAssertTrue(app.staticTexts["Created in Contacts"].waitForExistence(timeout: 10))
        let created = try XCTUnwrap(matching().only)
        app.terminate()
        app.launch()
        try tap(app.buttons["people-menu"], in: app)
        XCTAssertTrue(app.buttons["All people"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Export to Contacts"].exists)
        try tap(app.buttons["All people"], in: app)
        try tap(app.staticTexts[name], in: app)
        try openExport()
        XCTAssertFalse(app.buttons["Review a new contact"].exists)
        try tap(app.buttons["Review the linked contact"], in: app)
        try tap(app.buttons["Confirm and update contact"], in: app)
        XCTAssertTrue(app.staticTexts["Updated in Contacts"].waitForExistence(timeout: 10))
        XCTAssertEqual(try matching().map(\.identifier), [created.identifier])
        #else
        throw XCTSkip("Native Contacts writes require an isolated synthetic-only simulator.")
        #endif
    }

    @MainActor func testSavedEditorGroupsContactsBelowPhotoAtBothTextSizes() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        defer { app.terminate() }
        for large in [false, true] {
            app.launchArguments = ["--kin-test-notebook", UUID().uuidString, "--kin-ui-fixture", "named-friend"]
            if large {
                app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
            }
            app.launch()
            try tap(app.staticTexts["Synthetic Named"], in: app)
            try tap(app.navigationBars.buttons["Edit"], in: app)
            let notes = app.staticTexts["Notes"]
            let photo = app.staticTexts["Photo"]
            let heading = app.staticTexts["Import & Export"]
            var sawNotes = false
            var sawPhoto = false
            var sawHeading = false
            for _ in 0..<12 {
                if notes.isHittable { sawNotes = true }
                if photo.isHittable {
                    XCTAssertTrue(sawNotes, "Notes should come before Photo")
                    if notes.isHittable { XCTAssertLessThan(notes.frame.minY, photo.frame.minY) }
                    sawPhoto = true
                }
                if heading.isHittable {
                    XCTAssertTrue(sawPhoto, "The Contacts group should follow Photo")
                    sawHeading = true
                    break
                }
                app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.72))
                    .press(forDuration: 0.08, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.50)))
            }
            XCTAssertTrue(sawHeading)
            let importButton = app.buttons["Import from Contacts"]
            let exportButton = app.buttons["Export to Contacts"]
            for _ in 0..<4 where !exportButton.isHittable { app.swipeUp() }
            XCTAssertTrue(importButton.exists)
            XCTAssertTrue(exportButton.isHittable)
            XCTAssertLessThan(importButton.frame.minY, exportButton.frame.minY)
            if !large {
                let screenshot = XCTAttachment(screenshot: app.screenshot())
                screenshot.name = "Import and Export buttons without divider"
                screenshot.lifetime = .keepAlways
                add(screenshot)
            }
            try tap(exportButton, in: app)
            let export = app.navigationBars["Export to Contacts"]
            XCTAssertTrue(export.waitForExistence(timeout: 5))
            export.buttons["Cancel"].tap()
            XCTAssertTrue(app.navigationBars["Edit person"].waitForExistence(timeout: 5))

            let importHelp = app.staticTexts["Import a name and birthday from Contacts, plus a photo if Kin can confirm the person is at least 18."]
            let exportHelp = app.staticTexts["Export this person’s saved details to Contacts."]
            for _ in 0..<6 where !exportHelp.isHittable { app.swipeUp() }
            XCTAssertTrue(importHelp.exists && exportHelp.isHittable)
            XCTAssertGreaterThanOrEqual(exportHelp.frame.minY - importHelp.frame.maxY, 10,
                                       "Import and Export should read as separate paragraphs")

            let connection = app.staticTexts["Your connection"]
            for _ in 0..<14 where !connection.isHittable { app.swipeUp() }
            XCTAssertTrue(connection.isHittable)
            app.terminate()
        }
    }

    @MainActor func testFindExistingContactsActionIsDistinctAndSearches() throws {
        #if targetEnvironment(simulator)
        try XCTSkipUnless(CNContactStore.authorizationStatus(for: .contacts) == .authorized,
                          "Use an isolated simulator with Contacts authorized for the runner and Kin.")
        let app = XCUIApplication()
        app.launchArguments = ["--kin-test-notebook", UUID().uuidString, "--kin-ui-fixture", "named-friend"]
        app.launch()
        defer { app.terminate() }
        try tap(app.staticTexts["Synthetic Named"], in: app)
        try tap(app.navigationBars.buttons["Edit"], in: app)
        try tap(app.buttons["Export to Contacts"], in: app)
        try tap(app.buttons["Review contact"], in: app)
        let name = app.textFields["Contact name"]
        let find = app.buttons["Find existing contacts"]
        try tap(name, in: app)
        XCTAssertFalse(find.isEnabled)
        name.typeText("Kin Fixture No Match " + UUID().uuidString.prefix(8))
        XCTAssertTrue(find.isEnabled)
        let keyboard = app.keyboards.firstMatch
        XCTAssertTrue(keyboard.exists, "Verify the search action with the software keyboard open")
        XCTAssertTrue(find.isHittable, "Find must be tappable without dismissing the keyboard")
        XCTAssertLessThanOrEqual(find.frame.maxY, keyboard.frame.minY)
        find.tap()
        let empty = app.staticTexts["No accessible contacts match that search."]
        for _ in 0..<3 where !empty.isHittable { app.swipeUp() }
        XCTAssertTrue(empty.isHittable)
        XCTAssertEqual(app.keyboards.count, 0)
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "Existing contact search action and results"
        screenshot.lifetime = .keepAlways
        add(screenshot)
        #else
        throw XCTSkip("Contacts search requires an isolated synthetic simulator.")
        #endif
    }

    @MainActor func testDeniedOrLimitedAccessLinksToKinSettings() throws {
        #if targetEnvironment(simulator)
        guard let access = ProcessInfo.processInfo.environment["KIN_TEST_CONTACT_SETTINGS"],
              ["limited", "denied"].contains(access) else {
            throw XCTSkip("Use an isolated simulator configured for limited or denied Contacts access.")
        }
        let app = XCUIApplication()
        defer { app.terminate() }
        for large in [false, true] {
            app.launchArguments = ["--kin-test-notebook", UUID().uuidString, "--kin-ui-fixture", "named-friend"]
            if large {
                app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
            }
            app.launch()
            try tap(app.staticTexts["Synthetic Named"], in: app)
            try tap(app.navigationBars.buttons["Edit"], in: app)
            try tap(app.buttons["Export to Contacts"], in: app)
            try tap(app.buttons["Review contact"], in: app)
            XCTAssertFalse(app.buttons["Open Settings"].exists)
            let inlineLink = app.links["Settings"]
            // At AX5 a sliver of the link can be hittable under the home indicator.
            // Scroll until the entire line is clear of the toolbar and bottom edge.
            let top = app.navigationBars["Export to Contacts"].frame.maxY
            let bottom = app.frame.maxY - 44
            func linkIsVisible() -> Bool {
                inlineLink.isHittable && preciseFormFrameIsVisible(inlineLink.frame, lowerBound: top, upperBound: bottom)
            }
            for _ in 0..<8 where !linkIsVisible() {
                let up = !inlineLink.exists || inlineLink.frame.minY >= top
                let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: up ? 0.72 : 0.50))
                let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: up ? 0.50 : 0.72))
                start.press(forDuration: 0.08, thenDragTo: end)
            }
            XCTAssertTrue(linkIsVisible())
            let screenshot = XCTAttachment(screenshot: app.screenshot())
            screenshot.name = large ? "Inline Settings link - largest" : "Inline Settings link - standard"
            screenshot.lifetime = .keepAlways
            add(screenshot)
            try tap(inlineLink, in: app)
            let settings = XCUIApplication(bundleIdentifier: "com.apple.Preferences")
            XCTAssertTrue(settings.wait(for: .runningForeground, timeout: 10))
            // Simulator may present the Settings root for the documented app URL.
            // Device QA verifies where Settings lands and that access can be changed.
            // Give both sizes a fresh Settings launch. The simulator can expire
            // the first Settings process in the background during the AX5 pass.
            if !large { settings.terminate() }
            app.terminate()
        }
        #else
        throw XCTSkip("Contacts permission and Settings navigation use an isolated simulator.")
        #endif
    }

    @MainActor private func tap(_ element: XCUIElement, in app: XCUIApplication,
                                file: StaticString = #filePath, line: UInt = #line) throws {
        for _ in 0..<5 {
            if element.isHittable { break }
            app.swipeUp()
        }
        guard element.waitForExistence(timeout: 5), element.isHittable, element.isEnabled else {
            XCTFail("Could not reach expected control: \(element)", file: file, line: line)
            throw CocoaError(.featureUnsupported)
        }
        element.tap()
    }
}

private extension Array {
    var only: Element? { count == 1 ? first : nil }
}
