import AppKit
import SwiftUI
import XCTest
import TetherstrikeAppSupport
import TetherstrikeCore
@testable import TetherstrikeApp

final class JourneyPresentationTests: XCTestCase {
    func testReducedFlashScreenTransitionIsShorterAndBounded() {
        let normal = InterfaceMotion.screenTransitionDuration(reducedFlashing: false)
        let reduced = InterfaceMotion.screenTransitionDuration(reducedFlashing: true)
        XCTAssertEqual(normal, 0.28)
        XCTAssertEqual(reduced, 0.12)
        XCTAssertLessThan(reduced, normal)
        XCTAssertLessThanOrEqual(normal, 0.3)
    }

    func testCampaignCompletionTransitionIsDistinctAndReducedMotionSafe() {
        let generic = InterfaceMotion.screenTransitionDuration(reducedFlashing: false)
        let completion = InterfaceMotion.screenTransitionDuration(reducedFlashing: false, campaignCompleted: true)
        let reduced = InterfaceMotion.screenTransitionDuration(reducedFlashing: true, campaignCompleted: true)
        XCTAssertEqual(completion, 0.42)
        XCTAssertGreaterThan(completion, generic)
        XCTAssertEqual(reduced, 0.14)
        XCTAssertLessThan(reduced, completion)
        XCTAssertLessThanOrEqual(completion, 0.45)
        XCTAssertEqual(InterfaceMotion.screenTransitionOpacity(reducedFlashing: false, campaignCompleted: true), 0.50)
        XCTAssertEqual(InterfaceMotion.screenTransitionOpacity(reducedFlashing: true, campaignCompleted: true), 0.24)
    }

    func testAmbientSweepIsSlowAndRespectsMotionPreferences() {
        XCTAssertFalse(InterfaceMotion.usesReducedPresentation(reducedFlashing: false, systemReducedMotion: false))
        XCTAssertTrue(InterfaceMotion.usesReducedPresentation(reducedFlashing: true, systemReducedMotion: false))
        XCTAssertTrue(InterfaceMotion.usesReducedPresentation(reducedFlashing: false, systemReducedMotion: true))
        XCTAssertEqual(
            InterfaceMotion.ambientSweepDuration(reducedFlashing: false, systemReducedMotion: false),
            18
        )
        XCTAssertNil(InterfaceMotion.ambientSweepDuration(reducedFlashing: true, systemReducedMotion: false))
        XCTAssertNil(InterfaceMotion.ambientSweepDuration(reducedFlashing: false, systemReducedMotion: true))
        XCTAssertNil(InterfaceMotion.ambientSweepDuration(reducedFlashing: true, systemReducedMotion: true))
    }

    func testLaunchSafetyControlsCommunicateEveryOptionWithoutColor() {
        XCTAssertEqual(LaunchSafetyOption.allCases.map(\.label), ["FLASH", "SHAKE", "PROJECTILES"])
        XCTAssertEqual(LaunchSafetyOption.allCases.map(\.capability), ["REDUCE", "0–100%", "HIGH CONTRAST"])
        XCTAssertEqual(Set(LaunchSafetyOption.allCases.map(\.systemImage)).count, LaunchSafetyOption.allCases.count)
        XCTAssertTrue(LaunchSafetyOption.allCases.allSatisfy { !$0.systemImage.isEmpty })
    }

