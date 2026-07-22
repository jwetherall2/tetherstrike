import Foundation
import TetherstrikeCore

public struct PresentationSettings: Equatable, Sendable {
    public var highContrastProjectiles: Bool
    public var reducedFlashing: Bool
    public var screenShake: Double

    public init(highContrastProjectiles: Bool = false, reducedFlashing: Bool = false, screenShake: Double = 0.65) {
        self.highContrastProjectiles = highContrastProjectiles
        self.reducedFlashing = reducedFlashing
        self.screenShake = screenShake.isFinite ? min(max(screenShake, 0), 1) : 0.65
    }
}

public enum TetherstrikePresentationModule {
    public static let logicalCanvasSize = (width: 1_440.0, height: 900.0)
}

enum PresentationInterpolation {
    static func scalar(previous: Double, current: Double, alpha: Double) -> Double {
        let alpha = alpha.isFinite ? min(max(alpha, 0), 1) : 1
        return previous + (current - previous) * alpha
    }

    static func vector(previous: Vector2, current: Vector2, alpha: Double) -> Vector2 {
        .init(
            x: scalar(previous: previous.x, current: current.x, alpha: alpha),
            y: scalar(previous: previous.y, current: current.y, alpha: alpha)
        )
    }
}
