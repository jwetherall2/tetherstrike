import XCTest
@testable import TetherstrikeCore

final class UITestContract: XCTestCase {
    func testMinimumCanvasContract() {
        XCTAssertEqual(Arena.canvasWidth, 1_440)
        XCTAssertEqual(Arena.canvasHeight, 900)
    }
}
