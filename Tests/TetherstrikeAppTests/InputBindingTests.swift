import XCTest
@testable import TetherstrikeApp
import TetherstrikeCore

final class InputBindingTests: XCTestCase {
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
    }

    private var legacyDefaultGamepad: [GameAction: GamepadButton] {
        [
            .moveLeft: .leftShoulder, .moveRight: .rightShoulder,
            .fire: .a, .claw: .x, .missile: .y, .bomb: .b, .pause: .menu,
        ]
    }
}

private struct LegacyBindings: Encodable {
    let keyboard: [GameAction: KeyboardKey]
    let keyboardAlternates: [GameAction: KeyboardKey]
    let gamepad: [GameAction: GamepadButton]
}
