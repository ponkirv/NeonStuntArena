#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#elseif canImport(Musl)
import Musl
#endif

/// Unit quaternion. `act` rotates a vector in the active sense: a local +X
/// rotation raises the nose when forward is −Z (a backflip).
public struct Quat: Equatable, Sendable {
    public var x: Double
    public var y: Double
    public var z: Double
    public var w: Double

    public init(x: Double, y: Double, z: Double, w: Double) {
        self.x = x
        self.y = y
        self.z = z
        self.w = w
    }

    public static let identity = Quat(x: 0, y: 0, z: 0, w: 1)

    public var length: Double {
        (x * x + y * y + z * z + w * w).squareRoot()
    }

    public var normalized: Quat {
        let magnitude = length
        guard magnitude > 1e-12 else { return .identity }
        return Quat(x: x / magnitude, y: y / magnitude, z: z / magnitude, w: w / magnitude)
    }

    /// Inverse of a unit quaternion. The receiver is normalized first.
    public var inverse: Quat {
        let unit = normalized
        return Quat(x: -unit.x, y: -unit.y, z: -unit.z, w: unit.w)
    }

    public static func axisAngle(axis: Vec3, radians: Double) -> Quat {
        let unit = axis.normalized
        guard unit.length > 0 else { return .identity }
        let half = radians * 0.5
        let scale = sin(half)
        return Quat(x: unit.x * scale, y: unit.y * scale, z: unit.z * scale, w: cos(half))
    }

    public static func * (lhs: Quat, rhs: Quat) -> Quat {
        Quat(
            x: lhs.w * rhs.x + lhs.x * rhs.w + lhs.y * rhs.z - lhs.z * rhs.y,
            y: lhs.w * rhs.y - lhs.x * rhs.z + lhs.y * rhs.w + lhs.z * rhs.x,
            z: lhs.w * rhs.z + lhs.x * rhs.y - lhs.y * rhs.x + lhs.z * rhs.w,
            w: lhs.w * rhs.w - lhs.x * rhs.x - lhs.y * rhs.y - lhs.z * rhs.z
        )
    }

    public func act(_ vector: Vec3) -> Vec3 {
        let unit = normalized
        let rotated = unit * Quat(x: vector.x, y: vector.y, z: vector.z, w: 0) * unit.inverse
        return Vec3(x: rotated.x, y: rotated.y, z: rotated.z)
    }

    /// Shortest-arc axis angle. `q` and `-q` describe the same rotation, so the
    /// angle is in `[0, π]`. A single sample cannot represent a turn past 180°.
    public var shortestAxisAngle: (axis: Vec3, radians: Double) {
        let unit = normalized
        let flipped = unit.w < 0
            ? Quat(x: -unit.x, y: -unit.y, z: -unit.z, w: -unit.w)
            : unit
        let clampedW = min(1, max(-1, flipped.w))
        let angle = 2 * acos(clampedW)
        let sine = (1 - clampedW * clampedW).squareRoot()
        guard sine > 1e-8, angle > 1e-8 else {
            return (Vec3.xAxis, 0)
        }
        return (Vec3(x: flipped.x / sine, y: flipped.y / sine, z: flipped.z / sine), angle)
    }
}
