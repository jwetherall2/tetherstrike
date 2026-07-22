import AppKit
import Combine
import GameController
import TetherstrikeCore

// GameController posts connection objects from framework-owned queues. The wrapper
// only transports the immutable reference; every read and mutation occurs on MainActor.
private struct SendableControllerReference: @unchecked Sendable {
    let value: GCController
}

enum ActiveInputProfile: String, Equatable, Sendable {
    case keyboard
    case mouseKeyboard
    case extendedGamepad
}

enum ControllerMenuCommand: Equatable, Sendable {
    case previous
    case next
    case confirm
    case cancel
}

struct ControllerMenuState: Equatable, Sendable {
    private enum Direction: Equatable, Sendable { case previous, next }
    private var heldDirection: Direction?
    private var confirmHeld = false
    private var cancelHeld = false

    mutating func capture(horizontal: Double, vertical: Double, confirm: Bool, cancel: Bool) -> [ControllerMenuCommand] {
        let direction: Direction?
        if abs(vertical) >= abs(horizontal), vertical > 0.5 { direction = .previous }
        else if abs(vertical) >= abs(horizontal), vertical < -0.5 { direction = .next }
        else if horizontal < -0.5 { direction = .previous }
        else if horizontal > 0.5 { direction = .next }
        else { direction = nil }

        var commands: [ControllerMenuCommand] = []
        if direction != heldDirection {
            if direction == .previous { commands.append(.previous) }
            else if direction == .next { commands.append(.next) }
        }
        if confirm && !confirmHeld { commands.append(.confirm) }
        if cancel && !cancelHeld { commands.append(.cancel) }
        heldDirection = direction
        confirmHeld = confirm
        cancelHeld = cancel
        return commands
    }
}

struct ControllerInputState: Equatable, Sendable {
    var leftStickX: Double = 0
    var dPadX: Double = 0
    var pressed: Set<GamepadButton> = []
    var pendingPresses: Set<GamepadButton> = []
    private var suppressedUntilRelease: Set<GamepadButton> = []

    init(
        leftStickX: Double = 0,
        dPadX: Double = 0,
        pressed: Set<GamepadButton> = [],
        pendingPresses: Set<GamepadButton> = []
    ) {
        self.leftStickX = leftStickX
        self.dPadX = dPadX
        self.pressed = pressed
        self.pendingPresses = pendingPresses
    }

    func value(for source: GamepadButton) -> Double {
        guard !suppressedUntilRelease.contains(source) else { return 0 }
        return switch source {
        case .leftStickLeft: max(max(0, -leftStickX), pendingPresses.contains(source) ? 1 : 0)
        case .leftStickRight: max(max(0, leftStickX), pendingPresses.contains(source) ? 1 : 0)
        case .dPadLeft: max(max(0, -dPadX), pendingPresses.contains(source) ? 1 : 0)
        case .dPadRight: max(max(0, dPadX), pendingPresses.contains(source) ? 1 : 0)
        default: pressed.contains(source) || pendingPresses.contains(source) ? 1 : 0
        }
    }

    func value(for action: GameAction, bindings: InputBindings) -> Double {
        let primary = bindings.gamepad[action].map(value(for:)) ?? 0
        let alternate = bindings.gamepadAlternates[action].map(value(for:)) ?? 0
        return max(primary, alternate)
    }

    func isPressed(_ action: GameAction, bindings: InputBindings) -> Bool {
        func active(_ source: GamepadButton?) -> Bool { source.map { value(for: $0) > 0.5 } ?? false }
        return active(bindings.gamepad[action]) || active(bindings.gamepadAlternates[action])
    }

    mutating func capture(_ source: GamepadButton, isPressed: Bool) {
        if isPressed {
            if !pressed.contains(source) { pendingPresses.insert(source) }
            pressed.insert(source)
        } else {
            pressed.remove(source)
            suppressedUntilRelease.remove(source)
        }
    }

    mutating func consumeUntilRelease(_ source: GamepadButton) {
        guard pressed.contains(source) else { return }
        suppressedUntilRelease.insert(source)
        pendingPresses.remove(source)
    }

    mutating func suppressCurrentInputsUntilRelease() {
        suppressedUntilRelease.formUnion(pressed)
        pendingPresses.removeAll(keepingCapacity: true)
    }

    mutating func consumePendingPresses() { pendingPresses.removeAll(keepingCapacity: true) }
}

@MainActor
final class InputCoordinator: NSObject, ObservableObject {
    private(set) var pressedKeyCodes: Set<UInt16> = []
    private(set) var pressedMouseButtons: Set<Int> = []
    private(set) var pointerNormalizedX: Double?
    private var pendingKeyPresses: Set<UInt16> = []
    private var pendingMousePresses: Set<Int> = []
    private var suppressedKeyCodesUntilRelease: Set<UInt16> = []
    private var suppressedMouseButtonsUntilRelease: Set<Int> = []
    private var sampledPointerNormalizedX: Double?
    @Published private(set) var controllerConnected = false
    let menuCommands = PassthroughSubject<ControllerMenuCommand, Never>()
    private(set) var activeProfile = ActiveInputProfile.keyboard
    var onActiveControllerDisconnect: (() -> Void)?
    var pointerLocationProvider: (() -> Double?)?

