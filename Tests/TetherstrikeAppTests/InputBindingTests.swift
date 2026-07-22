import AppKit
import SpriteKit
import SwiftUI
import XCTest
@testable import TetherstrikeApp
import TetherstrikeAppSupport
import TetherstrikeCore
import TetherstrikePresentation

final class InputBindingTests: XCTestCase {
    func testGameplayInputPolicyOnlyAllowsInteractiveGameplayOverlays() {
        XCTAssertTrue(GameplayInputPolicy.allowsInput(while: nil))
        XCTAssertTrue(GameplayInputPolicy.allowsInput(while: .tutorial(0)))
        XCTAssertFalse(GameplayInputPolicy.allowsInput(while: .paused))
        XCTAssertFalse(GameplayInputPolicy.allowsInput(while: .controllerDisconnected))
        XCTAssertFalse(GameplayInputPolicy.allowsInput(while: .checkpoint(.init(campaignSeed: 1))))
        XCTAssertFalse(GameplayInputPolicy.allowsInput(while: .gameOver))
    }

    func testDefaultControllerBindingsUseStickAndDPad() {
        XCTAssertEqual(InputBindings.defaults.gamepad[.moveLeft], .leftStickLeft)
        XCTAssertEqual(InputBindings.defaults.gamepad[.moveRight], .leftStickRight)
        XCTAssertEqual(InputBindings.defaults.gamepadAlternates[.moveLeft], .dPadLeft)
        XCTAssertEqual(InputBindings.defaults.gamepadAlternates[.moveRight], .dPadRight)
    }

    func testLegacyDefaultControllerBindingsMigrateWithoutChangingActions() throws {
        let legacy = LegacyBindings(
            keyboard: InputBindings.defaults.keyboard,
            keyboardAlternates: InputBindings.defaults.keyboardAlternates,
            gamepad: legacyDefaultGamepad
        )

        let decoded = try JSONDecoder().decode(InputBindings.self, from: JSONEncoder().encode(legacy))

        XCTAssertEqual(decoded, .defaults)
    }

    func testLegacyCustomControllerBindingsArePreserved() throws {
        var custom = legacyDefaultGamepad
        custom[.fire] = .b
        custom[.bomb] = .a
        let legacy = LegacyBindings(
            keyboard: InputBindings.defaults.keyboard,
            keyboardAlternates: InputBindings.defaults.keyboardAlternates,
            gamepad: custom
        )

        let decoded = try JSONDecoder().decode(InputBindings.self, from: JSONEncoder().encode(legacy))

        XCTAssertEqual(decoded.gamepad, custom)
        XCTAssertTrue(decoded.gamepadAlternates.isEmpty)
    }

    func testSparseBindingsRestoreEveryMissingPrimaryAction() throws {
        let sparse = SparseBindings(
            keyboard: [.fire: .z],
            keyboardAlternates: [:],
            gamepad: [.fire: .rightShoulder],
            gamepadAlternates: [:]
        )
        let decoded = try JSONDecoder().decode(InputBindings.self, from: JSONEncoder().encode(sparse))

        XCTAssertEqual(decoded.keyboard[.fire], .z)
        XCTAssertEqual(decoded.gamepad[.fire], .rightShoulder)
        for action in GameAction.allCases {
            XCTAssertNotNil(decoded.keyboard[action], "missing keyboard primary for \(action)")
            XCTAssertNotNil(decoded.gamepad[action], "missing gamepad primary for \(action)")
        }
    }

    @MainActor
    func testKeyboardMovementDoesNotReleaseBackToAStalePointerTarget() {
        let input = InputCoordinator()
        input.mouseMoved(normalizedX: 0.8)
        XCTAssertNotNil(input.frame(bindings: .defaults).pointerTargetX)

        input.keyDown(KeyboardKey.a.keyCodes.first!)
        let keyboardFrame = input.frame(bindings: .defaults)
        XCTAssertEqual(keyboardFrame.moveAxis, -1)
        XCTAssertNil(keyboardFrame.pointerTargetX)
        input.consumePendingPresses()
        input.keyUp(KeyboardKey.a.keyCodes.first!)

        let releasedFrame = input.frame(bindings: .defaults)
        XCTAssertEqual(releasedFrame.moveAxis, 0)
        XCTAssertNil(releasedFrame.pointerTargetX)

        input.mouseMoved(normalizedX: 0.3)
        XCTAssertNotNil(input.frame(bindings: .defaults).pointerTargetX)
    }

