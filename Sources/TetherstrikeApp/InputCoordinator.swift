import AppKit
import GameController
import TetherstrikeCore

@MainActor
final class InputCoordinator: NSObject, ObservableObject {
    private(set) var pressedKeyCodes: Set<UInt16> = []
    private(set) var pressedMouseButtons: Set<Int> = []
    private(set) var pointerAxis: Double?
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

    func keyDown(_ code: UInt16) { pressedKeyCodes.insert(code) }
    func keyUp(_ code: UInt16) { pressedKeyCodes.remove(code) }
    func mouseDown(_ button: Int) { pressedMouseButtons.insert(button) }
    func mouseUp(_ button: Int) { pressedMouseButtons.remove(button) }
    func mouseMoved(normalizedX: Double) { pointerAxis = min(max(normalizedX * 2 - 1, -1), 1) }
    func clearTransientState() { pressedKeyCodes.removeAll(); pressedMouseButtons.removeAll(); pointerAxis = nil }

    func frame(bindings: InputBindings) -> InputFrame {
        func keyboard(_ action: GameAction) -> Bool {
            guard let key = bindings.keyboard[action] else { return false }
            return !key.keyCodes.isDisjoint(with: pressedKeyCodes)
        }
        func button(_ action: GameAction) -> Bool {
            guard let button = bindings.gamepad[action] else { return false }
            return controllerElements[button] == true
        }
        let keyboardAxis = (keyboard(.moveRight) ? 1.0 : 0) - (keyboard(.moveLeft) ? 1.0 : 0)
        let controllerDigitalAxis = (button(.moveRight) ? 1.0 : 0) - (button(.moveLeft) ? 1.0 : 0)
        let selectedAxis: Double
        if abs(controllerAxis) > 0.12 { selectedAxis = controllerAxis; controllerWasActive = true }
        else if controllerDigitalAxis != 0 { selectedAxis = controllerDigitalAxis; controllerWasActive = true }
        else if keyboardAxis != 0 { selectedAxis = keyboardAxis }
        else if let pointerAxis { selectedAxis = pointerAxis }
        else { selectedAxis = 0 }
        return InputFrame(
            moveAxis: selectedAxis,
            isFiring: keyboard(.fire) || button(.fire) || pressedMouseButtons.contains(0),
            deployClaw: keyboard(.claw) || button(.claw) || pressedMouseButtons.contains(1),
            launchMissile: keyboard(.missile) || button(.missile),
            detonateBomb: keyboard(.bomb) || button(.bomb),
            pause: keyboard(.pause) || button(.pause)
        )
    }

    @objc private func controllerConnectedNotification(_ note: Notification) {
        guard let controller = note.object as? GCController else { return }
        connect(controller)
    }

    @objc private func controllerDisconnectedNotification(_ note: Notification) {
        guard let disconnected = note.object as? GCController, disconnected === controller else { return }
        controller = nil; controllerConnected = false; controllerAxis = 0; controllerElements.removeAll()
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
        controllerElements[.a] = pad.buttonA.isPressed
        controllerElements[.b] = pad.buttonB.isPressed
        controllerElements[.x] = pad.buttonX.isPressed
        controllerElements[.y] = pad.buttonY.isPressed
        controllerElements[.leftShoulder] = pad.leftShoulder.isPressed
        controllerElements[.rightShoulder] = pad.rightShoulder.isPressed
        controllerElements[.menu] = controller?.physicalInputProfile.buttons[GCInputButtonMenu]?.isPressed == true
        if controllerElements.values.contains(true) { controllerWasActive = true }
    }
}
