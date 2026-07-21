import XCTest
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
}