    @MainActor
    func testLastActiveInputProfileControlsControllerDisconnectPrompting() {
        let input = InputCoordinator()
        XCTAssertEqual(input.activeProfile, .keyboard)
        XCTAssertFalse(input.consumeControllerDisconnect())

        input.registerControllerActivity()
        XCTAssertEqual(input.activeProfile, .extendedGamepad)
        XCTAssertTrue(input.consumeControllerDisconnect())
        XCTAssertEqual(input.activeProfile, .keyboard)

        input.registerControllerActivity()
        input.mouseMoved(normalizedX: 0.7)
        XCTAssertEqual(input.activeProfile, .mouseKeyboard)
        XCTAssertFalse(input.consumeControllerDisconnect())

        input.registerControllerActivity()
        input.keyDown(KeyboardKey.space.keyCodes.first!)
        XCTAssertEqual(input.activeProfile, .keyboard)
        XCTAssertFalse(input.consumeControllerDisconnect())
    }

    @MainActor
    func testCampaignSaveRecordsTheLastActiveInputProfile() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("tetherstrike-input-profile-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let model = GameModel(store: SaveStore(directory: directory))

        model.startNewCampaign(.pilot)
        model.beginBriefedWave()
        model.input.registerControllerActivity()
        model.input.mouseMoved(normalizedX: 0.4)
        model.quitToTitle()

        XCTAssertEqual(model.saveData.lastUsedInputProfile, ActiveInputProfile.mouseKeyboard.rawValue)
        let reloaded = try SaveStore(directory: directory).load()
        guard case .loaded(let save) = reloaded else {
            return XCTFail("expected the input profile to be loaded from the saved campaign")
        }
        XCTAssertEqual(save.lastUsedInputProfile, ActiveInputProfile.mouseKeyboard.rawValue)
    }

    @MainActor
    func testGameModelAppliesMouseTargetInOneFixedStep() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("tetherstrike-pointer-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let model = GameModel(store: SaveStore(directory: directory))
        XCTAssertNil(model.startupError)

        model.startNewCampaign(.pilot)
        model.beginBriefedWave()
        let initialX = try XCTUnwrap(model.currentSnapshot).player.position.x
        model.input.mouseMoved(normalizedX: 0.8)
        model.advance(deltaTime: GameSimulation.fixedTimeStep)

        let expectedX = Arena.minX + 0.8 * (Arena.maxX - Arena.minX)
        let updatedX = try XCTUnwrap(model.currentSnapshot).player.position.x
        XCTAssertGreaterThan(updatedX, initialX)
        XCTAssertEqual(updatedX, expectedX, accuracy: 0.001)
    }

    @MainActor
    func testGameplayCanvasEnablesContinuousMouseMovementOnItsWindow() {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 960, height: 600),
            styleMask: [.titled],
            backing: .buffered,
            defer: false
        )
        window.acceptsMouseMovedEvents = false
        window.contentView = FocusableSKView(frame: window.contentLayoutRect)

        XCTAssertTrue(window.acceptsMouseMovedEvents)
    }

    @MainActor
    func testGameplayCanvasFitsSixteenTenInsideTallWindow() throws {
        let scene = TetherstrikeScene()
        let input = InputCoordinator()
        let host = NSHostingView(rootView:
            GameCanvas(scene: scene, input: input, inputEnabled: true)
                .aspectRatio(16 / 10, contentMode: .fit)
        )
        host.frame = NSRect(x: 0, y: 0, width: 1_400, height: 1_200)
        host.layoutSubtreeIfNeeded()

        let spriteView = try XCTUnwrap(host.descendant(of: FocusableSKView.self))
        XCTAssertEqual(spriteView.frame.width / spriteView.frame.height, 1.6, accuracy: 0.001)
        XCTAssertLessThanOrEqual(spriteView.frame.width, host.bounds.width)
        XCTAssertLessThanOrEqual(spriteView.frame.height, host.bounds.height)
    }

    @MainActor
    func testPauseRemappingDoesNotKeepEscapeActive() {
        let input = InputCoordinator()
        var bindings = InputBindings.defaults
        bindings.keyboard[.pause] = .z
        bindings.keyboardAlternates[.pause] = nil

        input.keyDown(KeyboardKey.escape.keyCodes.first!)
        XCTAssertFalse(input.frame(bindings: bindings).pause)
        input.clearTransientState()

        input.keyDown(KeyboardKey.z.keyCodes.first!)
        XCTAssertTrue(input.frame(bindings: bindings).pause)
    }

    func testControllerBindingRoundTripPreservesAlternates() throws {
        var bindings = InputBindings.defaults
        bindings.gamepad[.claw] = .leftShoulder
        bindings.gamepadAlternates[.claw] = .rightShoulder

        let decoded = try JSONDecoder().decode(InputBindings.self, from: JSONEncoder().encode(bindings))

        XCTAssertEqual(decoded, bindings)
    }

    func testControllerStateResolvesAnalogDigitalAndRemappedInputs() {
        var state = ControllerInputState(leftStickX: -0.75, dPadX: 1)
        XCTAssertEqual(state.value(for: .moveLeft, bindings: .defaults), 0.75, accuracy: 0.0001)
        XCTAssertEqual(state.value(for: .moveRight, bindings: .defaults), 1, accuracy: 0.0001)

        let remapped = InputBindings(
            keyboard: InputBindings.defaults.keyboard,
            gamepad: [.moveLeft: .b, .moveRight: .a, .fire: .leftStickRight]
        )
        state.capture(.b, isPressed: true)
        XCTAssertEqual(state.value(for: .moveLeft, bindings: remapped), 1)

        state.capture(.leftStickRight, isPressed: true)
        state.capture(.leftStickRight, isPressed: false)
        XCTAssertTrue(state.isPressed(.fire, bindings: remapped), "a quick directional press should survive until the next simulation frame")
        state.consumePendingPresses()
        XCTAssertFalse(state.isPressed(.fire, bindings: remapped))

        var quickDPadTap = ControllerInputState()
        quickDPadTap.capture(.dPadLeft, isPressed: true)
        quickDPadTap.capture(.dPadLeft, isPressed: false)
        XCTAssertEqual(quickDPadTap.value(for: .moveLeft, bindings: .defaults), 1)
        quickDPadTap.consumePendingPresses()
        XCTAssertEqual(quickDPadTap.value(for: .moveLeft, bindings: .defaults), 0)

        var menuTap = ControllerInputState()
        menuTap.capture(.menu, isPressed: true)
        menuTap.capture(.menu, isPressed: false)
        XCTAssertTrue(menuTap.isPressed(.pause, bindings: .defaults), "a quick Menu press should latch Pause")
        menuTap.consumePendingPresses()
        XCTAssertFalse(menuTap.isPressed(.pause, bindings: .defaults))
    }

    private var legacyDefaultGamepad: [GameAction: GamepadButton] {
        [
            .moveLeft: .leftShoulder, .moveRight: .rightShoulder,
            .fire: .a, .claw: .x, .missile: .y, .bomb: .b, .pause: .menu,
        ]
    }
}

