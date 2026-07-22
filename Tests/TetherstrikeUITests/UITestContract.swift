import XCTest
@testable import TetherstrikeCore

final class UITestContract: XCTestCase {
    func testMinimumCanvasContract() {
        XCTAssertEqual(Arena.canvasWidth, 1_440)
        XCTAssertEqual(Arena.canvasHeight, 900)
    }

    @MainActor
    func testFirstLaunchTitleBriefingGameplayPauseAndSettingsSnapshots() throws {
        try requireNativeUITestTarget()
        continueAfterFailure = false
        let app = try application(saveName: "first-launch")
        app.launch()
        app.activate()
        let continueButton = app.buttons["Continue"]
        XCTAssertTrue(continueButton.waitForExistence(timeout: 20))
        attach(app, name: "disclaimer-1440x900")
        continueButton.click()
        let newCampaign = app.buttons["title-menu-new-campaign"]
        let scores = app.buttons["title-menu-scores"]
        XCTAssertTrue(newCampaign.waitForExistence(timeout: 10))
        XCTAssertTrue(scores.waitForExistence(timeout: 10))
        XCTAssertTrue(waitForSelection(newCampaign))
        attach(app, name: "title-1440x900")
        scores.hover()
        XCTAssertTrue(waitForSelection(scores))
        app.typeKey(.upArrow, modifierFlags: [])
        XCTAssertTrue(waitForSelection(newCampaign))
        app.typeKey(.return, modifierFlags: [])
        let rookie = app.buttons["difficulty-rookie"]
        XCTAssertTrue(rookie.waitForExistence(timeout: 10))
        rookie.click()
        XCTAssertTrue(app.buttons["Begin"].waitForExistence(timeout: 10))
        attach(app, name: "briefing-frontier")
        app.buttons["Begin"].click()
        XCTAssertTrue(app.staticTexts["MOVE"].waitForExistence(timeout: 10))
        attach(app, name: "hud-tutorial")
        app.typeKey(.rightArrow, modifierFlags: [])
        XCTAssertTrue(app.staticTexts["FIRE"].waitForExistence(timeout: 10))
        let arenaInput = app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.78, dy: 0.78))
        arenaInput.press(forDuration: 0.5)
        let tetherPrompt = app.staticTexts["DEPLOY TETHER"]
        XCTAssertTrue(tetherPrompt.waitForExistence(timeout: 10))
        attach(app, name: "hud-mouse-move-and-fire")
        arenaInput.rightClick()
        XCTAssertTrue(tetherPrompt.waitForNonExistence(timeout: 10))
        attach(app, name: "hud-mouse-tether")
        XCTAssertTrue(hudText(in: app, containing: "MISSILES  3").waitForExistence(timeout: 10))
        app.typeKey("x", modifierFlags: [])
        XCTAssertTrue(hudText(in: app, containing: "MISSILES  2").waitForExistence(timeout: 10))
        app.typeKey("c", modifierFlags: [])
        XCTAssertTrue(hudText(in: app, containing: "BOMBS  1").waitForExistence(timeout: 10))
        attach(app, name: "hud-keyboard-ordnance")

        XCUIApplication(bundleIdentifier: "com.apple.finder").activate()
        app.activate()
        XCTAssertTrue(app.staticTexts["PAUSED"].waitForExistence(timeout: 10))
        attach(app, name: "focus-loss-pause")
        app.buttons["Resume"].click()
        XCTAssertTrue(app.staticTexts["PAUSED"].waitForNonExistence(timeout: 10))

        app.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(app.staticTexts["PAUSED"].waitForExistence(timeout: 10))
        attach(app, name: "pause-overlay")
        app.buttons["Settings"].click()
        let highContrast = app.checkBoxes["High-contrast projectiles"]
        XCTAssertTrue(highContrast.waitForExistence(timeout: 10))
        XCTAssertTrue(app.checkBoxes["Fullscreen"].exists)
        XCTAssertGreaterThanOrEqual(app.staticTexts.matching(identifier: "Move left").count, 2)
        XCTAssertGreaterThanOrEqual(app.staticTexts.matching(identifier: "Move right").count, 2)
        highContrast.click()
        app.checkBoxes["Reduced flashing"].click()
        attach(app, name: "settings-accessibility")
    }

    @MainActor
    func testCheckpointAndEndingLaunchFixtures() throws {
        try requireNativeUITestTarget()
        let briefingFixtures = [
            ("briefing-frontier-alarm", "Frontier Alarm"),
            ("briefing-shattered-relay", "Shattered Relay"),
            ("briefing-umbra-gate", "Umbra Gate"),
            ("briefing-enemy-interior", "Enemy Interior"),
            ("briefing-furnace-reach", "Furnace Reach"),
            ("briefing-last-vector", "Last Vector"),
        ]
        for (fixture, title) in briefingFixtures {
            let app = try application(saveName: fixture)
            app.launchEnvironment["TETHERSTRIKE_UI_FIXTURE"] = fixture
            app.launch()
            app.activate()
            XCTAssertTrue(app.staticTexts["SECTOR BRIEFING"].waitForExistence(timeout: 20))
            XCTAssertTrue(app.staticTexts[title].exists)
            attach(app, name: "fixture-\(fixture)")
            app.terminate()
        }
        for fixture in ["checkpoint", "pause", "controller-disconnected", "ending", "scores-unlocked"] {
            let app = try application(saveName: fixture)
            app.launchEnvironment["TETHERSTRIKE_UI_FIXTURE"] = fixture
            app.launch()
            app.activate()
            XCTAssertTrue(app.windows.firstMatch.waitForExistence(timeout: 20))
            if fixture == "checkpoint" {
                let simulationTick = app.staticTexts["simulation-tick"]
                XCTAssertTrue(simulationTick.waitForExistence(timeout: 10))
                let initialTick = simulationTick.label
                Thread.sleep(forTimeInterval: 1)
                XCTAssertEqual(simulationTick.label, initialTick, "checkpoint overlay allowed simulation advancement")
            } else if fixture == "scores-unlocked" {
                XCTAssertTrue(app.staticTexts["Ending Card Unlocked"].waitForExistence(timeout: 10))
            } else if fixture == "controller-disconnected" {
                XCTAssertTrue(app.staticTexts["CONTROLLER DISCONNECTED"].waitForExistence(timeout: 10))
                XCTAssertFalse(app.staticTexts["PAUSED"].exists)
            }
            attach(app, name: "fixture-\(fixture)")
            app.terminate()
        }
    }

    @MainActor
    func testFullscreenRetinaTransitionSnapshot() throws {
        try requireNativeUITestTarget()
        continueAfterFailure = false
        let app = try application(saveName: "fullscreen")
        app.launchEnvironment["TETHERSTRIKE_UI_FIXTURE"] = "pause"
        app.launch()
        app.activate()
        let window = app.windows.firstMatch
        XCTAssertTrue(window.waitForExistence(timeout: 20))
        XCTAssertTrue(app.staticTexts["PAUSED"].waitForExistence(timeout: 10))
        app.buttons["Settings"].click()
        let fullscreen = app.checkBoxes["Fullscreen"]
        XCTAssertTrue(fullscreen.waitForExistence(timeout: 10))
        let windowedFrame = window.frame
        fullscreen.click()
        XCTAssertTrue(waitForFrameExpansion(window, beyond: windowedFrame))
        attach(app, name: "fullscreen-retina")
        fullscreen.click()
        XCTAssertTrue(waitForWindowedFrame(window, near: windowedFrame))
        app.terminate()
    }

    @MainActor
    private func application(saveName: String) throws -> XCUIApplication {
        let app: XCUIApplication
#if TETHERSTRIKE_XCODE_UI_TESTS
        let productsDirectory = Bundle(for: UITestContract.self).bundleURL
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        app = XCUIApplication(url: productsDirectory.appendingPathComponent("Tetherstrike.app", isDirectory: true))
#else
        if let path = ProcessInfo.processInfo.environment["TETHERSTRIKE_UI_TEST_APP_PATH"] {
            app = XCUIApplication(url: URL(fileURLWithPath: path, isDirectory: true))
        } else {
            app = XCUIApplication()
        }
#endif
        app.launchArguments += [
            "-ApplePersistenceIgnoreState", "YES",
            "-NSQuitAlwaysKeepsWindows", "NO",
            "-fullscreen", "NO",
            "-highContrastProjectiles", "NO",
            "-reducedFlashing", "NO",
        ]
        let sandboxName = "TetherstrikeUI-\(saveName)-\(UUID().uuidString)"
        app.launchEnvironment["TETHERSTRIKE_SAVE_DIRECTORY"] = FileManager.default.temporaryDirectory.appendingPathComponent(sandboxName, isDirectory: true).path
        return app
    }

    private func requireNativeUITestTarget() throws {
#if !TETHERSTRIKE_XCODE_UI_TESTS
        throw XCTSkip("Run interaction journeys from the full-Xcode Tetherstrike UI-test target")
#endif
    }

    @MainActor
    private func attach(_ app: XCUIApplication, name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    @MainActor
    private func hudText(in app: XCUIApplication, containing text: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }

    @MainActor
    private func waitForSelection(_ element: XCUIElement, timeout: TimeInterval = 5) -> Bool {
        let expectation = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", "Selected"), object: element)
        return XCTWaiter.wait(for: [expectation], timeout: timeout) == .completed
    }

    @MainActor
    private func waitForFrameExpansion(_ window: XCUIElement, beyond frame: CGRect, timeout: TimeInterval = 10) -> Bool {
        let expectation = XCTNSPredicateExpectation(predicate: NSPredicate { object, _ in
            guard let element = object as? XCUIElement else { return false }
            return element.frame.width > frame.width + 80 || element.frame.height > frame.height + 80
        }, object: window)
        return XCTWaiter.wait(for: [expectation], timeout: timeout) == .completed
    }

    @MainActor
    private func waitForWindowedFrame(_ window: XCUIElement, near frame: CGRect, timeout: TimeInterval = 10) -> Bool {
        let expectation = XCTNSPredicateExpectation(predicate: NSPredicate { object, _ in
            guard let element = object as? XCUIElement else { return false }
            return abs(element.frame.width - frame.width) < 40 && abs(element.frame.height - frame.height) < 40
        }, object: window)
        return XCTWaiter.wait(for: [expectation], timeout: timeout) == .completed
    }
}