    private var controller: GCController?
    private var controllerState = ControllerInputState()
    private var controllerMenuState = ControllerMenuState()

    override init() {
        super.init()
        NotificationCenter.default.addObserver(self, selector: #selector(controllerConnectedNotification(_:)), name: .GCControllerDidConnect, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(controllerDisconnectedNotification(_:)), name: .GCControllerDidDisconnect, object: nil)
        if let existing = GCController.controllers().first(where: { $0.extendedGamepad != nil }) { connect(existing) }
        GCController.startWirelessControllerDiscovery(completionHandler: nil)
    }

    deinit { NotificationCenter.default.removeObserver(self) }

    func keyDown(_ code: UInt16) {
        activeProfile = .keyboard
        guard !suppressedKeyCodesUntilRelease.contains(code) else { return }
        pressedKeyCodes.insert(code)
        pendingKeyPresses.insert(code)
    }
    func keyUp(_ code: UInt16) {
        pressedKeyCodes.remove(code)
        if suppressedKeyCodesUntilRelease.remove(code) != nil { pendingKeyPresses.remove(code) }
    }
    func mouseDown(_ button: Int) {
        activeProfile = .mouseKeyboard
        guard !suppressedMouseButtonsUntilRelease.contains(button) else { return }
        pressedMouseButtons.insert(button)
        pendingMousePresses.insert(button)
    }
    func mouseUp(_ button: Int) {
        pressedMouseButtons.remove(button)
        if suppressedMouseButtonsUntilRelease.remove(button) != nil { pendingMousePresses.remove(button) }
    }
    func mouseMoved(normalizedX: Double) {
        guard normalizedX.isFinite else { return }
        activeProfile = .mouseKeyboard
        let normalizedX = min(max(normalizedX, 0), 1)
        sampledPointerNormalizedX = normalizedX
        pointerNormalizedX = normalizedX
    }
    func clearTransientState() {
        suppressedKeyCodesUntilRelease.formUnion(pressedKeyCodes)
        suppressedMouseButtonsUntilRelease.formUnion(pressedMouseButtons)
        pressedKeyCodes.removeAll(); pressedMouseButtons.removeAll()
        pendingKeyPresses.removeAll(); pendingMousePresses.removeAll()
        controllerState.suppressCurrentInputsUntilRelease()
        pointerNormalizedX = nil
    }

    func frame(bindings: InputBindings) -> InputFrame {
        refreshPointerLocation()
        let activeKeyCodes = pressedKeyCodes.union(pendingKeyPresses)
        let activeMouseButtons = pressedMouseButtons.union(pendingMousePresses)
        func keyboard(_ action: GameAction) -> Bool {
            guard let key = bindings.keyboard[action] else { return false }
            let alternateCodes = bindings.keyboardAlternates[action]?.keyCodes ?? []
            return !key.keyCodes.union(alternateCodes).isDisjoint(with: activeKeyCodes)
        }
        func button(_ action: GameAction) -> Bool {
            controllerState.isPressed(action, bindings: bindings)
        }
        let keyboardAxis = (keyboard(.moveRight) ? 1.0 : 0) - (keyboard(.moveLeft) ? 1.0 : 0)
        let controllerAxis = min(max(
            controllerState.value(for: .moveRight, bindings: bindings)
                - controllerState.value(for: .moveLeft, bindings: bindings),
            -1
        ), 1)
        let selectedAxis: Double
        let pointerTargetX: Double?
        if abs(controllerAxis) > 0.12 {
            selectedAxis = controllerAxis; pointerTargetX = nil; pointerNormalizedX = nil; registerControllerActivity()
        } else if keyboardAxis != 0 {
            selectedAxis = keyboardAxis; pointerTargetX = nil; pointerNormalizedX = nil
        } else if let pointerNormalizedX {
            selectedAxis = 0
            pointerTargetX = Arena.minX + pointerNormalizedX * (Arena.maxX - Arena.minX)
        } else {
            selectedAxis = 0; pointerTargetX = nil
        }
        return InputFrame(
            moveAxis: selectedAxis,
            pointerTargetX: pointerTargetX,
            isFiring: keyboard(.fire) || button(.fire) || activeMouseButtons.contains(0),
            deployClaw: keyboard(.claw) || button(.claw) || activeMouseButtons.contains(1),
            launchMissile: keyboard(.missile) || button(.missile),
            detonateBomb: keyboard(.bomb) || button(.bomb),
            pause: keyboard(.pause) || button(.pause)
        )
    }

    func consumePendingPresses() {
        pendingKeyPresses.removeAll(keepingCapacity: true)
        pendingMousePresses.removeAll(keepingCapacity: true)
        controllerState.consumePendingPresses()
    }

    @objc nonisolated func controllerConnectedNotification(_ note: Notification) {
        guard let controller = note.object as? GCController else { return }
        let reference = SendableControllerReference(value: controller)
        Task { @MainActor [weak self] in
            self?.connect(reference.value)
        }
    }

    @objc nonisolated func controllerDisconnectedNotification(_ note: Notification) {
        guard let disconnected = note.object as? GCController else { return }
        let reference = SendableControllerReference(value: disconnected)
        Task { @MainActor [weak self] in
            let disconnected = reference.value
            guard let self, disconnected === controller else { return }
            let shouldPrompt = consumeControllerDisconnect()
            disconnectHandlers(from: disconnected)
            controller = nil; controllerConnected = false
            controllerState = ControllerInputState()
            controllerMenuState = ControllerMenuState()
            if shouldPrompt { onActiveControllerDisconnect?() }
            if let replacement = GCController.controllers().first(where: { $0.extendedGamepad != nil }) { connect(replacement) }
        }
    }

    private func connect(_ newController: GCController) {
        guard let pad = newController.extendedGamepad else { return }
        if let controller, controller !== newController { disconnectHandlers(from: controller) }
        controller = newController
        controllerConnected = true
        pad.valueChangedHandler = { [weak self] gamepad, _ in
            Task { @MainActor in self?.capture(gamepad) }
        }
        newController.physicalInputProfile.valueDidChangeHandler = { [weak self] profile, _ in
            let menuPressed = profile.buttons[GCInputButtonMenu]?.isPressed == true
            Task { @MainActor in self?.captureMenu(isPressed: menuPressed) }
        }
        capture(pad)
    }

    private func disconnectHandlers(from controller: GCController) {
        controller.extendedGamepad?.valueChangedHandler = nil
        controller.physicalInputProfile.valueDidChangeHandler = nil
    }

    private func capture(_ pad: GCExtendedGamepad) {
        controllerState.leftStickX = Double(pad.leftThumbstick.xAxis.value)
        controllerState.dPadX = Double(pad.dpad.xAxis.value)
        let dPadY = Double(pad.dpad.yAxis.value)
        let stickY = Double(pad.leftThumbstick.yAxis.value)
        capture(.leftStickLeft, isPressed: controllerState.leftStickX < -0.5)
        capture(.leftStickRight, isPressed: controllerState.leftStickX > 0.5)
        capture(.dPadLeft, isPressed: controllerState.dPadX < -0.5)
        capture(.dPadRight, isPressed: controllerState.dPadX > 0.5)
        capture(.a, isPressed: pad.buttonA.isPressed)
        capture(.b, isPressed: pad.buttonB.isPressed)
        capture(.x, isPressed: pad.buttonX.isPressed)
        capture(.y, isPressed: pad.buttonY.isPressed)
        capture(.leftShoulder, isPressed: pad.leftShoulder.isPressed)
        capture(.rightShoulder, isPressed: pad.rightShoulder.isPressed)
        capture(.menu, isPressed: controller?.physicalInputProfile.buttons[GCInputButtonMenu]?.isPressed == true)
        let menuHorizontal = abs(controllerState.dPadX) > 0.5 ? controllerState.dPadX : controllerState.leftStickX
        let menuVertical = abs(dPadY) > 0.5 ? dPadY : stickY
        for command in controllerMenuState.capture(
            horizontal: menuHorizontal,
            vertical: menuVertical,
            confirm: pad.buttonA.isPressed,
            cancel: pad.buttonB.isPressed
        ) {
            menuCommands.send(command)
        }
        if abs(controllerState.leftStickX) > 0.12 || abs(controllerState.dPadX) > 0.12 || !controllerState.pressed.isEmpty {
            registerControllerActivity()
        }
    }

    private func capture(_ button: GamepadButton, isPressed: Bool) {
        controllerState.capture(button, isPressed: isPressed)
    }

    private func captureMenu(isPressed: Bool) {
        capture(.menu, isPressed: isPressed)
        if isPressed { registerControllerActivity() }
    }

    func registerControllerActivity() {
        activeProfile = .extendedGamepad
    }

    func consumeMenuCommand(_ command: ControllerMenuCommand) {
        if command == .confirm { controllerState.consumeUntilRelease(.a) }
        else if command == .cancel { controllerState.consumeUntilRelease(.b) }
    }

    private func refreshPointerLocation() {
        guard let sampledX = pointerLocationProvider?(), sampledX.isFinite else { return }
        let normalizedX = min(max(sampledX, 0), 1)
        defer { sampledPointerNormalizedX = normalizedX }
        guard let previous = sampledPointerNormalizedX else { return }
        guard abs(normalizedX - previous) > 0.000_001 else { return }
        activeProfile = .mouseKeyboard
        pointerNormalizedX = normalizedX
    }

    @discardableResult
    func consumeControllerDisconnect() -> Bool {
        let wasActive = activeProfile == .extendedGamepad
        if wasActive { activeProfile = .keyboard }
        return wasActive
    }

    func restoreActiveProfile(named name: String?) {
        guard let name, let restored = ActiveInputProfile(rawValue: name) else { return }
        guard restored != .extendedGamepad || controllerConnected else { return }
        activeProfile = restored
    }
}
