import AppKit
import SpriteKit
import SwiftUI
import XCTest
@testable import TetherstrikeApp
import TetherstrikeAppSupport
import TetherstrikeCore
import TetherstrikePresentation

final class InputBindingTests: XCTestCase {
    @MainActor
    func testMenuFeedbackIsRecordedEvenWhenTestsSuppressHardwareOutput() {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("tetherstrike-menu-feedback-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let model = GameModel(store: SaveStore(directory: directory))

        model.screen = .title
        model.playMenuMove()
        XCTAssertEqual(model.lastPlayedEffectName, "menu-move")

        model.confirmMenuAction { model.screen = .credits }
        XCTAssertEqual(model.lastPlayedEffectName, "menu-select")
        XCTAssertEqual(model.screen, .credits)
    }

    func testGameplayInputPolicyOnlyAllowsInteractiveGameplayOverlays() {
        XCTAssertTrue(GameplayInputPolicy.allowsInput(while: nil))
        XCTAssertTrue(GameplayInputPolicy.allowsInput(while: .tutorial(0)))
        XCTAssertFalse(GameplayInputPolicy.allowsInput(while: .paused))
        XCTAssertFalse(GameplayInputPolicy.allowsInput(while: .controllerDisconnected))
        XCTAssertFalse(GameplayInputPolicy.allowsInput(while: .checkpoint(.init(campaignSeed: 1))))
        XCTAssertFalse(GameplayInputPolicy.allowsInput(while: .gameOver))
    }

    @MainActor
    func testWaveOneTutorialFreezesCombatUntilAllPromptsAreCompleted() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("tetherstrike-tutorial-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let model = GameModel(store: SaveStore(directory: directory))

        model.startNewCampaign(.rookie)
        model.beginBriefedWave()
        XCTAssertEqual(model.overlay, .tutorial(0))

        for _ in 0..<(GameSimulation.ticksPerSecond * 20) {
            model.advance(deltaTime: GameSimulation.fixedTimeStep)
        }
        XCTAssertEqual(model.currentSnapshot?.tick, 0)
        XCTAssertEqual(model.currentSnapshot?.player.shield, 100)
        XCTAssertTrue(model.currentSnapshot?.enemies.isEmpty == true)
        XCTAssertEqual(model.overlay, .tutorial(0))

        model.togglePause()
        XCTAssertEqual(model.overlay, .paused)
        model.resumeAfterPause()
        XCTAssertEqual(model.overlay, .tutorial(0))

        let moveKey = try XCTUnwrap(KeyboardKey.a.keyCodes.first)
        model.input.keyDown(moveKey)
        model.advance(deltaTime: GameSimulation.fixedTimeStep)
        model.input.keyUp(moveKey)
        XCTAssertEqual(model.overlay, .tutorial(1))
        XCTAssertEqual(model.currentSnapshot?.tick, 0)

        let fireKey = try XCTUnwrap(KeyboardKey.space.keyCodes.first)
        model.input.keyDown(fireKey)
        model.advance(deltaTime: GameSimulation.fixedTimeStep)
        model.input.keyUp(fireKey)
        XCTAssertEqual(model.overlay, .tutorial(2))
        XCTAssertEqual(model.currentSnapshot?.tick, 0)

        let tetherKey = try XCTUnwrap(KeyboardKey.leftShift.keyCodes.first)
        model.input.keyDown(tetherKey)
        model.advance(deltaTime: GameSimulation.fixedTimeStep)
        model.input.keyUp(tetherKey)
        XCTAssertNil(model.overlay)
        XCTAssertEqual(model.currentSnapshot?.tick, 1)
        XCTAssertEqual(model.currentSnapshot?.claw.phase, .extending)
        XCTAssertEqual(model.currentSnapshot?.player.shield, 100)
    }

    func testDefaultControllerBindingsUseStickAndDPad() {
        XCTAssertEqual(InputBindings.defaults.gamepad[.moveLeft], .leftStickLeft)
        XCTAssertEqual(InputBindings.defaults.gamepad[.moveRight], .leftStickRight)
        XCTAssertEqual(InputBindings.defaults.gamepadAlternates[.moveLeft], .dPadLeft)
        XCTAssertEqual(InputBindings.defaults.gamepadAlternates[.moveRight], .dPadRight)
    }

    func testControllerMenuDirectionsAreEdgeLatchedAcrossStickAndDPadAxes() {
        var state = ControllerMenuState()

        XCTAssertTrue(state.capture(horizontal: 0.5, vertical: -0.5, confirm: false, cancel: false).isEmpty)
        XCTAssertEqual(state.capture(horizontal: 0, vertical: -1, confirm: false, cancel: false), [.next])
        XCTAssertTrue(state.capture(horizontal: 0, vertical: -1, confirm: false, cancel: false).isEmpty)
        XCTAssertEqual(state.capture(horizontal: 0, vertical: 1, confirm: false, cancel: false), [.previous])
        XCTAssertTrue(state.capture(horizontal: 0, vertical: 1, confirm: false, cancel: false).isEmpty)
        XCTAssertTrue(state.capture(horizontal: 0, vertical: 0, confirm: false, cancel: false).isEmpty)
        XCTAssertEqual(state.capture(horizontal: -1, vertical: 0, confirm: false, cancel: false), [.previous])
        XCTAssertTrue(state.capture(horizontal: -1, vertical: 0, confirm: false, cancel: false).isEmpty)
        XCTAssertTrue(state.capture(horizontal: 0, vertical: 0, confirm: false, cancel: false).isEmpty)
        XCTAssertEqual(state.capture(horizontal: 0.9, vertical: -1, confirm: false, cancel: false), [.next])
    }

    func testControllerMenuConfirmAndCancelEmitOnlyOnPressEdges() {
        var state = ControllerMenuState()

        XCTAssertEqual(state.capture(horizontal: 0, vertical: 0, confirm: true, cancel: false), [.confirm])
        XCTAssertTrue(state.capture(horizontal: 0, vertical: 0, confirm: true, cancel: false).isEmpty)
        XCTAssertTrue(state.capture(horizontal: 0, vertical: 0, confirm: false, cancel: false).isEmpty)
        XCTAssertEqual(state.capture(horizontal: 0, vertical: 0, confirm: true, cancel: true), [.confirm, .cancel])
        XCTAssertTrue(state.capture(horizontal: 0, vertical: 0, confirm: true, cancel: true).isEmpty)
    }

    func testOnlyHandledControllerMenuButtonsStaySuppressedFromGameplayUntilReleased() {
        var state = ControllerInputState()
        state.capture(.a, isPressed: true)
        state.capture(.b, isPressed: true)
        XCTAssertTrue(state.isPressed(.fire, bindings: .defaults))
        XCTAssertTrue(state.isPressed(.bomb, bindings: .defaults))

        state.consumeUntilRelease(.b)
        XCTAssertTrue(state.isPressed(.fire, bindings: .defaults), "an unhandled A edge must remain available to gameplay")
        XCTAssertFalse(state.isPressed(.bomb, bindings: .defaults))
        XCTAssertFalse(state.pendingPresses.contains(.b))

        state.capture(.b, isPressed: true)
        XCTAssertEqual(state.value(for: .b), 0)
        state.capture(.b, isPressed: false)
        state.capture(.b, isPressed: true)
        XCTAssertEqual(state.value(for: .b), 1)
        XCTAssertTrue(state.pendingPresses.contains(.b))
    }

    func testTransitionClearingSuppressesHeldControllerInputsUntilPhysicalRelease() {
        var state = ControllerInputState(leftStickX: 0.9)
        state.capture(.leftStickRight, isPressed: true)
        state.capture(.a, isPressed: true)
        state.suppressCurrentInputsUntilRelease()

        XCTAssertEqual(state.value(for: .leftStickRight), 0)
        XCTAssertEqual(state.value(for: .a), 0)
        state.capture(.leftStickRight, isPressed: true)
        state.capture(.a, isPressed: true)
        XCTAssertEqual(state.value(for: .leftStickRight), 0)
        XCTAssertEqual(state.value(for: .a), 0)

        state.capture(.leftStickRight, isPressed: false)
        state.capture(.a, isPressed: false)
        state.capture(.leftStickRight, isPressed: true)
        state.capture(.a, isPressed: true)
        XCTAssertGreaterThan(state.value(for: .leftStickRight), 0.5)
        XCTAssertEqual(state.value(for: .a), 1)
    }

    @MainActor
    func testTransitionClearingSuppressesKeyboardAndMouseRepeatsUntilRelease() {
        let input = InputCoordinator()
        let fireCode = KeyboardKey.space.keyCodes.first!
        input.keyDown(fireCode)
        input.mouseDown(0)
        XCTAssertTrue(input.frame(bindings: .defaults).isFiring)

        input.clearTransientState()
        input.keyDown(fireCode)
        input.mouseDown(0)
        XCTAssertFalse(input.frame(bindings: .defaults).isFiring)

        input.keyUp(fireCode)
        input.mouseUp(0)
        input.keyDown(fireCode)
        XCTAssertTrue(input.frame(bindings: .defaults).isFiring)
    }

    @MainActor
    func testQuickKeyboardAndMouseTapsRemainLatchedForOneInputFrame() {
        let input = InputCoordinator()
        let fireCode = KeyboardKey.space.keyCodes.first!
        input.keyDown(fireCode)
        input.keyUp(fireCode)
        input.mouseDown(1)
        input.mouseUp(1)

        let latched = input.frame(bindings: .defaults)
        XCTAssertTrue(latched.isFiring)
        XCTAssertTrue(latched.deployClaw)
        input.consumePendingPresses()
        let released = input.frame(bindings: .defaults)
        XCTAssertFalse(released.isFiring)
        XCTAssertFalse(released.deployClaw)
    }

    @MainActor
    func testControllerMenuCommandsTraverseTheCriticalNewCampaignRoute() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("tetherstrike-controller-menu-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let model = GameModel(store: SaveStore(directory: directory))
        let host = NSHostingView(rootView: RootView(model: model))
        host.frame = NSRect(x: 0, y: 0, width: 1_440, height: 900)
        func settle() {
            host.layoutSubtreeIfNeeded()
            RunLoop.main.run(until: Date().addingTimeInterval(0.05))
            host.layoutSubtreeIfNeeded()
        }
        func send(_ command: ControllerMenuCommand) {
            model.input.menuCommands.send(command)
            settle()
        }
        settle()

        model.saveNotice = "Test save notice"
        settle()
        send(.confirm)
        XCTAssertNil(model.saveNotice)
        XCTAssertEqual(model.screen, .disclaimer)

        model.startupError = "Test content notice"
        settle()
        send(.cancel)
        XCTAssertNil(model.startupError)
        XCTAssertEqual(model.screen, .disclaimer)

        send(.confirm)
        XCTAssertEqual(model.screen, .title)

        send(.next)
        send(.confirm)
        XCTAssertEqual(model.screen, .scores)
        send(.next)
        send(.previous)
        send(.cancel)
        XCTAssertEqual(model.screen, .title)

        send(.confirm)
        XCTAssertEqual(model.screen, .newCampaign)

        send(.next)
        send(.confirm)
        XCTAssertEqual(model.screen, .briefing(.frontierAlarm))
        XCTAssertNotNil(model.saveData.campaigns[.ace])

        send(.confirm)
        XCTAssertEqual(model.screen, .gameplay)
        try completeTutorial(in: model)
        settle()
        XCTAssertNil(model.overlay)

        model.togglePause()
        settle()
        XCTAssertEqual(model.overlay, .paused)
        send(.next)
        send(.confirm)
        XCTAssertEqual(model.screen, .settings)
        XCTAssertEqual(model.overlay, .paused)
        send(.cancel)
        XCTAssertEqual(model.screen, .gameplay)
        XCTAssertEqual(model.overlay, .paused)
        send(.confirm)
        XCTAssertNil(model.overlay)
        XCTAssertEqual(model.screen, .gameplay)

        model.togglePause()
        model.overlay = .checkpoint(.init(nextWave: 6, campaignSeed: 0xC011, bankedScore: 12_300))
        settle()
        send(.confirm)
        XCTAssertNil(model.overlay)
        XCTAssertEqual(model.screen, .gameplay)

        model.overlay = .gameOver
        settle()
        send(.confirm)
        XCTAssertNil(model.overlay)
        XCTAssertEqual(model.screen, .gameplay)

        model.overlay = .controllerDisconnected
        settle()
        send(.cancel)
        XCTAssertNil(model.overlay)
        XCTAssertEqual(model.screen, .gameplay)

        model.screen = .ending(.ace, 987_654)
        settle()
        send(.confirm)
        XCTAssertEqual(model.screen, .title)

        for _ in 0..<4 { send(.next) }
        send(.confirm)
        XCTAssertEqual(model.screen, .credits)
        send(.cancel)
        XCTAssertEqual(model.screen, .title)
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
    func testFrameSamplesLatestPointerPositionOutsideQueuedMouseEvents() throws {
        let input = InputCoordinator()
        var livePointer = 0.2
        input.pointerLocationProvider = { livePointer }

        XCTAssertNil(input.frame(bindings: .defaults).pointerTargetX)
        input.mouseMoved(normalizedX: livePointer)
        livePointer = 0.85

        let frame = input.frame(bindings: .defaults)
        XCTAssertEqual(
            try XCTUnwrap(frame.pointerTargetX),
            Arena.minX + livePointer * (Arena.maxX - Arena.minX),
            accuracy: 0.001
        )
        XCTAssertEqual(input.activeProfile, .mouseKeyboard)
    }

    @MainActor
    func testUnchangedPointerSampleDoesNotOverrideKeyboardActivity() {
        let input = InputCoordinator()
        var livePointer = 0.7
        input.pointerLocationProvider = { livePointer }
        input.mouseMoved(normalizedX: livePointer)
        input.keyDown(KeyboardKey.a.keyCodes.first!)

        let frame = input.frame(bindings: .defaults)

        XCTAssertEqual(frame.moveAxis, -1)
        XCTAssertNil(frame.pointerTargetX)
        XCTAssertEqual(input.activeProfile, .keyboard)
        input.consumePendingPresses()
        input.keyUp(KeyboardKey.a.keyCodes.first!)
        livePointer = 0.6
        XCTAssertNotNil(input.frame(bindings: .defaults).pointerTargetX)
        XCTAssertEqual(input.activeProfile, .mouseKeyboard)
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
    func testControllerNotificationsCanArriveOffMainActor() async {
        let input = InputCoordinator()

        await Task.detached {
            input.controllerConnectedNotification(Notification(name: Notification.Name("test-connect")))
            input.controllerDisconnectedNotification(Notification(name: Notification.Name("test-disconnect")))
        }.value
        for _ in 0..<4 { await Task.yield() }

        XCTAssertFalse(input.controllerConnected)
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
    func testGameModelRestoresThePersistedActiveInputProfile() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("tetherstrike-restored-input-profile-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = SaveStore(directory: directory)
        try store.save(SaveData(lastUsedInputProfile: ActiveInputProfile.mouseKeyboard.rawValue))

        let model = GameModel(store: store)

        XCTAssertEqual(model.input.activeProfile, .mouseKeyboard)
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
        try completeTutorial(in: model)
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

    @MainActor
    private func completeTutorial(in model: GameModel) throws {
        for key in [KeyboardKey.a, .space, .leftShift] {
            let code = try XCTUnwrap(key.keyCodes.first)
            model.input.keyDown(code)
            model.advance(deltaTime: GameSimulation.fixedTimeStep)
            model.input.keyUp(code)
        }
        XCTAssertNil(model.overlay)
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

    @MainActor
    func testAudioServiceAppliesIndependentLevelsAndKeepsPausedIntentDuringRecovery() throws {
        let suiteName = "game.tetherstrike.tests.audio-levels.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let settings = AppSettings(defaults: defaults)
        settings.masterVolume = 0.31
        settings.musicVolume = 0.42
        settings.effectsVolume = 0.73
        let service = AudioService()

        service.apply(settings: settings)

        XCTAssertEqual(service.mixLevels.master, 0.31, accuracy: 0.0001)
        XCTAssertEqual(service.mixLevels.music, 0.42, accuracy: 0.0001)
        XCTAssertEqual(service.mixLevels.effects, 0.73, accuracy: 0.0001)
        service.playMusic("combat-one")
        service.pause()
        service.recoverOutput()
        XCTAssertEqual(service.playbackIntent.track, "combat-one")
        XCTAssertFalse(service.playbackIntent.wantsPlayback)
        service.resume()
        XCTAssertTrue(service.playbackIntent.wantsPlayback)
    }

    @MainActor
    func testAudioEngineConfigurationChangeCanArriveOffMainActor() async {
        let service = AudioService()
        service.playMusic("combat-one")
        service.pause()

        await Task.detached {
            service.engineConfigurationChanged(
                Notification(name: .AVAudioEngineConfigurationChange)
            )
        }.value
        for _ in 0..<4 { await Task.yield() }

        XCTAssertEqual(service.playbackIntent.track, "combat-one")
        XCTAssertFalse(service.playbackIntent.wantsPlayback)
    }

    @MainActor
    func testFocusLossPausesAllMusicWithoutAutoResumingGameplay() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("tetherstrike-focus-audio-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let model = GameModel(store: SaveStore(directory: directory))
        XCTAssertTrue(model.audioPlaybackIntent.wantsPlayback)

        NotificationCenter.default.post(name: NSApplication.didResignActiveNotification, object: nil)
        for _ in 0..<4 { await Task.yield() }
        XCTAssertFalse(model.audioPlaybackIntent.wantsPlayback)
        NotificationCenter.default.post(name: NSApplication.didBecomeActiveNotification, object: nil)
        for _ in 0..<4 { await Task.yield() }
        XCTAssertTrue(model.audioPlaybackIntent.wantsPlayback)

        model.startNewCampaign(.pilot)
        model.beginBriefedWave()
        NotificationCenter.default.post(name: NSApplication.didResignActiveNotification, object: nil)
        for _ in 0..<4 { await Task.yield() }
        XCTAssertEqual(model.overlay, .paused)
        XCTAssertFalse(model.audioPlaybackIntent.wantsPlayback)
        NotificationCenter.default.post(name: NSApplication.didBecomeActiveNotification, object: nil)
        for _ in 0..<4 { await Task.yield() }
        XCTAssertEqual(model.overlay, .paused)
        XCTAssertFalse(model.audioPlaybackIntent.wantsPlayback)
    }
}

final class AppSettingsTests: XCTestCase {
    @MainActor
    func testAllSettingsAndBindingsPersistAcrossLaunches() throws {
        let suiteName = "game.tetherstrike.tests.settings-round-trip.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let firstLaunch = AppSettings(defaults: defaults)
        firstLaunch.highContrastProjectiles = true
        firstLaunch.reducedFlashing = true
        firstLaunch.screenShake = 0.24
        firstLaunch.masterVolume = 0.34
        firstLaunch.musicVolume = 0.45
        firstLaunch.effectsVolume = 0.56
        firstLaunch.fullscreen = true
        firstLaunch.bindings.keyboard[.fire] = .z
        firstLaunch.bindings.keyboardAlternates[.fire] = .returnKey
        firstLaunch.bindings.gamepad[.claw] = .leftShoulder
        firstLaunch.bindings.gamepadAlternates[.claw] = .rightShoulder
        firstLaunch.rememberWindowSize(CGSize(width: 1_280, height: 760))

        let nextLaunch = AppSettings(defaults: defaults)

        XCTAssertTrue(nextLaunch.highContrastProjectiles)
        XCTAssertTrue(nextLaunch.reducedFlashing)
        XCTAssertEqual(nextLaunch.screenShake, 0.24)
        XCTAssertEqual(nextLaunch.masterVolume, 0.34)
        XCTAssertEqual(nextLaunch.musicVolume, 0.45)
        XCTAssertEqual(nextLaunch.effectsVolume, 0.56)
        XCTAssertTrue(nextLaunch.fullscreen)
        XCTAssertEqual(nextLaunch.bindings.keyboard[.fire], .z)
        XCTAssertEqual(nextLaunch.bindings.keyboardAlternates[.fire], .returnKey)
        XCTAssertEqual(nextLaunch.bindings.gamepad[.claw], .leftShoulder)
        XCTAssertEqual(nextLaunch.bindings.gamepadAlternates[.claw], .rightShoulder)
        XCTAssertEqual(nextLaunch.presentation, .init(highContrastProjectiles: true, reducedFlashing: true, screenShake: 0.24))
        XCTAssertEqual(nextLaunch.rememberedWindowSize(fitting: CGSize(width: 2_560, height: 1_440)), CGSize(width: 1_280, height: 760))
    }

    @MainActor
    func testNonFinitePreferencesAndMalformedBindingsRecoverSafeDefaults() throws {
        let suiteName = "game.tetherstrike.tests.settings-corruption.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        defaults.set(Double.nan, forKey: "screenShake")
        defaults.set(Double.nan, forKey: "masterVolume")
        defaults.set(Double.nan, forKey: "musicVolume")
        defaults.set(Double.nan, forKey: "effectsVolume")
        defaults.set(Data("not-json".utf8), forKey: "inputBindings")

        let settings = AppSettings(defaults: defaults)

        XCTAssertEqual(settings.screenShake, 0.65)
        XCTAssertEqual(settings.masterVolume, 0.85)
        XCTAssertEqual(settings.musicVolume, 0.65)
        XCTAssertEqual(settings.effectsVolume, 0.8)
        XCTAssertEqual(settings.bindings, .defaults)
        XCTAssertTrue(settings.presentation.screenShake.isFinite)
    }

    @MainActor
    func testSaveRecoveryDoesNotChangeIndependentSettings() throws {
        let suiteName = "game.tetherstrike.tests.settings-save-separation.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let saveDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("tetherstrike-settings-save-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: saveDirectory) }
        let settings = AppSettings(defaults: defaults)
        settings.highContrastProjectiles = true
        settings.reducedFlashing = true
        settings.masterVolume = 0.27
        let store = SaveStore(directory: saveDirectory)
        var first = SaveData(campaigns: [.pilot: .init(checkpoint: .init(campaignSeed: 0x51))])
        try store.save(first)
        first.campaigns[.pilot] = .init(checkpoint: .init(nextWave: 6, campaignSeed: 0x51))
        try store.save(first)
        try Data("damaged-primary".utf8).write(to: store.primaryURL)

        guard case .recoveredFromBackup = try store.load() else {
            return XCTFail("corrupt primary did not recover its backup")
        }
        let nextLaunch = AppSettings(defaults: defaults)
        XCTAssertTrue(nextLaunch.highContrastProjectiles)
        XCTAssertTrue(nextLaunch.reducedFlashing)
        XCTAssertEqual(nextLaunch.masterVolume, 0.27)
    }

    @MainActor
    func testWorkspaceSleepPausesGameplayClearsInputAndWakeDoesNotResume() async throws {
        let saveDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("tetherstrike-sleep-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: saveDirectory) }
        let model = GameModel(store: SaveStore(directory: saveDirectory))
        model.startNewCampaign(.pilot)
        model.beginBriefedWave()
        model.input.keyDown(KeyboardKey.space.keyCodes.first!)
        model.input.mouseDown(0)
        let tickBeforeSleep = try XCTUnwrap(model.currentSnapshot).tick

        NSWorkspace.shared.notificationCenter.post(name: NSWorkspace.willSleepNotification, object: nil)
        for _ in 0..<4 { await Task.yield() }

        XCTAssertEqual(model.overlay, .paused)
        XCTAssertTrue(model.input.pressedKeyCodes.isEmpty)
        XCTAssertTrue(model.input.pressedMouseButtons.isEmpty)
        model.advance(deltaTime: GameSimulation.fixedTimeStep * 4)
        XCTAssertEqual(try XCTUnwrap(model.currentSnapshot).tick, tickBeforeSleep)

        NSWorkspace.shared.notificationCenter.post(name: NSWorkspace.didWakeNotification, object: nil)
        for _ in 0..<4 { await Task.yield() }
        model.advance(deltaTime: GameSimulation.fixedTimeStep * 4)
        XCTAssertEqual(model.overlay, .paused)
        XCTAssertEqual(try XCTUnwrap(model.currentSnapshot).tick, tickBeforeSleep)
    }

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
