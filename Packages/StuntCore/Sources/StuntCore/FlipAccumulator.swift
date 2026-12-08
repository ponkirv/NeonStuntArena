/// Integrates body-local pitch and roll while the car is airborne.
///
/// Pitch is rotation about local +X. Positive pitch raises the nose (backflip)
/// because forward is −Z. Roll is rotation about local +Z. Yaw is ignored.
/// Each step uses the shortest arc, so one sample cannot smuggle a 360° flip,
/// and `q` / `-q` do not look like a spin.
public struct FlipAccumulator: Equatable, Sendable {
    public private(set) var pitch: Double
    public private(set) var roll: Double

    public init() {
        pitch = 0
        roll = 0
    }

    public mutating func reset() {
        pitch = 0
        roll = 0
    }

    public mutating func integrate(from previous: Quat, to next: Quat) {
        let delta = (previous.inverse * next).normalized
        let (axis, angle) = delta.shortestAxisAngle
        guard angle > 0 else { return }
        let rotation = axis * angle
        pitch += rotation.x
        roll += rotation.z
    }

    public static func halfTurnCount(radians: Double, slackRadians: Double) -> Int {
        let magnitude = abs(radians)
        guard magnitude > 0 else { return 0 }
        return Int((magnitude + slackRadians) / .pi + 1e-9)
    }
}
