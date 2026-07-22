import XCTest
@testable import TetherstrikeCore

final class UITestContract: XCTestCase {
    func testMinimumCanvasContract() {
        XCTAssertEqual(Arena.canvasWidth, 1_440)
        XCTAssertEqual(Arena.canvasHeight, 900)
    }

    func testFirstLaunchTitleBriefingGameplayPauseAndSettingsSnapshots() throws {
        guard ProcessInfo.processInfo.environment["TETHERSTRIKE_RUN_UI_TESTS"] == "1" else {
            throw XCTSkip("Set TETHERSTRIKE_RUN_UI_TESTS=1 in the full-Xcode UI-test scheme")
        }
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()
        XCTAssertTrue(app.staticTexts["Before Launch"].waitForExistence(timeout: 8))
        attach(app, name: "disclaimer-1440x900")
        app.buttons["Continue"].click()
        XCTAssertTrue(app.staticTexts["TETHERSTRIKE"].waitForExistence(timeout: 3))
        attach(app, name: "title-1440x900")
        app.buttons["New Campaign"].click()
        app.buttons["Rookie"].click()
        XCTAssertTrue(app.staticTexts["Frontier Alarm"].waitForExistence(timeout: 3))
        attach(app, name: "briefing-frontier")
        app.buttons["Begin"].click()
        XCTAssertTrue(app.staticTexts["MOVE"].waitForExistence(timeout: 3))
        attach(app, name: "hud-tutorial")
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(app.staticTexts["PAUSED"].waitForExistence(timeout: 3))
        attach(app, name: "pause-overlay")
        app.buttons["Settings"].click()
        XCTAssertTrue(app.staticTexts["Settings"].waitForExistence(timeout: 3))
        app.switches["High-contrast projectiles"].click()
        app.switches["Reduced flashing"].click()
        attach(app, name: "settings-accessibility")
    }

    func testCheckpointAndEndingLaunchFixtures() throws {
        guard ProcessInfo.processInfo.environment["TETHERSTRIKE_RUN_UI_TESTS"] == "1" else {
            throw XCTSkip("Set TETHERSTRIKE_RUN_UI_TESTS=1 in the full-Xcode UI-test scheme")
        }
        for fixture in ["checkpoint", "pause", "ending"] {
            let app = XCUIApplication()
            app.launchEnvironment["TETHERSTRIKE_UI_FIXTURE"] = fixture
            app.launch()
            XCTAssertTrue(app.windows.firstMatch.waitForExistence(timeout: 8))
            attach(app, name: "fixture-\(fixture)")
            app.terminate()
        }
    }

    private func attach(_ app: XCUIApplication, name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
