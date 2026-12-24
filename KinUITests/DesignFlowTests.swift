import XCTest

final class DesignFlowTests: XCTestCase {
    @MainActor func testIdentityCardOmitsMissingDetailsAtBothTextSizes() {
        checkIdentityCard(for: "Jordan Park") { app, size in
            for item in ["profile-basics", "Age unknown", "Unspecified", "Birthday", "School grade",
                         "Allergies", "profile-notes", "Add a link"] {
                XCTAssertFalse(app.staticTexts[item].exists, "Unexpected \(item) on a name-only profile")
            }
            revealProfileItem(app.staticTexts["Family"], in: app)
            capture("Name only - " + size)
            let actions = [
                ("Add partner", "Add partner"), ("Add child", "Add child"),
                ("Add parent", "Add parent"), ("add-pet", "Add pet"),
                ("Compare with someone", "Compare with"), ("View family tree", "Family tree")
            ]
            var firstRow: CGRect?
            for (id, title) in actions {
                let button = app.buttons[id]
                revealProfileItem(button, in: app)
                let frame = button.frame
                if let firstRow {
                    XCTAssertEqual(frame.minX, firstRow.minX, accuracy: 1, id)
                    XCTAssertEqual(frame.maxX, firstRow.maxX, accuracy: 1, id)
                } else {
                    firstRow = frame
                    XCTAssertGreaterThanOrEqual(frame.width, app.frame.width - 80)
                }
                XCTAssertGreaterThanOrEqual(frame.height, 52 - 0.01, id)
                // The space past the title must activate only its own row.
                button.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5)).tap()
                let destination = app.navigationBars[title]
                XCTAssertTrue(destination.waitForExistence(timeout: 5), id)
                if title.hasPrefix("Add ") {
                    destination.buttons["Cancel"].tap()
                } else {
                    let back = destination.buttons["Jordan Park"]
                    (back.exists ? back : destination.buttons["Back"]).tap()
                }
                XCTAssertTrue(destination.waitForNonExistence(timeout: 5), id)
                XCTAssertTrue(app.navigationBars["Jordan Park"].waitForExistence(timeout: 5))
            }
            capture("Grouped profile actions - " + size)
        }
    }

    @MainActor func testIdentityCardShowsFactsAndNoteBeforeFamilyAtBothTextSizes() {
        checkIdentityCard(for: "Katie Chen") { app, size in
            let basics = app.staticTexts["profile-basics"]
            XCTAssertEqual(basics.label, "38 years · Friend")
            XCTAssertLessThanOrEqual(app.staticTexts["profile-name"].frame.maxY, basics.frame.minY)
            capture("Adult with photo - " + size)

            let birthday = app.staticTexts["Birthday"]
            let note = app.staticTexts["profile-notes"]
            let family = app.staticTexts["Family"]
            revealProfileItem(birthday, in: app)
            revealProfileItem(note, in: app)
            XCTAssertEqual(note.label, "Ask how the pottery class went.")
            XCTAssertLessThan(birthday.frame.maxY, note.frame.minY)
            revealProfileItem(family, in: app)
            XCTAssertLessThan(note.frame.maxY, family.frame.minY)
            capture("Saved note and family - " + size)
            for id in ["Add partner", "Add child", "Add parent", "add-pet"] {
                revealProfileItem(app.buttons[id], in: app)
                XCTAssertEqual(app.buttons.matching(identifier: id).count, 1)
            }
            XCTAssertFalse(app.staticTexts["Add a link"].exists)
            capture("Grouped add actions after links - " + size)
        }
    }

    @MainActor func testIdentityCardChildShowsGradeAndLinksAtBothTextSizes() {
        checkIdentityCard(for: "Katie Chen") { app, size in
            let child = app.staticTexts["Mina Chen"]
            revealProfileItem(child, in: app)
            child.tap()
            XCTAssertTrue(app.navigationBars["Mina Chen"].waitForExistence(timeout: 5))
            XCTAssertEqual(app.staticTexts["profile-name"].label, "Mina Chen")
            XCTAssertEqual(app.staticTexts["profile-basics"].label, "8 years")
            capture("Child without a photo - " + size)

            // The fixture has a January birthday. Kin changes grades on September 1.
            let month = Calendar(identifier: .gregorian).component(.month, from: Date())
            revealProfileItem(app.staticTexts[month < 9 ? "2nd Grade" : "3rd Grade"], in: app)
            revealProfileItem(app.staticTexts["Cashews"], in: app)
            let note = app.staticTexts["profile-notes"]
            revealProfileItem(note, in: app)
            XCTAssertEqual(note.label, "Bring the star map.")
            capture("Child details - " + size)

            let parent = app.staticTexts["Sam Lee"]
            revealProfileItem(parent, in: app)
            capture("Child family links - " + size)
            parent.tap()
            XCTAssertTrue(app.navigationBars["Sam Lee"].waitForExistence(timeout: 5))
            XCTAssertEqual(app.staticTexts["profile-name"].label, "Sam Lee")
        }
    }

    @MainActor private func checkIdentityCard(for name: String, check: (XCUIApplication, String) -> Void) {
        continueAfterFailure = false
        let app = XCUIApplication()
        defer { app.terminate() }
        for (category, size) in [("UICTContentSizeCategoryL", "standard"),
                                 ("UICTContentSizeCategoryAccessibilityXXXL", "largest")] {
            app.launchArguments = ["--kin-preview", "identity-card", "-UIPreferredContentSizeCategoryName", category]
            app.launch()
            XCTAssertTrue(app.navigationBars["Main list"].waitForExistence(timeout: 10))
            let person = app.staticTexts[name]
            revealProfileItem(person, in: app)
            person.tap()
            XCTAssertTrue(app.navigationBars[name].waitForExistence(timeout: 5))
            XCTAssertEqual(app.staticTexts["profile-name"].label, name)
            XCTAssertTrue(app.navigationBars.buttons["Edit"].isHittable)
            check(app, size)
            app.terminate()
        }
    }

    @MainActor private func revealProfileItem(_ item: XCUIElement, in app: XCUIApplication,
                                             file: StaticString = #filePath, line: UInt = #line) {
        // Move a little at a time so adjacent facts stay visible at the largest text size.
        for _ in 0..<16 {
            if item.exists && item.isHittable && item.frame.midY < app.frame.maxY - 44 { return }
            let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.72))
            start.press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)))
        }
        XCTFail("Could not reveal \(item)", file: file, line: line)
    }

    @MainActor func testFourChildPreviewAndEditSheet() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--kin-preview", "babies"]
        app.launch()
        defer { app.terminate() }

        let parent = app.staticTexts["Synthetic Parent"]
        XCTAssertTrue(parent.waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["Kin"].exists)
        let previews = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH %@", "child-preview-"))
        XCTAssertEqual(previews.count, 4)
        XCTAssertTrue(app.staticTexts["+2 more"].exists)
        let parentAge = Calendar(identifier: .gregorian).component(.year, from: Date()) - 1980
        let familySummary = "Synthetic Parent. \(parentAge) years. Synthetic Unknown, Age unknown. Synthetic Newborn, Less than 1 month. Synthetic One Month, 1 month. Synthetic Eleven Months, 11 months. 2 more children"
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", familySummary)).firstMatch.isHittable)
        capture("Kin 2 index")

        parent.tap()
        let profile = app.navigationBars["Synthetic Parent"]
        XCTAssertTrue(profile.waitForExistence(timeout: 5))
        capture("Kin 2 profile")
        profile.buttons["Edit"].tap()
        let editor = app.navigationBars["Edit person"]
        XCTAssertTrue(editor.waitForExistence(timeout: 5))
        XCTAssertTrue(app.textFields["First name (optional)"].exists)
        capture("Kin 2 edit sheet")
        editor.buttons["Cancel"].tap()
        XCTAssertTrue(profile.waitForExistence(timeout: 5))
    }

    @MainActor func testAllPeopleCardsOpenFromTrailingEdgeAtBothTextSizes() {
        continueAfterFailure = false
        let app = XCUIApplication()
        let longName = "Synthetic Parent With A Long Compound Family Name"
        app.launchArguments = ["--kin-test-notebook", UUID().uuidString, "--kin-ui-fixture", "long-friend"]
        app.launch()
        defer { app.terminate() }

        let add = app.buttons["Add person"]
        XCTAssertTrue(add.waitForExistence(timeout: 10))
        add.tap()
        let name = app.textFields["First name (optional)"]
        name.tap(); name.typeText("Al")
        app.buttons["Save"].tap()
        XCTAssertTrue(app.navigationBars["Al"].waitForExistence(timeout: 5))
        app.navigationBars.buttons["Main list"].tap()

        for large in [false, true] {
            if large {
                app.terminate()
                app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"]
                app.launch()
            }
            XCTAssertTrue(app.navigationBars["Main list"].waitForExistence(timeout: 10))
            XCTAssertTrue(app.staticTexts[longName].waitForExistence(timeout: 5))
            app.buttons["people-menu"].tap()
            let allPeople = app.buttons["All People"]
            // Under parallel simulator load the native menu can report its row
            // before the presentation settles. Wait for a stable, hittable row
            // before the single tap; the destination and trailing-edge checks
            // still have to pass without retries.
            var lastFrame: CGRect?
            var stableSince = Date()
            let menuReady = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
                guard allPeople.exists && allPeople.isHittable else {
                    lastFrame = nil
                    return false
                }
                let frame = allPeople.frame
                guard lastFrame == frame else {
                    lastFrame = frame
                    stableSince = Date()
                    return false
                }
                return Date().timeIntervalSince(stableSince) >= 1
            }, object: nil)
            XCTAssertEqual(XCTWaiter.wait(for: [menuReady], timeout: 8), .completed,
                           "Wait for the native navigation menu to settle")
            allPeople.tap()
            XCTAssertTrue(app.navigationBars["All people"].waitForExistence(timeout: 5))
            XCTAssertTrue(app.staticTexts[longName].exists)
            capture(large ? "All people cards - accessibility text" : "All people cards - standard text")

            for person in ["Al", longName] {
                let row = app.cells.containing(.staticText, identifier: person).firstMatch
                XCTAssertTrue(row.isHittable)
                let search = app.searchFields.firstMatch
                XCTAssertTrue(search.exists)
                let point = app.coordinate(withNormalizedOffset: .zero)
                    .withOffset(CGVector(dx: search.frame.maxX - 16, dy: row.frame.midY))
                point.tap()
                XCTAssertTrue(app.navigationBars[person].waitForExistence(timeout: 5))
                app.navigationBars.buttons["All people"].tap()
            }
        }
    }

    @MainActor func testFamilyIndexAlignmentFixturesAtMultipleTextSizes() {
        continueAfterFailure = false
        let app = XCUIApplication()
        defer { app.terminate() }
        let sizes = [
            ("UICTContentSizeCategoryL", "standard"),
            ("UICTContentSizeCategoryXXXL", "larger"),
            ("UICTContentSizeCategoryAccessibilityL", "accessibility")
        ]
        for (size, label) in sizes {
            app.launchArguments = ["--kin-preview", "index-alignment", "-UIPreferredContentSizeCategoryName", size]
            app.launch()
            let parent = app.staticTexts["Synthetic Index Parent"]
            XCTAssertTrue(parent.waitForExistence(timeout: 10))
            XCTAssertTrue(app.staticTexts["Partner: Synthetic Partner"].exists)
            let familySummary = "Synthetic Index Parent. Partner: Synthetic Partner. Synthetic Avery, Approximately 5 years, Approximately Kindergarten. Synthetic Riley, Age unknown. Synthetic Sam, 6 years, 1st Grade"
            let familyCard = app.descendants(matching: .any)
                .matching(NSPredicate(format: "label == %@", familySummary)).firstMatch
            XCTAssertTrue(familyCard.isHittable)
            let previews = app.descendants(matching: .any)
                .matching(NSPredicate(format: "identifier BEGINSWITH %@", "child-preview-"))
            XCTAssertEqual(previews.count, 3)
            let withGrade = previews.matching(NSPredicate(format: "label CONTAINS %@", "Kindergarten")).firstMatch
            let withoutGrade = previews.matching(NSPredicate(format: "label CONTAINS %@", "Synthetic Riley")).firstMatch
            let exactGrade = previews.matching(NSPredicate(format: "label CONTAINS %@", "Synthetic Sam")).firstMatch
            XCTAssertTrue(withGrade.exists)
            XCTAssertTrue(withoutGrade.exists)
            XCTAssertTrue(exactGrade.exists)
            XCTAssertTrue(withGrade.label.contains("(~5 yo)"))
            XCTAssertTrue(exactGrade.label.contains("(6 yo)"))
            XCTAssertTrue(withGrade.label.contains("Approximately Kindergarten"))
            XCTAssertFalse(withGrade.label.contains("~Kindergarten"))
            XCTAssertTrue(exactGrade.label.contains("1st Grade"))
            XCTAssertFalse(exactGrade.label.contains("Approximately"))
            XCTAssertFalse(exactGrade.label.contains("~1st Grade"))
            if label == "accessibility" {
                XCTAssertGreaterThan(withoutGrade.frame.minY, withGrade.frame.maxY)
            } else {
                XCTAssertEqual(withGrade.frame.minY, withoutGrade.frame.minY, accuracy: 2)
            }
            capture("Family index grades - " + label)
            familyCard.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5)).tap()
            XCTAssertTrue(app.navigationBars["Synthetic Index Parent"].waitForExistence(timeout: 5))
            if label == "standard" {
                app.staticTexts["Synthetic Avery"].tap()
                XCTAssertTrue(app.staticTexts["Approximately Kindergarten"].waitForExistence(timeout: 5))
                capture("Profile estimated school grade")
                app.navigationBars.buttons["Synthetic Index Parent"].tap()
                app.staticTexts["Synthetic Sam"].tap()
                XCTAssertTrue(app.staticTexts["1st Grade"].waitForExistence(timeout: 5))
                capture("Profile exact-birthday school grade")
            }
            app.terminate()
        }
    }

    @MainActor func testMainListCardWithoutChildrenOmitsPlaceholder() {
        let app = XCUIApplication()
        app.launchArguments = ["--kin-test-notebook", UUID().uuidString, "--kin-ui-fixture", "long-friend"]
        app.launch()
        defer { app.terminate() }

        let name = "Synthetic Parent With A Long Compound Family Name"
        XCTAssertTrue(app.staticTexts[name].waitForExistence(timeout: 10))
        XCTAssertFalse(app.staticTexts["No children added yet"].exists)
        let card = app.buttons[name]
        XCTAssertTrue(card.exists, "The accessible card label should contain only the person's name.")
        card.tap()
        XCTAssertTrue(app.navigationBars[name].waitForExistence(timeout: 5))
    }

    @MainActor func testMainListCardAgesAtBothTextSizes() {
        continueAfterFailure = false
        let app = XCUIApplication()
        defer { app.terminate() }
        for large in [false, true] {
            app.launchArguments = ["--kin-preview", "main-list-ages", "-UIPreferredContentSizeCategoryName",
                                   large ? "UICTContentSizeCategoryAccessibilityXXXL" : "UICTContentSizeCategoryL"]
            app.launch()
            let name = app.staticTexts["Marcus Hill"]
            XCTAssertTrue(name.waitForExistence(timeout: 10))
            let age = app.staticTexts["(42)"]
            let partner = app.staticTexts["Partner: Sam Lee"]
            XCTAssertTrue(age.exists && partner.exists)
            XCTAssertFalse(name.frame.intersects(age.frame))
            XCTAssertLessThanOrEqual(max(name.frame.maxY, age.frame.maxY), partner.frame.minY + 1)
            if !large {
                XCTAssertGreaterThan(age.frame.minX, name.frame.maxX)
                XCTAssertTrue((name.frame.minY...name.frame.maxY).contains(age.frame.midY))
            }
            capture(large ? "Main list ages - largest" : "Main list ages - standard")

            // The card speaks full units even when its child previews abbreviate years.
            let summary = "Marcus Hill. 42 years. Partner: Sam Lee. Eli Hill, 1 year. Ada Hill, 3 months. June Hill, 1 month"
            let card = app.buttons[summary]
            XCTAssertTrue(card.exists)
            let previews = app.descendants(matching: .any)
                .matching(NSPredicate(format: "identifier BEGINSWITH %@", "child-preview-"))
            func preview(_ name: String, _ age: String) -> XCUIElement {
                previews.matching(NSPredicate(format: "label CONTAINS %@ AND label CONTAINS %@", name, age)).firstMatch
            }
            XCTAssertEqual(previews.count, 3)
            let eli = preview("Eli Hill", "(1 yo)")
            let ada = preview("Ada Hill", "(3 months)")
            let june = preview("June Hill", "(1 month)")
            if large {
                if !ada.isHittable { app.swipeUp() }
                XCTAssertGreaterThan(ada.frame.minY, eli.frame.maxY)
                if !june.isHittable { app.swipeUp() }
                capture("Main list child ages - largest")
            } else {
                XCTAssertEqual(eli.frame.minY, ada.frame.minY, accuracy: 2)
                XCTAssertGreaterThan(ada.frame.minX, eli.frame.maxX)
            }
            XCTAssertGreaterThan(june.frame.minY, ada.frame.maxY)
            // At the largest size the card's center can be behind the search field.
            let target = large ? june : card
            XCTAssertTrue(target.isHittable)
            target.tap()
            XCTAssertTrue(app.navigationBars["Marcus Hill"].waitForExistence(timeout: 5))
            XCTAssertEqual(app.staticTexts["profile-basics"].label, "42 years · Friend")
            capture(large ? "Profile age - largest" : "Profile age - standard")
            for spokenAge in ["1 year", "3 months", "1 month"] {
                // Relationship rows may be ordered independently from Main list previews.
                // Search each age from the top rather than assuming its position.
                let age = app.staticTexts[spokenAge].firstMatch
                if !age.exists || !age.isHittable {
                    for _ in 0..<5 { app.swipeDown() }
                }
                revealProfileItem(age, in: app)
                XCTAssertEqual(age.label, spokenAge)
                XCTAssertLessThanOrEqual(age.frame.maxX, app.frame.maxX)
            }
            capture(large ? "Profile child ages - largest" : "Profile child ages - standard")
            app.terminate()
        }
    }

    @MainActor func testFamilyIndexOmitsUnknownPetAgeAndKeepsKnownAge() {
        let app = XCUIApplication()
        app.launchArguments = ["--kin-preview", "index-pets"]
        app.launch()
        defer { app.terminate() }
        XCTAssertTrue(app.staticTexts["Synthetic Index Parent"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["Biscuit"].exists)
        XCTAssertTrue(app.staticTexts["Dog · Puppy"].exists)
        XCTAssertTrue(app.staticTexts["Skeeter"].exists)
        XCTAssertTrue(app.staticTexts["Turtle"].exists)
        XCTAssertFalse(app.staticTexts["Turtle · Age unknown"].exists)
        let summary = app.descendants(matching: .any).matching(NSPredicate(
            format: "label ENDSWITH %@", "Pets. Biscuit, Dog, Estimated age: Puppy. Skeeter, Turtle"
        )).firstMatch
        XCTAssertTrue(summary.exists)
        capture("Kin Main list: child name emphasis and unknown pet age hidden")
    }

    @MainActor func testPetBadgesOnMainListAndProfileAtBothTextSizes() {
        continueAfterFailure = false
        let app = XCUIApplication()
        defer { app.terminate() }
        for large in [false, true] {
            app.launchArguments = ["--kin-preview", "index-pets"]
            if large {
                app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
            }
            app.launch()
            let name = "Synthetic Index Parent"
            let parent = app.staticTexts[name]
            XCTAssertTrue(parent.waitForExistence(timeout: 10))
            let preview = app.staticTexts["Biscuit"]
            for _ in 0..<10 where !preview.isHittable { app.swipeUp() }
            XCTAssertTrue(preview.isHittable)
            capture(large ? "Main list pet badge - largest" : "Main list pet badge - standard")
            let familyCard = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", name + ".")).firstMatch
            XCTAssertTrue(familyCard.isHittable)
            familyCard.tap()

            let profile = app.navigationBars[name]
            XCTAssertTrue(profile.waitForExistence(timeout: 5))
            let petRow = app.buttons.matching(NSPredicate(
                format: "identifier BEGINSWITH %@ AND label CONTAINS %@","pet-profile-row-","Biscuit"
            )).firstMatch
            for _ in 0..<14 where !petRow.isHittable { app.swipeUp() }
            XCTAssertTrue(petRow.isHittable)
            XCTAssertTrue(petRow.label.contains("Dog"))
            XCTAssertTrue(petRow.label.contains("Puppy"))
            capture(large ? "Profile pet badge - largest" : "Profile pet badge - standard")
            XCTAssertGreaterThanOrEqual(petRow.frame.height, 44)
            petRow.tap()
            let editor = app.navigationBars["Edit pet"]
            XCTAssertTrue(editor.waitForExistence(timeout: 5))
            XCTAssertFalse(app.navigationBars["Biscuit"].exists, "No intermediate pet details screen")
            XCTAssertEqual(app.textFields["pet-name"].value as? String, "Biscuit")
            editor.buttons["Cancel"].tap()
            requireDismissal(editor, destination: profile.buttons["Edit"])
            app.terminate()
        }
    }

    @MainActor func testSheetActionPaddingKeepsSaveAndImportReachable() {
        continueAfterFailure = false
        let app = XCUIApplication()
        defer { app.terminate() }
        for large in [false, true] {
            app.launchArguments = ["--kin-preview", "empty", "--kin-ui-synthetic-contact"]
            if large {
                app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
            }
            app.launch()
            let add = app.buttons["Add person"]
            XCTAssertTrue(add.waitForExistence(timeout: 10))
            add.tap()
            let bar = app.navigationBars["Add person"]
            XCTAssertTrue(bar.waitForExistence(timeout: 5))
            let cancel = bar.buttons["Cancel"], save = bar.buttons["Save"]
            XCTAssertTrue(cancel.isHittable && save.isHittable)
            XCTAssertFalse(cancel.frame.intersects(save.frame))
            XCTAssertGreaterThanOrEqual(save.frame.width, 65)
            capture(large ? "Add person toolbar - largest" : "Add person toolbar - standard")

            app.buttons["Import from Contacts"].tap()
            app.buttons["synthetic-contact-selection"].tap()
            XCTAssertTrue(app.navigationBars["Contact birth information"].waitForExistence(timeout: 5))
            let importButton = app.buttons["contact-import"], importCancel = app.buttons["contact-cancel"]
            XCTAssertEqual(importButton.label, "Import and Save")
            XCTAssertTrue(importButton.isHittable && importCancel.isHittable)
            XCTAssertFalse(importButton.frame.intersects(importCancel.frame))
            XCTAssertLessThanOrEqual(importButton.frame.maxX, app.frame.maxX)
            capture(large ? "Contacts toolbar - largest" : "Contacts toolbar - standard")
            importCancel.tap()
            XCTAssertTrue(bar.waitForExistence(timeout: 5))
            cancel.tap()
            XCTAssertTrue(add.waitForExistence(timeout: 5))
            app.terminate()
        }
    }

    @MainActor func testNewContactCanSaveWithStandaloneNoPhotoButtonAtLargestText() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--kin-preview", "empty", "--kin-ui-synthetic-contact-with-photo",
                               "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launch()
        defer { app.terminate() }
        let add = app.buttons["Add person"]
        XCTAssertTrue(add.waitForExistence(timeout: 10))
        add.tap()
        let importAction = app.buttons["Import from Contacts"]
        XCTAssertTrue(importAction.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Export to Contacts"].exists)
        XCTAssertGreaterThanOrEqual(importAction.frame.height, 44)
        importAction.tap()
        let fixture = app.buttons["synthetic-contact-with-photo-selection"]
        XCTAssertTrue(fixture.waitForExistence(timeout: 5))
        fixture.tap()
        let action = app.buttons["Import and Save without photo"]
        for _ in 0..<14 where !action.isHittable { app.swipeUp() }
        XCTAssertTrue(action.isHittable)
        XCTAssertGreaterThanOrEqual(action.frame.height, 44)
        capture("Save without photo - largest text")
        action.tap()
        XCTAssertTrue(app.navigationBars["Synthetic No Birthday"].waitForExistence(timeout: 10))
    }

    @MainActor func testEditorSectionSpacingWithFootersAtBothTextSizes() {
        continueAfterFailure = false
        let app = XCUIApplication()
        defer { app.terminate() }
        for large in [false, true] {
            app.launchArguments = ["--kin-preview", "index-alignment", "-UIPreferredContentSizeCategoryName",
                                   large ? "UICTContentSizeCategoryAccessibilityXXXL" : "UICTContentSizeCategoryL"]
            app.launch()
            // Open the same real child editor via All people. This test
            // checks editor section spacing, not the index/profile row layout.
            let mainMenu = app.buttons["people-menu"]
            XCTAssertTrue(mainMenu.waitForExistence(timeout: 10))
            mainMenu.tap()
            let allPeople = app.buttons["All People"]
            XCTAssertTrue(allPeople.isHittable)
            allPeople.tap()
            let child = app.staticTexts["Synthetic Avery"]
            for _ in 0..<10 where !child.isHittable { app.swipeUp() }
            XCTAssertTrue(child.isHittable)
            child.tap()
            let detail = app.navigationBars["Synthetic Avery"]
            XCTAssertTrue(detail.waitForExistence(timeout: 5))
            detail.buttons["Edit"].tap()
            let editor = app.navigationBars["Edit person"]
            XCTAssertTrue(editor.waitForExistence(timeout: 5))
            let photo = app.staticTexts["Photo"]
            let allergies = app.staticTexts["Allergies"]
            for _ in 0..<18 where !allergies.isHittable { app.swipeUp() }
            XCTAssertTrue(allergies.isHittable)
            XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "person-allergies-input").firstMatch.isHittable)
            if photo.isHittable { XCTAssertLessThan(photo.frame.minY, allergies.frame.minY) }
            capture(large ? "Editor spacing - largest" : "Editor spacing - standard")
            editor.buttons["Cancel"].tap()
            XCTAssertTrue(detail.waitForExistence(timeout: 5))
            app.terminate()
        }
    }

    @MainActor private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
