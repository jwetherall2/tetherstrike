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
    }

    func testRenderInterpolationClampsAndBlendsFixedStepSnapshots() {
        XCTAssertEqual(PresentationInterpolation.scalar(previous: 10, current: 20, alpha: -1), 10)
        XCTAssertEqual(PresentationInterpolation.scalar(previous: 10, current: 20, alpha: 0.25), 12.5)
        XCTAssertEqual(PresentationInterpolation.scalar(previous: 10, current: 20, alpha: 2), 20)
        XCTAssertEqual(
            PresentationInterpolation.vector(previous: .init(x: 0, y: 20), current: .init(x: 100, y: 40), alpha: 0.5),
            .init(x: 50, y: 30)
        )
    }
}
