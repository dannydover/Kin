import XCTest

final class DesignGalleryUITests: XCTestCase {
    @MainActor func testRealComponentsAtStandardAndLargestText() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--kin-design-gallery"]
        app.launch()
        defer { app.terminate() }

        let gallery = app.navigationBars["Kin design gallery"]
        XCTAssertTrue(gallery.waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["Add person"].exists)
        XCTAssertTrue(app.buttons["Review contact"].isEnabled)
        XCTAssertTrue(app.buttons["Find existing contacts"].isEnabled)
        XCTAssertFalse(app.buttons["Review a new contact"].isEnabled)
        checkSheet(in: app)
        for _ in 0..<4 { app.swipeDown() }
        app.switches["Largest accessibility text"].tap()
        #if targetEnvironment(simulator)
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "Design gallery largest text"
        screenshot.lifetime = .keepAlways
        add(screenshot)
        #endif
        checkSheet(in: app)
        XCTAssertTrue(gallery.exists)
        let picker = app.buttons["child-order"]
        for _ in 0..<8 where !picker.isHittable { app.swipeUp() }
        XCTAssertTrue(picker.isHittable)
        XCTAssertTrue(picker.label.contains("Child order for Katie"))
        picker.tap()
        XCTAssertTrue(app.buttons["Automatic - Second"].waitForExistence(timeout: 5))
        app.buttons["First"].tap()
        XCTAssertTrue(picker.waitForExistence(timeout: 5))
    }

    @MainActor private func checkSheet(in app: XCUIApplication) {
        let preview = app.buttons["Preview sheet toolbar"]
        for _ in 0..<8 where !preview.isHittable { app.swipeUp() }
        XCTAssertTrue(preview.isHittable)
        preview.tap()
        let sheet = app.navigationBars["Sample editor"]
        XCTAssertTrue(sheet.waitForExistence(timeout: 5))
        XCTAssertTrue(sheet.buttons["Save"].isHittable)
        XCTAssertTrue(sheet.buttons["Cancel"].isHittable)
        sheet.buttons["Cancel"].tap()
        XCTAssertTrue(app.navigationBars["Kin design gallery"].waitForExistence(timeout: 5))
    }
}
