import SpriteKit
import XCTest
import TetherstrikeCore
@testable import TetherstrikePresentation

final class PresentationTests: XCTestCase {
    func testLogicalCanvasContract() {
        XCTAssertEqual(TetherstrikePresentationModule.logicalCanvasSize.width, 1_440)
        XCTAssertEqual(TetherstrikePresentationModule.logicalCanvasSize.height, 900)
        XCTAssertEqual(TetherstrikePresentationModule.logicalCanvasSize.width / TetherstrikePresentationModule.logicalCanvasSize.height, 1.6)
    }

    func testAccessibilitySettingsClampScreenShake() {
        XCTAssertEqual(PresentationSettings(screenShake: -1).screenShake, 0)
        XCTAssertEqual(PresentationSettings(screenShake: 2).screenShake, 1)
        XCTAssertEqual(PresentationSettings(screenShake: .nan).screenShake, 0.65)
    }

    func testRenderInterpolationClampsAndBlendsFixedStepSnapshots() {
        XCTAssertEqual(PresentationInterpolation.scalar(previous: 10, current: 20, alpha: -1), 10)
        XCTAssertEqual(PresentationInterpolation.scalar(previous: 10, current: 20, alpha: 0.25), 12.5)
        XCTAssertEqual(PresentationInterpolation.scalar(previous: 10, current: 20, alpha: 2), 20)
        XCTAssertEqual(PresentationInterpolation.scalar(previous: 10, current: 20, alpha: .nan), 20)
        XCTAssertEqual(
            PresentationInterpolation.vector(previous: .init(x: 0, y: 20), current: .init(x: 100, y: 40), alpha: 0.5),
            .init(x: 50, y: 30)
        )
    }

    @MainActor
    func testEssentialHUDLabelsStayInsideConsoleFrames() throws {
        var game = try GameSimulation(catalog: ContentLoader.bundled(), difficulty: .pilot, seed: 0x48_55_44)
        for _ in 0..<40 { game.advance(input: .init(isFiring: true)) }
        let driver = HUDLayoutDriver(snapshot: game.snapshot())
        let view = SKView(frame: .init(x: 0, y: 0, width: 960, height: 600))
        let scene = TetherstrikeScene()
        scene.driver = driver
        view.presentScene(scene)
        scene.update(0)

        let leftConsole = CGRect(x: 18, y: 26, width: 198, height: 848)
        let rightConsole = CGRect(x: 1_224, y: 26, width: 198, height: 848)
        for key in ["shield", "weapon"] {
            let label = try XCTUnwrap(scene.childNode(withName: "//hud-label-\(key)"))
            XCTAssertTrue(leftConsole.contains(label.calculateAccumulatedFrame()), "\(key) escaped the left console")
        }
        for key in ["score", "wave", "missiles", "bombs"] {
            let label = try XCTUnwrap(scene.childNode(withName: "//hud-label-\(key)"))
            XCTAssertTrue(rightConsole.contains(label.calculateAccumulatedFrame()), "\(key) escaped the right console")
        }
    }
}

@MainActor
private final class HUDLayoutDriver: GameSceneDriver {
    var currentSnapshot: GameSnapshot?
    var presentationSettings = PresentationSettings()

    init(snapshot: GameSnapshot) { currentSnapshot = snapshot }
    func advance(deltaTime: TimeInterval) { }
    func drainPresentationEvents() -> [GameEvent] { [] }
}
