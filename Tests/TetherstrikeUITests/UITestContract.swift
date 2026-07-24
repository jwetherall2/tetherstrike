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
        defer { if app.state != .notRunning { terminateAndWait(app) } }
        app.launch()
        app.activate()
        let startButton = awaitKnownStartButton(in: app)
        XCTAssertNotNil(startButton)
        if let startButton, startButton.identifier != "title-menu-scores" {
            startButton.click()
        }
        attach(app, name: "disclaimer-1440x900")
        let newCampaign = awaitKnownCampaignButton(in: app)
        XCTAssertNotNil(newCampaign)
        let scores = app.buttons["title-menu-scores"]
        XCTAssertTrue(newCampaign?.waitForExistence(timeout: 10) == true)
        XCTAssertTrue(scores.waitForExistence(timeout: 10))
        let campaignMenuButton = newCampaign ?? app.buttons["title-menu-new-campaign"]
        campaignMenuButton.hover()
        XCTAssertTrue(waitForSelection(campaignMenuButton))
        attach(app, name: "title-1440x900")
        scores.hover()
        XCTAssertTrue(waitForSelection(scores))
        app.typeKey(.upArrow, modifierFlags: [])
        XCTAssertTrue(waitForSelection(campaignMenuButton))
        app.typeKey(.return, modifierFlags: [])
        let rookie = app.buttons["difficulty-rookie"]
        XCTAssertTrue(rookie.waitForExistence(timeout: 10))
        rookie.click()
        XCTAssertTrue(app.buttons["Begin"].waitForExistence(timeout: 10))
        attach(app, name: "briefing-frontier")
        app.buttons["Begin"].click()
        XCTAssertTrue(staticText(in: app, containing: "MOVE").waitForExistence(timeout: 10))
        XCTAssertTrue(hudText(in: app, containing: "SHIELD  100").waitForExistence(timeout: 10))
        let tutorialRoute = element(in: app, identifier: "tutorial-input-route")
        let tutorialCommand = element(in: app, identifier: "tutorial-command")
        XCTAssertTrue(tutorialRoute.waitForExistence(timeout: 10))
        XCTAssertTrue(tutorialCommand.waitForExistence(timeout: 10))
        XCTAssertEqual(accessibleText(tutorialRoute), "KEYBOARD")
        XCTAssertEqual(accessibleText(tutorialCommand), "A / D  •  ← / →")
        attach(app, name: "hud-tutorial")
        app.typeKey(.rightArrow, modifierFlags: [])
        XCTAssertTrue(staticText(in: app, containing: "FIRE").waitForExistence(timeout: 10))
        XCTAssertEqual(accessibleText(tutorialRoute), "KEYBOARD")
        XCTAssertEqual(accessibleText(tutorialCommand), "SPACE")
        let arenaInput = app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.78, dy: 0.78))
        arenaInput.press(forDuration: 0.5)
        let tetherPrompt = staticText(in: app, containing: "DEPLOY TETHER")
        XCTAssertTrue(tetherPrompt.waitForExistence(timeout: 10))
        XCTAssertEqual(accessibleText(tutorialRoute), "POINTER + KEYS")
        XCTAssertEqual(accessibleText(tutorialCommand), "RIGHT CLICK  •  SHIFT")
        attach(app, name: "hud-mouse-move-and-fire")
        arenaInput.rightClick()
        XCTAssertTrue(tetherPrompt.waitForNonExistence(timeout: 10))
        attach(app, name: "hud-mouse-tether")
        XCTAssertTrue(hudText(in: app, containing: "MISSILES  3").waitForExistence(timeout: 10))
        XCTAssertTrue(typeGameplayKey("x", expecting: hudText(in: app, containing: "MISSILES  2"), in: app))
        XCTAssertTrue(typeGameplayKey("c", expecting: hudText(in: app, containing: "BOMBS  1"), in: app))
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
        XCTAssertEqual(app.popUpButtons["gamepad-primary-moveLeft"].value as? String, "Left Stick ←")
        XCTAssertEqual(app.popUpButtons["gamepad-alternate-moveLeft"].value as? String, "D-Pad ←")
        XCTAssertEqual(app.popUpButtons["gamepad-primary-moveRight"].value as? String, "Left Stick →")
        XCTAssertEqual(app.popUpButtons["gamepad-alternate-moveRight"].value as? String, "D-Pad →")
        highContrast.click()
        app.checkBoxes["Reduced flashing"].click()
        attach(app, name: "settings-accessibility")
        terminateAndWait(app)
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
            if app.state != .notRunning { terminateAndWait(app) }
            app.launch()
            app.activate()
            XCTAssertTrue(app.staticTexts["SECTOR BRIEFING"].waitForExistence(timeout: 20))
            XCTAssertTrue(app.staticTexts[title].exists)
            attach(app, name: "fixture-\(fixture)")
            terminateAndWait(app)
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
            terminateAndWait(app)
        }
    }

    @MainActor
    func testFullscreenRetinaTransitionSnapshot() throws {
        try requireNativeUITestTarget()
        continueAfterFailure = false
        let app = try application(saveName: "fullscreen")
        defer { if app.state != .notRunning { terminateAndWait(app) } }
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
        app.typeKey("f", modifierFlags: [.command, .control])
        XCTAssertTrue(waitForWindowedFrame(window, near: windowedFrame))
        terminateAndWait(app)
    }

    @MainActor
    func testNativeSaveRecoveryMigrationAndReadOnlyWarnings() throws {
        try requireNativeUITestTarget()
        continueAfterFailure = false
        let manager = FileManager.default
        var temporaryDirectories: [URL] = []
        var launchedApplications: [XCUIApplication] = []
        defer {
            for application in launchedApplications.reversed() where application.state != .notRunning {
                application.terminate()
            }
            for directory in temporaryDirectories {
                try? manager.setAttributes([.posixPermissions: 0o700], ofItemAtPath: directory.path)
                try? manager.removeItem(at: directory)
            }
        }

        let recoveryDirectory = temporarySaveDirectory(named: "backup-recovery")
        temporaryDirectories.append(recoveryDirectory)
        try manager.createDirectory(at: recoveryDirectory, withIntermediateDirectories: true)
        var backupSave = SaveData()
        backupSave.campaigns[.pilot] = CampaignSlot(
            checkpoint: .init(nextWave: 6, campaignSeed: 0xBAC0, bankedScore: 9_000, inventory: .init(missiles: 4, bombs: 3), weaponTier: .twin)
        )
        try Data("not-json".utf8).write(to: recoveryDirectory.appendingPathComponent("save.json"))
        try encodedSave(backupSave).write(to: recoveryDirectory.appendingPathComponent("save.backup.json"))
        let recoveryApp = try application(saveName: "backup-recovery", saveDirectory: recoveryDirectory)
        launchedApplications.append(recoveryApp)
        recoveryApp.launch()
        recoveryApp.activate()
        XCTAssertTrue(recoveryApp.staticTexts["Save Notice"].waitForExistence(timeout: 20))
        XCTAssertTrue(manager.fileExists(atPath: recoveryDirectory.appendingPathComponent("save.corrupt.json").path))
        XCTAssertEqual(
            try Data(contentsOf: recoveryDirectory.appendingPathComponent("save.json")),
            try Data(contentsOf: recoveryDirectory.appendingPathComponent("save.backup.json"))
        )
        attach(recoveryApp, name: "save-backup-recovery-notice")
        terminateAndWait(recoveryApp)

        let semanticDirectory = temporarySaveDirectory(named: "semantic-recovery")
        temporaryDirectories.append(semanticDirectory)
        try manager.createDirectory(at: semanticDirectory, withIntermediateDirectories: true)
        let invalidProgress = SaveData(campaigns: [
            .pilot: CampaignSlot(checkpoint: .init(nextWave: 100, campaignSeed: 0xBAD)),
        ])
        try encodedSave(invalidProgress).write(to: semanticDirectory.appendingPathComponent("save.json"))
        try encodedSave(backupSave).write(to: semanticDirectory.appendingPathComponent("save.backup.json"))
        let semanticApp = try application(saveName: "semantic-recovery", saveDirectory: semanticDirectory)
        launchedApplications.append(semanticApp)
        semanticApp.launch()
        semanticApp.activate()
        XCTAssertTrue(semanticApp.staticTexts["Save Notice"].waitForExistence(timeout: 20))
        XCTAssertTrue(manager.fileExists(atPath: semanticDirectory.appendingPathComponent("save.corrupt.json").path))
        XCTAssertEqual(
            try Data(contentsOf: semanticDirectory.appendingPathComponent("save.json")),
            try Data(contentsOf: semanticDirectory.appendingPathComponent("save.backup.json"))
        )
        attach(semanticApp, name: "save-semantic-recovery-notice")
        terminateAndWait(semanticApp)

        let interruptedDirectory = temporarySaveDirectory(named: "interrupted-write")
        temporaryDirectories.append(interruptedDirectory)
        try manager.createDirectory(at: interruptedDirectory, withIntermediateDirectories: true)
        let pendingURL = interruptedDirectory.appendingPathComponent("save.pending.json")
        try encodedSave(backupSave).write(to: pendingURL)
        let interruptedApp = try application(saveName: "interrupted-write", saveDirectory: interruptedDirectory)
        launchedApplications.append(interruptedApp)
        interruptedApp.launch()
        interruptedApp.activate()
        XCTAssertTrue(interruptedApp.staticTexts["Save Notice"].waitForExistence(timeout: 20))
        let interruptedPrimary = interruptedDirectory.appendingPathComponent("save.json")
        let interruptedBackup = interruptedDirectory.appendingPathComponent("save.backup.json")
        XCTAssertEqual(try Data(contentsOf: interruptedPrimary), try Data(contentsOf: interruptedBackup))
        XCTAssertFalse(manager.fileExists(atPath: pendingURL.path))
        attach(interruptedApp, name: "save-interrupted-write-recovery-notice")
        terminateAndWait(interruptedApp)

        let malformedDirectory = temporarySaveDirectory(named: "malformed-primary")
        temporaryDirectories.append(malformedDirectory)
        try manager.createDirectory(at: malformedDirectory, withIntermediateDirectories: true)
        let malformedBytes = Data("{".utf8)
        try malformedBytes.write(to: malformedDirectory.appendingPathComponent("save.json"))
        let malformedApp = try application(saveName: "malformed-primary", saveDirectory: malformedDirectory)
        launchedApplications.append(malformedApp)
        malformedApp.launch()
        malformedApp.activate()
        XCTAssertTrue(malformedApp.staticTexts["Save Notice"].waitForExistence(timeout: 20))
        XCTAssertEqual(try Data(contentsOf: malformedDirectory.appendingPathComponent("save.json")), malformedBytes)
        attach(malformedApp, name: "save-malformed-primary-notice")
        terminateAndWait(malformedApp)

        let migrationDirectory = temporarySaveDirectory(named: "migration")
        temporaryDirectories.append(migrationDirectory)
        try manager.createDirectory(at: migrationDirectory, withIntermediateDirectories: true)
        var legacy = SaveData(schemaVersion: 1)
        legacy.campaigns[.pilot] = CampaignSlot(checkpoint: .init(nextWave: 6, campaignSeed: 0x1E6A_C7))
        try encodedSave(legacy).write(to: migrationDirectory.appendingPathComponent("save.json"))
        let migrationApp = try application(saveName: "migration", saveDirectory: migrationDirectory)
        launchedApplications.append(migrationApp)
        migrationApp.launch()
        migrationApp.activate()
        XCTAssertTrue(migrationApp.buttons["Continue"].waitForExistence(timeout: 20))
        migrationApp.buttons["Continue"].click()
        XCTAssertTrue(migrationApp.buttons["title-menu-new-campaign"].waitForExistence(timeout: 10))
        migrationApp.buttons["title-menu-new-campaign"].click()
        migrationApp.buttons["difficulty-rookie"].click()
        XCTAssertTrue(migrationApp.buttons["Begin"].waitForExistence(timeout: 10))
        terminateAndWait(migrationApp)
        let migratedObject = try JSONSerialization.jsonObject(with: Data(contentsOf: migrationDirectory.appendingPathComponent("save.json"))) as? [String: Any]
        XCTAssertEqual(migratedObject?["schemaVersion"] as? Int, SaveData.currentSchemaVersion)

        let readOnlyDirectory = temporarySaveDirectory(named: "read-only")
        temporaryDirectories.append(readOnlyDirectory)
        try manager.createDirectory(at: readOnlyDirectory, withIntermediateDirectories: true)
        let readOnlySeed = try encodedSave(SaveData())
        try readOnlySeed.write(to: readOnlyDirectory.appendingPathComponent("save.json"))
        try manager.setAttributes([.posixPermissions: 0o500], ofItemAtPath: readOnlyDirectory.path)
        let readOnlyApp = try application(saveName: "read-only", saveDirectory: readOnlyDirectory)
        launchedApplications.append(readOnlyApp)
        readOnlyApp.launch()
        readOnlyApp.activate()
        XCTAssertTrue(readOnlyApp.buttons["Continue"].waitForExistence(timeout: 20))
        readOnlyApp.buttons["Continue"].click()
        readOnlyApp.buttons["title-menu-new-campaign"].click()
        readOnlyApp.buttons["difficulty-rookie"].click()
        XCTAssertTrue(readOnlyApp.staticTexts["Save Notice"].waitForExistence(timeout: 10))
        XCTAssertEqual(try Data(contentsOf: readOnlyDirectory.appendingPathComponent("save.json")), readOnlySeed)
        attach(readOnlyApp, name: "save-read-only-warning")
        try manager.setAttributes([.posixPermissions: 0o700], ofItemAtPath: readOnlyDirectory.path)
        terminateAndWait(readOnlyApp)
    }

    @MainActor
    private func application(saveName: String, saveDirectory: URL? = nil) throws -> XCUIApplication {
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
        let directory = saveDirectory ?? temporarySaveDirectory(named: saveName)
        app.launchEnvironment["TETHERSTRIKE_SAVE_DIRECTORY"] = directory.path
        app.launchEnvironment["TETHERSTRIKE_SETTINGS_SUITE"] = "game.tetherstrike.uitest.\(saveName).\(UUID().uuidString)"
        return app
    }

    private func temporarySaveDirectory(named name: String) -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("TetherstrikeUI-\(name)-\(UUID().uuidString)", isDirectory: true)
    }

    private func encodedSave(_ save: SaveData) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(save)
    }

    @MainActor
    private func terminateAndWait(_ app: XCUIApplication) {
        app.terminate()
        _ = app.wait(for: .notRunning, timeout: 10)
    }

    @MainActor
    private func typeGameplayKey(_ key: String, expecting expected: XCUIElement, in app: XCUIApplication) -> Bool {
        app.activate()
        resumeAfterExternalFocusLossIfNeeded(in: app)
        app.typeKey(key, modifierFlags: [])
        if expected.waitForExistence(timeout: 3) { return true }
        guard app.staticTexts["PAUSED"].exists else { return false }
        resumeAfterExternalFocusLossIfNeeded(in: app)
        app.typeKey(key, modifierFlags: [])
        return expected.waitForExistence(timeout: 10)
    }

    @MainActor
    private func resumeAfterExternalFocusLossIfNeeded(in app: XCUIApplication) {
        guard app.staticTexts["PAUSED"].exists else { return }
        let resume = app.buttons["Resume"]
        if resume.waitForExistence(timeout: 2) { resume.click() }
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
    private func awaitKnownStartButton(in app: XCUIApplication, timeout: TimeInterval = 20) -> XCUIElement? {
        let overlayReturnToTitle = app.buttons
            .matching(identifier: "game-overlay-card")
            .matching(NSPredicate(format: "label CONTAINS[c] 'return to title'"))
            .firstMatch
        let overlayButtons = app.descendants(matching: .button).matching(identifier: "game-overlay-card")
        let candidateIdentifiers = [
            "Continue",
            "title-menu-continue",
            "title-menu-new-campaign",
            "title-menu-scores",
            "title-menu-load-game",
            "title-menu-load-campaign",
            "title-menu-start",
        ]
        let end = Date().addingTimeInterval(timeout)
        while Date() < end {
            if overlayReturnToTitle.exists { return overlayReturnToTitle }
            for identifier in candidateIdentifiers {
                let candidate = app.buttons[identifier]
                if candidate.exists { return candidate }
            }
            let labelFallback = app.buttons.matching(
                NSPredicate(format: "label CONTAINS[c] 'continue campaign' OR label CONTAINS[c] 'continue' OR label CONTAINS[c] 'campaign' OR label CONTAINS[c] 'new game' OR label CONTAINS[c] 'start'")
            ).firstMatch
            if labelFallback.exists { return labelFallback }
            let overlayLabel = overlayButtons
                .matching(NSPredicate(format: "label CONTAINS[c] 'resume' OR label CONTAINS[c] 'settings' OR label CONTAINS[c] 'return to title'"))
                .firstMatch
            if overlayLabel.exists { return overlayLabel }
            Thread.sleep(forTimeInterval: 0.2)
        }
        let visibleButtons = app.descendants(matching: .button).allElementsBoundByIndex.map {
            let identifier = $0.identifier
            let label = $0.label
            return identifier.isEmpty ? label : "\(identifier):\(label)"
        }
        print("First-launch start screen buttons:\n\(visibleButtons.joined(separator: ", "))")
        return nil
    }

    @MainActor
    private func staticText(in app: XCUIApplication, containing text: String) -> XCUIElement {
        app.descendants(matching: .staticText).matching(NSPredicate(format: "label CONTAINS[c] %@", text)).firstMatch
    }

    @MainActor
    private func awaitKnownCampaignButton(in app: XCUIApplication, timeout: TimeInterval = 10) -> XCUIElement? {
        let candidateIdentifiers = [
            "title-menu-new-campaign",
            "title-menu-start",
            "title-menu-load-campaign",
            "title-menu-load-game",
        ]
        let end = Date().addingTimeInterval(timeout)
        while Date() < end {
            for identifier in candidateIdentifiers {
                let candidate = app.buttons[identifier]
                if candidate.waitForExistence(timeout: 0.2) { return candidate }
            }
            let labelFallback = app.buttons.matching(
                NSPredicate(format: "label CONTAINS[c] 'campaign' OR label CONTAINS[c] 'new'")
            ).firstMatch
            if labelFallback.waitForExistence(timeout: 0.2) { return labelFallback }
            Thread.sleep(forTimeInterval: 0.2)
        }
        return nil
    }

    @MainActor
    private func element(in app: XCUIApplication, identifier: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    @MainActor
    private func accessibleText(_ element: XCUIElement) -> String {
        (element.value as? String).flatMap { $0.isEmpty ? nil : $0 } ?? element.label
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