    @MainActor
    func testReturningTitlePrioritizesAndDescribesTheActiveCheckpoint() {
        let saveDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("tetherstrike-returning-title-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: saveDirectory) }
        let model = GameModel(store: SaveStore(directory: saveDirectory))
        model.saveData.campaigns[.pilot] = CampaignSlot(
            checkpoint: Checkpoint(nextWave: 17, campaignSeed: 0x43_4F_4E_54)
        )

        XCTAssertEqual(model.continueSummary, ContinueCampaignSummary(difficulty: .pilot, nextWave: 17))
        XCTAssertEqual(model.continueSummary?.titleValue, "PILOT / W17")
        XCTAssertEqual(TitleMenuSelectionPolicy.initialItem(canContinue: model.canContinue), .continueCampaign)
        XCTAssertEqual(TitleMenuSelectionPolicy.initialItem(canContinue: false), .newCampaign)
    }

    func testOutcomeTracesCommunicatePersistenceAndRecoveryWithoutColor() {
        XCTAssertEqual(
            OverlayOutcomeTrace.checkpoint(nextWave: 6).map(\.label),
            ["BLOCK CLEAR", "RELAY SEALED", "NODE 06 ARMED"]
        )
        XCTAssertEqual(
            OverlayOutcomeTrace.gameOver.map(\.label),
            ["VESSEL OFFLINE", "BANK PRESERVED", "RETRY READY"]
        )
        XCTAssertTrue(OverlayOutcomeTrace.checkpoint(nextWave: 84).allSatisfy { !$0.systemImage.isEmpty })
        XCTAssertTrue(OverlayOutcomeTrace.gameOver.allSatisfy { !$0.systemImage.isEmpty })
    }

    func testGameOverTelemetryReportsDiscardedExposure() {
        XCTAssertEqual(GameOverTelemetry.discardedScore(score: 147_500, bankedScore: 100_000), 47_500)
        XCTAssertEqual(GameOverTelemetry.discardedScore(score: 100_000, bankedScore: 100_000), 0)
        XCTAssertEqual(GameOverTelemetry.discardedScore(score: 90_000, bankedScore: 100_000), 0)
    }

    func testOverlayMetricRolesProvideNonColorHierarchy() {
        XCTAssertTrue(OverlayMetricRole.allCases.allSatisfy { !$0.systemImage.isEmpty })
        XCTAssertTrue(OverlayMetricRole.protected.isDecisionCritical)
        XCTAssertTrue(OverlayMetricRole.exposed.isDecisionCritical)
        XCTAssertTrue(OverlayMetricRole.route.isDecisionCritical)
        XCTAssertTrue(OverlayMetricRole.unavailable.isDecisionCritical)
        XCTAssertFalse(OverlayMetricRole.vessel.isDecisionCritical)
        XCTAssertFalse(OverlayMetricRole.loadout.isDecisionCritical)
        XCTAssertNotEqual(OverlayMetricRole.protected.systemImage, OverlayMetricRole.exposed.systemImage)
        XCTAssertNotEqual(OverlayMetricRole.ready.systemImage, OverlayMetricRole.unavailable.systemImage)
    }

    func testGameOverlayScalingPreservesMinimumAndBoundsLargeWindows() {
        XCTAssertEqual(
            GameOverlayResponsiveLayout.contentScale(for: .init(width: 960, height: 600)),
            1,
            accuracy: 0.0001
        )
        XCTAssertEqual(
            GameOverlayResponsiveLayout.contentScale(for: .init(width: 1_200, height: 750)),
            1.125,
            accuracy: 0.0001
        )
        XCTAssertEqual(
            GameOverlayResponsiveLayout.contentScale(for: .init(width: 1_440, height: 900)),
            1.25,
            accuracy: 0.0001
        )
        XCTAssertEqual(
            GameOverlayResponsiveLayout.contentScale(for: .init(width: 1_920, height: 1_200)),
            GameOverlayResponsiveLayout.maximumContentScale,
            accuracy: 0.0001
        )
        XCTAssertEqual(
            GameOverlayResponsiveLayout.contentScale(for: .init(width: 960, height: 1_200)),
            1,
            accuracy: 0.0001
        )
        XCTAssertEqual(GameOverlayResponsiveLayout.contentScale(for: .init(width: CGFloat.nan, height: 900)), 1)
    }

    func testEndingLayoutPreservesMinimumAndBoundsLargeWindows() {
        XCTAssertEqual(EndingResponsiveLayout.metrics(for: .init(width: 960, height: 600)), .minimum)
        XCTAssertEqual(
            EndingResponsiveLayout.metrics(for: .init(width: 1_200, height: 750)),
            .init(panelMaximumWidth: 1_110, heroMaximumWidth: 830, heroHeight: 240)
        )
        XCTAssertEqual(
            EndingResponsiveLayout.metrics(for: .init(width: 1_440, height: 900)),
            .init(panelMaximumWidth: 1_180, heroMaximumWidth: 900, heroHeight: 260)
        )
        XCTAssertEqual(
            EndingResponsiveLayout.metrics(for: .init(width: 1_920, height: 1_200)),
            .init(panelMaximumWidth: 1_180, heroMaximumWidth: 900, heroHeight: 260)
        )
        XCTAssertEqual(EndingResponsiveLayout.metrics(for: .init(width: 960, height: 1_200)), .minimum)
        XCTAssertEqual(EndingResponsiveLayout.metrics(for: .init(width: CGFloat.nan, height: 900)), .minimum)
    }

    func testBriefingLayoutPreservesMinimumAndBoundsLargeWindows() {
        XCTAssertEqual(BriefingResponsiveLayout.metrics(for: .init(width: 960, height: 600)), .minimum)

        let midpoint = BriefingResponsiveLayout.metrics(for: .init(width: 1_200, height: 750))
        XCTAssertEqual(midpoint.artworkWidth, 506.4, accuracy: 0.0001)
        XCTAssertEqual(midpoint.artworkHeight, 600, accuracy: 0.0001)
        XCTAssertEqual(midpoint.consoleWidth, 494.4, accuracy: 0.0001)
        XCTAssertEqual(midpoint.consoleMinimumHeight, 510, accuracy: 0.0001)
        XCTAssertEqual(midpoint.gap, 47.2, accuracy: 0.0001)
        XCTAssertEqual(midpoint.horizontalPadding, 48, accuracy: 0.0001)
        XCTAssertEqual(midpoint.verticalPadding, 40, accuracy: 0.0001)
        XCTAssertEqual(midpoint.consolePadding, 32, accuracy: 0.0001)
        XCTAssertEqual(midpoint.contentSpacing, 20, accuracy: 0.0001)
        XCTAssertEqual(midpoint.titleSize, 49.6, accuracy: 0.0001)
        XCTAssertEqual(midpoint.cornerRadius, 26, accuracy: 0.0001)

        let maximum = BriefingResponsiveLayout.metrics(for: .init(width: 1_440, height: 900))
        XCTAssertEqual(maximum.artworkWidth, 600, accuracy: 0.0001)
        XCTAssertEqual(maximum.artworkHeight, 680, accuracy: 0.0001)
        XCTAssertEqual(maximum.consoleWidth, 560, accuracy: 0.0001)
        XCTAssertEqual(maximum.consoleMinimumHeight, 560, accuracy: 0.0001)
        XCTAssertEqual(maximum.gap, 56, accuracy: 0.0001)
        XCTAssertEqual(maximum.titleSize, 56, accuracy: 0.0001)
        XCTAssertEqual(BriefingResponsiveLayout.metrics(for: .init(width: 1_920, height: 1_200)), maximum)
        XCTAssertEqual(BriefingResponsiveLayout.metrics(for: .init(width: 960, height: 1_200)), .minimum)
        XCTAssertEqual(BriefingResponsiveLayout.metrics(for: .init(width: 1_440, height: 600)), .minimum)
        XCTAssertEqual(BriefingResponsiveLayout.metrics(for: .init(width: CGFloat.nan, height: 900)), .minimum)
    }

    func testPauseRelayStatusUsesTheAuthoritativeCheckpointSchedule() {
        XCTAssertEqual(PauseRelayPresentation.status(wave: 1, score: 0, bankedScore: 0), "W06 / NO EXPOSURE")
        XCTAssertEqual(PauseRelayPresentation.status(wave: 4, score: 147_500, bankedScore: 100_000), "W06 / 2 WAVES")
        XCTAssertEqual(PauseRelayPresentation.status(wave: 5, score: 147_500, bankedScore: 100_000), "W06 / BANKS ON CLEAR")
        XCTAssertEqual(PauseRelayPresentation.status(wave: 99, score: 147_500, bankedScore: 100_000), "FINAL / SCORE PENDING")
        XCTAssertEqual(PauseRelayPresentation.status(wave: 99, score: 100_000, bankedScore: 100_000), "FINAL / SECURED")
        XCTAssertEqual(Checkpoint.nextDesignedStartWave(after: 49), 50)
        XCTAssertNil(Checkpoint.nextDesignedStartWave(after: 99))
    }

    func testTutorialInstructionsFollowTheActiveRouteAndCurrentBindings() {
        let defaults = InputBindings.defaults
        XCTAssertEqual(
            TutorialInstructionPresentation.prompt(step: 0, profile: .keyboard, bindings: defaults).command,
            "A / D  •  ← / →"
        )
        XCTAssertEqual(
            TutorialInstructionPresentation.prompt(step: 0, profile: .extendedGamepad, bindings: defaults).command,
            "LEFT STICK ← / →  •  D-PAD ← / →"
        )

        var remapped = defaults
        remapped.keyboard[.fire] = .z
        remapped.keyboardAlternates[.fire] = .returnKey
        remapped.keyboard[.claw] = .v
        remapped.keyboardAlternates[.claw] = nil
        remapped.gamepad[.fire] = .rightShoulder
        remapped.gamepadAlternates[.fire] = .b

        let keyboardFire = TutorialInstructionPresentation.prompt(step: 1, profile: .keyboard, bindings: remapped)
        XCTAssertEqual(keyboardFire.route, "KEYBOARD")
        XCTAssertEqual(keyboardFire.command, "Z  •  RETURN")
        XCTAssertEqual(keyboardFire.detail, "Fire the primary array.")

        let pointerTether = TutorialInstructionPresentation.prompt(step: 2, profile: .mouseKeyboard, bindings: remapped)
        XCTAssertEqual(pointerTether.route, "POINTER + KEYS")
        XCTAssertEqual(pointerTether.command, "RIGHT CLICK  •  V")
        XCTAssertEqual(pointerTether.detail, "Deploy beneath rising salvage.")

        let gamepadFire = TutorialInstructionPresentation.prompt(step: 1, profile: .extendedGamepad, bindings: remapped)
        XCTAssertEqual(gamepadFire.route, "GAMEPAD")
        XCTAssertEqual(gamepadFire.command, "RIGHT SHOULDER  •  B")
        XCTAssertEqual(gamepadFire.detail, "Fire the primary array.")
    }

    @MainActor
    func testSettingsBindingValuesRemainReadableAtMinimumSize() throws {
        let saveDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("tetherstrike-settings-contrast-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: saveDirectory) }
        let model = GameModel(store: SaveStore(directory: saveDirectory))
        model.screen = .settings

        let bitmap = try renderBitmap(
            name: "settings-contrast-960x600",
            size: .init(width: 960, height: 600),
            view: RootView(model: model, interfaceMotionEnabled: false)
        )
        let primaryValue = NSRect(x: 176, y: 498, width: 54, height: 27)
        let alternateValue = NSRect(x: 332, y: 498, width: 58, height: 27)

        XCTAssertGreaterThan(readablePixelCount(in: primaryValue, bitmap: bitmap), 15, "Primary binding value lacks contrast")
        XCTAssertGreaterThan(readablePixelCount(in: alternateValue, bitmap: bitmap), 15, "Alternate binding value lacks contrast")
    }

    @MainActor
    func testLaunchOriginalityNoticeRemainsReadableAtMinimumSize() throws {
        let saveDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("tetherstrike-launch-notice-contrast-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: saveDirectory) }
        let model = GameModel(store: SaveStore(directory: saveDirectory))

        let bitmap = try renderBitmap(
            name: "launch-notice-contrast-960x600",
            size: .init(width: 960, height: 600),
            view: RootView(model: model, interfaceMotionEnabled: false)
        )
        let legalNotice = NSRect(x: 500, y: 218, width: 360, height: 36)

        XCTAssertGreaterThan(readablePixelCount(in: legalNotice, bitmap: bitmap), 120, "Originality notice lacks contrast")
    }

    @MainActor
    func testMajorJourneyScreensRenderAtMinimumSize() throws {
        let saveDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("tetherstrike-journey-snapshots-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: saveDirectory) }
        let model = GameModel(store: SaveStore(directory: saveDirectory))

        try capture(name: "disclaimer-960x600", model: model, size: .init(width: 960, height: 600))
        try capture(name: "disclaimer-1440x900", model: model, size: .init(width: 1_440, height: 900))
        model.screen = .title
        try capture(name: "title-960x600", model: model, size: .init(width: 960, height: 600))
        try capture(name: "title-1440x900", model: model, size: .init(width: 1_440, height: 900))
        model.saveData.campaigns[.pilot] = CampaignSlot(
            checkpoint: Checkpoint(
                nextWave: 17,
                campaignSeed: 0x43_4F_4E_54,
                bankedScore: 234_500,
                inventory: .init(missiles: 5, bombs: 2),
                weaponTier: .triple
            )
        )
        try capture(name: "title-continue-960x600", model: model, size: .init(width: 960, height: 600))
        try capture(name: "title-continue-1440x900", model: model, size: .init(width: 1_440, height: 900))
        model.saveData.campaigns.removeAll()
        model.screen = .newCampaign
        try capture(name: "difficulty-960x600", model: model, size: .init(width: 960, height: 600))
        try capture(name: "difficulty-1440x900", model: model, size: .init(width: 1_440, height: 900))

        model.saveData.scores[.pilot] = [
            HighScore(id: UUID(uuidString: "00000000-0000-0000-0000-000000000001")!, score: 987_650, wave: 99, completed: true, date: Date(timeIntervalSince1970: 1)),
            HighScore(id: UUID(uuidString: "00000000-0000-0000-0000-000000000002")!, score: 412_300, wave: 64, completed: false, date: Date(timeIntervalSince1970: 2)),
        ]
        model.saveData.completionFlags.insert(.pilot)
        model.screen = .scores
        try capture(name: "scores-960x600", model: model, size: .init(width: 960, height: 600))
        try capture(name: "scores-1440x900", model: model, size: .init(width: 1_440, height: 900))
        model.screen = .settings
        try capture(name: "settings-960x600", model: model, size: .init(width: 960, height: 600))
        try capture(name: "settings-1440x900", model: model, size: .init(width: 1_440, height: 900))
        model.screen = .credits
        try capture(name: "credits-960x600", model: model, size: .init(width: 960, height: 600))
        try capture(name: "credits-1440x900", model: model, size: .init(width: 1_440, height: 900))

        model.startNewCampaign(.pilot)
        model.beginBriefedWave()
        try capture(name: "tutorial-960x600", model: model, size: .init(width: 960, height: 600))
        try capture(name: "tutorial-1440x900", model: model, size: .init(width: 1_440, height: 900))
        model.input.mouseMoved(normalizedX: 0.5)
        model.overlay = .tutorial(1)
        try capture(name: "tutorial-fire-960x600", model: model, size: .init(width: 960, height: 600))
        model.overlay = .tutorial(2)
        try capture(name: "tutorial-tether-960x600", model: model, size: .init(width: 960, height: 600))
        var pauseSnapshot = try XCTUnwrap(model.currentSnapshot)
        pauseSnapshot.player.shield = 63
        pauseSnapshot.player.weaponTier = .triple
        pauseSnapshot.hud.wave = 4
        pauseSnapshot.hud.shield = 63
        pauseSnapshot.hud.weaponTier = .triple
        pauseSnapshot.hud.missiles = 4
        pauseSnapshot.hud.bombs = 1
        pauseSnapshot.hud.bankedScore = 100_000
        pauseSnapshot.hud.score = 147_500
        model.currentSnapshot = pauseSnapshot
        model.overlay = .paused
        try capture(name: "pause-960x600", model: model, size: .init(width: 960, height: 600))
        try capture(name: "pause-1440x900", model: model, size: .init(width: 1_440, height: 900))
        model.overlay = .controllerDisconnected
        try capture(name: "controller-disconnected-960x600", model: model, size: .init(width: 960, height: 600))
        try capture(name: "controller-disconnected-1440x900", model: model, size: .init(width: 1_440, height: 900))
        model.overlay = .checkpoint(.init(nextWave: 6, campaignSeed: 0xC011, bankedScore: 123_400, inventory: .init(missiles: 4, bombs: 3), weaponTier: .twin))
        try capture(name: "checkpoint-960x600", model: model, size: .init(width: 960, height: 600))
        try capture(name: "checkpoint-1440x900", model: model, size: .init(width: 1_440, height: 900))
        var destroyedSnapshot = try XCTUnwrap(model.currentSnapshot)
        destroyedSnapshot.hud.wave = 4
        destroyedSnapshot.hud.bankedScore = 100_000
        destroyedSnapshot.hud.score = 147_500
        destroyedSnapshot.hud.shield = 0
        model.currentSnapshot = destroyedSnapshot
        model.overlay = .gameOver
        try capture(name: "game-over-960x600", model: model, size: .init(width: 960, height: 600))
        try capture(name: "game-over-1440x900", model: model, size: .init(width: 1_440, height: 900))
        model.screen = .ending(.pilot, 987_650)
        model.overlay = nil
        try capture(name: "ending-960x600", model: model, size: .init(width: 960, height: 600))
        try capture(name: "ending-1440x900", model: model, size: .init(width: 1_440, height: 900))
        try capture(
            name: "ending-transition-960x600",
            size: .init(width: 960, height: 600),
            view: ZStack {
                RootView(model: model, interfaceMotionEnabled: false)
                ScreenTransitionWash(
                    opacity: InterfaceMotion.screenTransitionOpacity(reducedFlashing: false, campaignCompleted: true),
                    progress: 0.45,
                    reducedFlashing: false,
                    campaignCompletion: true
                )
            }
        )
    }

    @MainActor
    func testAllSectorBriefingsRenderAtMinimumSize() throws {
        let saveRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("tetherstrike-briefing-snapshots-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: saveRoot) }

        for sector in Sector.allCases {
            let store = SaveStore(directory: saveRoot.appendingPathComponent(sector.rawValue, isDirectory: true))
            let model = GameModel(store: store)
            model.screen = .briefing(sector)
            try capture(name: briefingSnapshotName(sector), model: model, size: .init(width: 960, height: 600))
            if sector == .frontierAlarm {
                try capture(name: "briefing-1440x900", model: model, size: .init(width: 1_440, height: 900))
            }
        }
    }

    @MainActor
    private func capture(name: String, model: GameModel, size: NSSize) throws {
        try capture(name: name, size: size, view: RootView(model: model, interfaceMotionEnabled: false))
    }

    @MainActor
    private func capture<Content: View>(name: String, size: NSSize, view: Content) throws {
        let bitmap = try renderBitmap(name: name, size: size, view: view)
        let png = try XCTUnwrap(bitmap.representation(using: .png, properties: [:]), "Could not encode \(name)")
        XCTAssertEqual(bitmap.pixelsWide, Int(size.width), "\(name) width")
        XCTAssertEqual(bitmap.pixelsHigh, Int(size.height), "\(name) height")
        XCTAssertGreaterThan(png.count, 30_000, "\(name) appears blank or incomplete")

        guard let outputPath = ProcessInfo.processInfo.environment["TETHERSTRIKE_APP_SNAPSHOT_OUTPUT"] else { return }
        let output = URL(fileURLWithPath: outputPath, isDirectory: true)
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        try png.write(to: output.appendingPathComponent("\(name).png"), options: .atomic)
    }

    @MainActor
    private func renderBitmap<Content: View>(name: String, size: NSSize, view: Content) throws -> NSBitmapImageRep {
        let host = NSHostingView(rootView: view)
        host.wantsLayer = true
        host.frame = .init(origin: .zero, size: size)
        host.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.06))
        host.layoutSubtreeIfNeeded()

        let bounds = host.bounds
        let bitmap = try XCTUnwrap(
            NSBitmapImageRep(
                bitmapDataPlanes: nil,
                pixelsWide: Int(size.width),
                pixelsHigh: Int(size.height),
                bitsPerSample: 8,
                samplesPerPixel: 4,
                hasAlpha: true,
                isPlanar: false,
                colorSpaceName: .deviceRGB,
                bytesPerRow: 0,
                bitsPerPixel: 0
            ),
            "Could not allocate \(name)"
        )
        bitmap.size = size
        host.cacheDisplay(in: bounds, to: bitmap)
        return bitmap
    }

    private func readablePixelCount(in rect: NSRect, bitmap: NSBitmapImageRep) -> Int {
        var count = 0
        for y in Int(rect.minY)..<Int(rect.maxY) {
            for x in Int(rect.minX)..<Int(rect.maxX) {
                guard let color = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB) else { continue }
                let luminance = 0.2126 * color.redComponent + 0.7152 * color.greenComponent + 0.0722 * color.blueComponent
                if luminance > 0.58 { count += 1 }
            }
        }
        return count
    }

    private func briefingSnapshotName(_ sector: Sector) -> String {
        switch sector {
        case .frontierAlarm: "briefing-960x600"
        case .shatteredRelay: "briefing-shattered-relay-960x600"
        case .umbraGate: "briefing-umbra-gate-960x600"
        case .enemyInterior: "briefing-enemy-interior-960x600"
        case .furnaceReach: "briefing-furnace-reach-960x600"
        case .lastVector: "briefing-last-vector-960x600"
        }
    }
}
