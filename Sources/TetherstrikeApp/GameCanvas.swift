import AppKit
import SpriteKit
import SwiftUI
import TetherstrikeCore
import TetherstrikePresentation

struct GameCanvas: NSViewRepresentable {
    let scene: TetherstrikeScene
    let input: InputCoordinator

    func makeNSView(context: Context) -> FocusableSKView {
        let view = FocusableSKView(frame: .zero)
        view.inputCoordinator = input
        view.preferredFramesPerSecond = 60
        view.presentScene(scene)
        view.window?.makeFirstResponder(view)
        return view
    }

    func updateNSView(_ view: FocusableSKView, context: Context) {
        if view.scene !== scene { view.presentScene(scene) }
        view.inputCoordinator = input
        DispatchQueue.main.async { view.window?.makeFirstResponder(view) }
    }
}

@MainActor
final class FocusableSKView: SKView {
    weak var inputCoordinator: InputCoordinator?
    private var tracking: NSTrackingArea?

    override var acceptsFirstResponder: Bool { true }
    override func becomeFirstResponder() -> Bool { true }

    override func updateTrackingAreas() {
        if let tracking { removeTrackingArea(tracking) }
        let options: NSTrackingArea.Options = [.activeInKeyWindow, .mouseMoved, .inVisibleRect]
        let area = NSTrackingArea(rect: bounds, options: options, owner: self)
        addTrackingArea(area); tracking = area
        super.updateTrackingAreas()
    }

    override func keyDown(with event: NSEvent) { inputCoordinator?.keyDown(event.keyCode) }
    override func keyUp(with event: NSEvent) { inputCoordinator?.keyUp(event.keyCode) }
    override func mouseDown(with event: NSEvent) { updatePointer(event); inputCoordinator?.mouseDown(0) }
    override func mouseUp(with event: NSEvent) { inputCoordinator?.mouseUp(0) }
    override func rightMouseDown(with event: NSEvent) { updatePointer(event); inputCoordinator?.mouseDown(1) }
    override func rightMouseUp(with event: NSEvent) { inputCoordinator?.mouseUp(1) }
    override func mouseMoved(with event: NSEvent) { updatePointer(event) }
    override func mouseDragged(with event: NSEvent) { updatePointer(event) }
    override func rightMouseDragged(with event: NSEvent) { updatePointer(event) }
    override func otherMouseDragged(with event: NSEvent) { updatePointer(event) }

    private func updatePointer(_ event: NSEvent) {
        guard let scene else { return }
        let point = scene.convertPoint(fromView: convert(event.locationInWindow, from: nil))
        let normalized = (Double(point.x) - Arena.minX) / (Arena.maxX - Arena.minX)
        inputCoordinator?.mouseMoved(normalizedX: normalized)
    }
}
