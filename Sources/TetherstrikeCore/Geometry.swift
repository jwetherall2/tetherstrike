import Foundation

public struct Vector2: Codable, Hashable, Sendable {
    public var x: Double
    public var y: Double

    public init(x: Double = 0, y: Double = 0) {
        self.x = x
        self.y = y
    }

    public static let zero = Vector2()

    public static func + (lhs: Self, rhs: Self) -> Self {
        .init(x: lhs.x + rhs.x, y: lhs.y + rhs.y)
    }

    public static func - (lhs: Self, rhs: Self) -> Self {
        .init(x: lhs.x - rhs.x, y: lhs.y - rhs.y)
    }

    public static func * (lhs: Self, rhs: Double) -> Self {
        .init(x: lhs.x * rhs, y: lhs.y * rhs)
    }

    public var magnitudeSquared: Double { x * x + y * y }

    public func clamped(x range: ClosedRange<Double>, y yRange: ClosedRange<Double>) -> Self {
        .init(x: min(max(x, range.lowerBound), range.upperBound),
              y: min(max(y, yRange.lowerBound), yRange.upperBound))
    }

    public func distanceSquared(to other: Self) -> Double {
        (self - other).magnitudeSquared
    }
}

public struct Circle: Codable, Hashable, Sendable {
    public var center: Vector2
    public var radius: Double

    public init(center: Vector2, radius: Double) {
        self.center = center
        self.radius = radius
    }

    public func intersects(_ other: Self) -> Bool {
        let combined = radius + other.radius
        return center.distanceSquared(to: other.center) <= combined * combined
    }
}

public struct AxisAlignedBox: Codable, Hashable, Sendable {
    public var center: Vector2
    public var halfWidth: Double
    public var halfHeight: Double

    public init(center: Vector2, width: Double, height: Double) {
        self.center = center
        self.halfWidth = width / 2
        self.halfHeight = height / 2
    }

    public func intersects(_ circle: Circle) -> Bool {
        let nearestX = min(max(circle.center.x, center.x - halfWidth), center.x + halfWidth)
        let nearestY = min(max(circle.center.y, center.y - halfHeight), center.y + halfHeight)
        return circle.center.distanceSquared(to: .init(x: nearestX, y: nearestY)) <= circle.radius * circle.radius
    }

    public func intersects(_ other: Self) -> Bool {
        abs(center.x - other.center.x) <= halfWidth + other.halfWidth
            && abs(center.y - other.center.y) <= halfHeight + other.halfHeight
    }
}

public enum Arena {
    public static let canvasWidth = 1_440.0
    public static let canvasHeight = 900.0
    public static let minX = 240.0
    public static let maxX = 1_200.0
    public static let minY = 42.0
    public static let maxY = 858.0
    public static let playerY = 96.0
}