private extension NSView {
    func descendant<View: NSView>(of type: View.Type) -> View? {
        if let match = self as? View { return match }
        return subviews.lazy.compactMap { $0.descendant(of: type) }.first
    }
}

final class AudioPlaybackIntentTests: XCTestCase {
    func testRecoveryPreservesPausedIntentUntilExplicitResume() {
        var intent = AudioPlaybackIntent()
        XCTAssertTrue(intent.select("title-loop"))
        XCTAssertTrue(intent.wantsPlayback)

        intent.pause()
        let trackToRescheduleDuringRecovery = intent.track

        XCTAssertEqual(trackToRescheduleDuringRecovery, "title-loop")
        XCTAssertFalse(intent.wantsPlayback, "engine recovery must not turn a paused track back on")
        intent.resume()
        XCTAssertTrue(intent.wantsPlayback)
    }

    func testSelectingAndStoppingTracksProducesStablePlaybackIntent() {
        var intent = AudioPlaybackIntent()
        XCTAssertTrue(intent.select("combat-one"))
        XCTAssertFalse(intent.select("combat-one"))
        XCTAssertTrue(intent.select("boss-one"))
        XCTAssertEqual(intent.track, "boss-one")
        intent.stop()
        XCTAssertNil(intent.track)
        XCTAssertFalse(intent.wantsPlayback)
        intent.resume()
        XCTAssertFalse(intent.wantsPlayback)
    }
}

final class WindowSettingsTests: XCTestCase {
    @MainActor
    func testWindowSizePersistsThroughTheConfiguredSettingsStore() throws {
        let suiteName = "game.tetherstrike.tests.window.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let firstLaunch = AppSettings(defaults: defaults)
        firstLaunch.rememberWindowSize(CGSize(width: 1_280, height: 760))
        let nextLaunch = AppSettings(defaults: defaults)

        XCTAssertEqual(nextLaunch.rememberedWindowSize(fitting: CGSize(width: 2_560, height: 1_440)), CGSize(width: 1_280, height: 760))
    }

    @MainActor
    func testWindowSizeRejectsInvalidValuesAndFitsTheVisibleDisplay() throws {
        let suiteName = "game.tetherstrike.tests.window-bounds.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let settings = AppSettings(defaults: defaults)

        settings.rememberWindowSize(CGSize(width: 800, height: 500))
        XCTAssertNil(settings.rememberedWindowSize(fitting: CGSize(width: 2_560, height: 1_440)))

        settings.rememberWindowSize(CGSize(width: 2_400, height: 1_300))
        XCTAssertEqual(settings.rememberedWindowSize(fitting: CGSize(width: 1_600, height: 900)), CGSize(width: 1_600, height: 900))
    }
}

private struct LegacyBindings: Encodable {
    let keyboard: [GameAction: KeyboardKey]
    let keyboardAlternates: [GameAction: KeyboardKey]
    let gamepad: [GameAction: GamepadButton]
}

private struct SparseBindings: Encodable {
    let keyboard: [GameAction: KeyboardKey]
    let keyboardAlternates: [GameAction: KeyboardKey]
    let gamepad: [GameAction: GamepadButton]
    let gamepadAlternates: [GameAction: GamepadButton]
}
