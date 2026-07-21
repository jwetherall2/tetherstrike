import Foundation

public struct PresentationSettings: Equatable, Sendable {
    public var highContrastProjectiles: Bool
    public var reducedFlashing: Bool
    public var screenShake: Double

    public init(highContrastProjectiles: Bool = false, reducedFlashing: Bool = false, screenShake: Double = 0.65) {
        self.highContrastProjectiles = highContrastProjectiles
        self.reducedFlashing = reducedFlashing
        self.screenShake = min(max(screenShake, 0), 1)
    }
}

public enum TetherstrikePresentationModule {
    public static let logicalCanvasSize = (width: 1_440.0, height: 900.0)
}
