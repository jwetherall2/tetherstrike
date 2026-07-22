import AppKit
import GameController
import TetherstrikeCore

@MainActor
final class InputCoordinator: NSObject, ObservableObject {
    private(set) var pressedKeyCodes: Set<UInt16> = []
    private(set) var pressedMouseButtons: Set<Int> = []
    private(set) var pointerNormalizedX: Double?
    private var pendingKeyPresses: Set<UInt16> = []
    private var pendingMousePresses: Set<Int> = []
    private var pendingControllerPresses: Set<GamepadButton> = []
    @Published private(set) var controllerConnected = false
    private(set) var controllerWasActive = false
    var onActiveControllerDisconnect: (() -> Void)?

    private var controller: GCController?
    private var controllerElements: [GamepadButton: Bool] = [:]
    private var controllerAxis: Double = 0

    override init() {
        super.init()
        NotificationCenter.default.addObserver(self, selector: #selector(controllerConnectedNotification(_:)), name: .GCControllerDidConnect, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(controllerDisconnectedNotification(_:)), name: .GCControllerDidDisconnect, object: nil)
        if let existing = GCController.controllers().first { connect(existing) }
        GCController.startWirelessControllerDiscovery(completionHandler: nil)
    }

    deinit { NotificationCenter.default.removeObserver(self) }

    func keyDown(_ code: UInt16) { pressedKeyCodes.insert(code); pendingKeyPresses.insert(code) }
    func keyUp(_ code: UInt16) { pressedKeyCodes.remove(code) }
    func mouseDown(_ button: Int) { pressedMouseButtons.insert(button); pendingMousePresses.insert(button) }
    func mouseUp(_ button: Int) { pressedMouseButtons.remove(button) }
    func mouseMoved(normalizedX: Double) { pointerNormalizedX = min(max(normalizedX, 0), 1) }
    func clearTransientState() {
        pressedKeyCodes.removeAll(); pressedMouseButtons.removeAll()
        pendingKeyPresses.removeAll(); pendingMousePresses.removeAll(); pendingControllerPresses.removeAll()
        pointerNormalizedX = nil
    }

    func frame(bindings: InputBindings) -> InputFrame {
        let activeKeyCodes = pressedKeyCodes.union(pendingKeyPresses)
        let activeMouseButtons = pressedMouseButtons.union(pendingMousePresses)
        func keyboard(_ action: GameAction) -> Bool {
            guard let key = bindings.keyboard[action] else { return false }
            let alternateCodes = bindings.keyboardAlternates[action]?.keyCodes ?? []
            return !key.keyCodes.union(alternateCodes).isDisjoint(with: activeKeyCodes)
        }
        func button(_ action: GameAction) -> Bool {
            guard let button = bindings.gamepad[action] else { return false }
            return controllerElements[button] == true || pendingControllerPresses.contains(button)
        }
        let keyboardAxis = (keyboard(.moveRight) ? 1.0 : 0) - (keyboard(.moveLeft) ? 1.0 : 0)
        let controllerDigitalAxis = (button(.moveRight) ? 1.0 : 0) - (button(.moveLeft) ? 1.0 : 0)
        let selectedAxis: Double
        let pointerTargetX: Double?
        if abs(controllerAxis) > 0.12 {
            selectedAxis = controllerAxis; pointerTargetX = nil; controllerWasActive = true
        } else if controllerDigitalAxis != 0 {
            selectedAxis = controllerDigitalAxis; pointerTargetX = nil; controllerWasActive = true
        } else if keyboardAxis != 0 {
            selectedAxis = keyboardAxis; pointerTargetX = nil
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
        pendingControllerPresses.removeAll(keepingCapacity: true)
    }

    @objc private func controllerConnectedNotification(_ note: Notification) {
        guard let controller = note.object as? GCController else { return }
        connect(controller)
    }

    @objc private func controllerDisconnectedNotification(_ note: Notification) {
        guard let disconnected = note.object as? GCController, disconnected === controller else { return }
        controller = nil; controllerConnected = false; controllerAxis = 0
        controllerElements.removeAll(); pendingControllerPresses.removeAll()
        if controllerWasActive { onActiveControllerDisconnect?() }
        if let replacement = GCController.controllers().first { connect(replacement) }
    }

    private func connect(_ newController: GCController) {
        guard let pad = newController.extendedGamepad else { return }
        controller = newController
        controllerConnected = true
        pad.valueChangedHandler = { [weak self] gamepad, _ in
            Task { @MainActor in self?.capture(gamepad) }
        }
        capture(pad)
    }

    private func capture(_ pad: GCExtendedGamepad) {
        controllerAxis = abs(pad.leftThumbstick.xAxis.value) > abs(pad.dpad.xAxis.value) ? Double(pad.leftThumbstick.xAxis.value) : Double(pad.dpad.xAxis.value)
        capture(.a, isPressed: pad.buttonA.isPressed)
        capture(.b, isPressed: pad.buttonB.isPressed)
        capture(.x, isPressed: pad.buttonX.isPressed)
        capture(.y, isPressed: pad.buttonY.isPressed)
        capture(.leftShoulder, isPressed: pad.leftShoulder.isPressed)
        capture(.rightShoulder, isPressed: pad.rightShoulder.isPressed)
        capture(.menu, isPressed: controller?.physicalInputProfile.buttons[GCInputButtonMenu]?.isPressed == true)
        if controllerElements.values.contains(true) { controllerWasActive = true }
    }

    private func capture(_ button: GamepadButton, isPressed: Bool) {
        if isPressed && controllerElements[button] != true { pendingControllerPresses.insert(button) }
        controllerElements[button] = isPressed
    }
}
