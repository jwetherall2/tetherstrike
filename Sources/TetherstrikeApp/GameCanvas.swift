import AppKit
import SpriteKit
import SwiftUI
import TetherstrikeCore
import TetherstrikePresentation

struct GameCanvas: NSViewRepresentable {
    let scene: TetherstrikeScene
    let input: InputCoordinator
    let inputEnabled: Bool

    func makeNSView(context: Context) -> FocusableSKView {
        let view = FocusableSKView(frame: .zero)
        view.inputCoordinator = input
        view.inputEnabled = inputEnabled
        input.pointerLocationProvider = { [weak view] in view?.currentPointerNormalizedX() }
        view.preferredFramesPerSecond = 60
        view.presentScene(scene)
        return view
    }

    func updateNSView(_ view: FocusableSKView, context: Context) {
        if view.scene !== scene { view.presentScene(scene) }
        view.inputCoordinator = input
        view.inputEnabled = inputEnabled
        input.pointerLocationProvider = { [weak view] in view?.currentPointerNormalizedX() }
    }
}

@MainActor
final class FocusableSKView: SKView {
    weak var inputCoordinator: InputCoordinator?
    var inputEnabled = false {
        didSet {
            if inputEnabled, !oldValue { requestInputFocus() }
        }
    }
    private var tracking: NSTrackingArea?

    override var acceptsFirstResponder: Bool { true }
    override func becomeFirstResponder() -> Bool { true }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        guard let window else { return }
        window.acceptsMouseMovedEvents = true
        if inputEnabled { requestInputFocus() }
    }

    override func updateTrackingAreas() {
        if let tracking { removeTrackingArea(tracking) }
        let options: NSTrackingArea.Options = [.activeInKeyWindow, .mouseMoved, .inVisibleRect]
        let area = NSTrackingArea(rect: bounds, options: options, owner: self)
        addTrackingArea(area); tracking = area
        super.updateTrackingAreas()
    }

    override func keyDown(with event: NSEvent) {
        guard inputEnabled else {
            super.keyDown(with: event)
            return
        }
        inputCoordinator?.keyDown(event.keyCode)
    }
    override func keyUp(with event: NSEvent) { inputCoordinator?.keyUp(event.keyCode) }
    override func mouseDown(with event: NSEvent) {
        guard inputEnabled else {
            super.mouseDown(with: event)
            return
        }
        requestInputFocus(); updatePointer(event); inputCoordinator?.mouseDown(0)
    }
    override func mouseUp(with event: NSEvent) { inputCoordinator?.mouseUp(0) }
    override func rightMouseDown(with event: NSEvent) {
        guard inputEnabled else {
            super.rightMouseDown(with: event)
            return
        }
        requestInputFocus(); updatePointer(event); inputCoordinator?.mouseDown(1)
    }
    override func rightMouseUp(with event: NSEvent) { inputCoordinator?.mouseUp(1) }
    override func mouseMoved(with event: NSEvent) { if inputEnabled { updatePointer(event) } }
    override func mouseDragged(with event: NSEvent) { if inputEnabled { updatePointer(event) } }
    override func rightMouseDragged(with event: NSEvent) { if inputEnabled { updatePointer(event) } }
    override func otherMouseDragged(with event: NSEvent) { if inputEnabled { updatePointer(event) } }

    private func requestInputFocus() {
        guard let window, window.firstResponder !== self else { return }
        window.makeFirstResponder(self)
    }

    private func updatePointer(_ event: NSEvent) {
        guard let scene else { return }
        let point = scene.convertPoint(fromView: convert(event.locationInWindow, from: nil))
        let normalized = (Double(point.x) - Arena.minX) / (Arena.maxX - Arena.minX)
        inputCoordinator?.mouseMoved(normalizedX: normalized)
    }

    func currentPointerNormalizedX() -> Double? {
        guard inputEnabled, let window, window.isKeyWindow, let scene else { return nil }
        let viewPoint = convert(window.mouseLocationOutsideOfEventStream, from: nil)
        guard bounds.contains(viewPoint) else { return nil }
        let scenePoint = scene.convertPoint(fromView: viewPoint)
        return (Double(scenePoint.x) - Arena.minX) / (Arena.maxX - Arena.minX)
    }
}
