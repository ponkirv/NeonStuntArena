/// A world or local-space vector. +Y is up. The car's local axes match RealityKit:
/// +X right, +Y up, −Z forward.
public struct Vec3: Equatable, Sendable {
    public var x: Double
    public var y: Double
    public var z: Double

    public init(x: Double, y: Double, z: Double) {
        self.x = x
        self.y = y
        self.z = z
    }

    public static let zero = Vec3(x: 0, y: 0, z: 0)
    public static let xAxis = Vec3(x: 1, y: 0, z: 0)
    public static let yAxis = Vec3(x: 0, y: 1, z: 0)
    public static let zAxis = Vec3(x: 0, y: 0, z: 1)

    public var length: Double {
        (x * x + y * y + z * z).squareRoot()
    }

    public var normalized: Vec3 {
        let magnitude = length
        guard magnitude > 1e-12 else { return .zero }
        return self / magnitude
    }

    public func dot(_ other: Vec3) -> Double {
        x * other.x + y * other.y + z * other.z
    }

    public func cross(_ other: Vec3) -> Vec3 {
        Vec3(
            x: y * other.z - z * other.y,
            y: z * other.x - x * other.z,
            z: x * other.y - y * other.x
        )
    }

    public static func + (lhs: Vec3, rhs: Vec3) -> Vec3 {
        Vec3(x: lhs.x + rhs.x, y: lhs.y + rhs.y, z: lhs.z + rhs.z)
    }

    public static func - (lhs: Vec3, rhs: Vec3) -> Vec3 {
        Vec3(x: lhs.x - rhs.x, y: lhs.y - rhs.y, z: lhs.z - rhs.z)
    }

    public static func * (lhs: Vec3, rhs: Double) -> Vec3 {
        Vec3(x: lhs.x * rhs, y: lhs.y * rhs, z: lhs.z * rhs)
    }

    public static func / (lhs: Vec3, rhs: Double) -> Vec3 {
        Vec3(x: lhs.x / rhs, y: lhs.y / rhs, z: lhs.z / rhs)
    }

    public static prefix func - (value: Vec3) -> Vec3 {
        Vec3(x: -value.x, y: -value.y, z: -value.z)
    }
}
