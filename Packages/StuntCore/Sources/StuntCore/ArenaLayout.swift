#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#elseif canImport(Musl)
import Musl
#endif

public struct RingSpec: Equatable, Sendable {
    public var id: Int
    public var center: Vec3
    /// Axis through the hole. The car collects the ring by passing through the disk.
    public var normal: Vec3
    public var radius: Double
    /// Half-thickness of the collectible disk, in meters.
    public var thickness: Double

    public init(id: Int, center: Vec3, normal: Vec3, radius: Double, thickness: Double) {
        self.id = id
        self.center = center
        self.normal = normal
        self.radius = radius
        self.thickness = thickness
    }

    public func contains(_ point: Vec3) -> Bool {
        let axis = normal.normalized
        guard axis.length > 0, radius > 0, thickness > 0 else { return false }
        let offset = point - center
        let axial = abs(offset.dot(axis))
        let radial = (offset - axis * offset.dot(axis)).length
        return axial <= thickness && radial <= radius
    }
}

public struct RampSpec: Equatable, Sendable {
    public var name: String
    /// Center of the ramp's footprint on the ground.
    public var position: Vec3
    /// Rotation about world +Y. Driving toward the ramp's local −Z climbs the slope.
    public var yawRadians: Double
    public var width: Double
    public var length: Double
    public var height: Double

    public init(name: String, position: Vec3, yawRadians: Double, width: Double, length: Double, height: Double) {
        self.name = name
        self.position = position
        self.yawRadians = yawRadians
        self.width = width
        self.length = length
        self.height = height
    }
}

public struct WallSpec: Equatable, Sendable {
    public var position: Vec3
    public var size: Vec3

    public init(position: Vec3, size: Vec3) {
        self.position = position
        self.size = size
    }
}

public enum ArenaLayout {
    public static let halfExtent: Double = 40
    public static let floorThickness: Double = 1
    /// Visual tube radius for the glowing ring mesh. Collection uses `RingSpec.radius`.
    public static let ringTubeRadius: Double = 0.18
    /// How far the chase camera sits behind the car, and how far above it.
    public static let chaseBack: Double = 8.4
    public static let chaseHeight: Double = 2.8
    /// Facing −Z, with the rear wall and the chase camera behind and the ramps ahead.
    public static let spawnPosition = Vec3(x: 0, y: 0.5, z: 24)
    public static let spawnYawRadians: Double = 0

    public static let ramps: [RampSpec] = [
        RampSpec(name: "kicker", position: Vec3(x: 0, y: 0, z: 0), yawRadians: 0, width: 6, length: 12, height: 2.0),
        RampSpec(name: "medium", position: Vec3(x: -20, y: 0, z: -12), yawRadians: 0, width: 8, length: 14, height: 3.4),
        RampSpec(name: "large", position: Vec3(x: 20, y: 0, z: -20), yawRadians: 0, width: 10, length: 18, height: 5.2),
    ]

    /// Ground hoops you can drive through, plus one launch hoop past each ramp.
    /// Centers sit high enough that the tube clears the floor, so the hoop is a closed circle.
    public static let rings: [RingSpec] = {
        let forward = Vec3(x: 0, y: 0, z: -1)
        let ground: [RingSpec] = [
            RingSpec(id: 1, center: Vec3(x: 0, y: 3.35, z: 14), normal: forward, radius: 3.0, thickness: 1.2),
            RingSpec(id: 2, center: Vec3(x: -16, y: 3.2, z: 18), normal: forward, radius: 2.85, thickness: 1.2),
            RingSpec(id: 3, center: Vec3(x: 16, y: 3.2, z: 10), normal: forward, radius: 2.85, thickness: 1.2),
        ]
        let launches = ramps.enumerated().map { index, ramp in
            let pose = RampPose.make(ramp)
            let climb = pose.climbDirection.normalized
            let center = pose.crest + climb * 9 + Vec3(x: 0, y: 1.6, z: 0)
            return RingSpec(id: index + 4, center: center, normal: climb, radius: 2.6, thickness: 1.8)
        }
        return ground + launches
    }()

    /// Horizontal forward for a yaw of 0 is world −Z, toward the middle of the arena from the spawn.
    public static func chaseForward(yawRadians: Double) -> Vec3 {
        Vec3(x: sin(yawRadians), y: 0, z: -cos(yawRadians))
    }

    /// Point the chase camera looks at: just above the car's origin, so the hood stays in frame.
    public static func chaseLookTarget(carPosition: Vec3) -> Vec3 {
        carPosition + Vec3(x: 0, y: 0.8, z: 0)
    }

    public static func chaseCameraPosition(carPosition: Vec3, yawRadians: Double) -> Vec3 {
        let forward = chaseForward(yawRadians: yawRadians)
        return carPosition - forward * chaseBack + Vec3(x: 0, y: chaseHeight, z: 0)
    }

    /// Height of the invisible perimeter walls. Taller than the biggest ramp launch, so a jump cannot clear them.
    public static let wallHeight: Double = 8
    /// Thick enough that a fast car cannot tunnel through in one physics step.
    public static let wallThickness: Double = 1
    /// The walls' inner faces sit at +-halfExtent, so the playable floor is exactly that square.
    public static let wallInnerFace: Double = halfExtent
    /// Slack past the outer wall face before a car counts as out of bounds.
    public static let outOfBoundsMargin: Double = 2
    /// Below this world Y the car has fallen off the world.
    public static let fallLimitY: Double = -5
    /// Width of the neon strip painted on the floor along each wall's inner face.
    public static let edgeStripWidth: Double = 0.12
    public static let edgeStripHeight: Double = 0.03

    public static let walls: [WallSpec] = {
        let offset = halfExtent + wallThickness / 2
        let span = halfExtent * 2 + wallThickness * 2
        let y = wallHeight / 2
        return [
            WallSpec(position: Vec3(x: 0, y: y, z: -offset), size: Vec3(x: span, y: wallHeight, z: wallThickness)),
            WallSpec(position: Vec3(x: 0, y: y, z: offset), size: Vec3(x: span, y: wallHeight, z: wallThickness)),
            WallSpec(position: Vec3(x: offset, y: y, z: 0), size: Vec3(x: wallThickness, y: wallHeight, z: span)),
            WallSpec(position: Vec3(x: -offset, y: y, z: 0), size: Vec3(x: wallThickness, y: wallHeight, z: span)),
        ]
    }()

    /// Flat neon strips on the floor just inside the walls, so the edge reads at night.
    public static let edgeStrips: [WallSpec] = {
        let offset = halfExtent - edgeStripWidth / 2
        let span = halfExtent * 2
        let y = edgeStripHeight / 2
        return [
            WallSpec(position: Vec3(x: 0, y: y, z: -offset), size: Vec3(x: span, y: edgeStripHeight, z: edgeStripWidth)),
            WallSpec(position: Vec3(x: 0, y: y, z: offset), size: Vec3(x: span, y: edgeStripHeight, z: edgeStripWidth)),
            WallSpec(position: Vec3(x: offset, y: y, z: 0), size: Vec3(x: edgeStripWidth, y: edgeStripHeight, z: span - edgeStripWidth * 2)),
            WallSpec(position: Vec3(x: -offset, y: y, z: 0), size: Vec3(x: edgeStripWidth, y: edgeStripHeight, z: span - edgeStripWidth * 2)),
        ]
    }()
}

/// Turns a ring's hole axis into a quaternion whose local −Z is that axis, so a circle drawn in local XY stands in the hole's plane.
public enum RingOrientation {
    public static func looking(along normal: Vec3) -> Quat {
        let axis = normal.normalized
        guard axis.length > 0 else { return .identity }
        let from = Vec3(x: 0, y: 0, z: -1)
        let dot = min(1, max(-1, from.dot(axis)))
        if dot > 0.999999 { return .identity }
        if dot < -0.999999 { return .axisAngle(axis: .yAxis, radians: .pi) }
        let cross = from.cross(axis)
        return Quat(x: cross.x, y: cross.y, z: cross.z, w: 1 + dot).normalized
    }
}

public struct RampPose: Equatable, Sendable {
    public var center: Vec3
    public var orientation: Quat
    /// Box size: width, thickness, length along the slope.
    public var size: Vec3
    /// Top of the driving surface where it meets the ground.
    public var lip: Vec3
    /// Top of the driving surface at the high end.
    public var crest: Vec3
    /// World direction of travel that climbs the slope. Not necessarily horizontal.
    public var climbDirection: Vec3

    public static let slabThickness = 0.32

    /// Positive pitch about +X raises local −Z, so the low lip is the local +Z end.
    /// The box center is lifted until that lip's top face sits on y = 0. The end face is then underground, and a car meets a flush surface instead of a step.
    public static func make(_ ramp: RampSpec, thickness: Double = slabThickness) -> RampPose {
        let angle = atan2(ramp.height, max(ramp.length, 0.001))
        let slabLength = (ramp.length * ramp.length + ramp.height * ramp.height).squareRoot()
        let pitch = Quat.axisAngle(axis: .xAxis, radians: angle)
        let yaw = Quat.axisAngle(axis: .yAxis, radians: ramp.yawRadians)
        let orientation = (yaw * pitch).normalized
        let localLip = Vec3(x: 0, y: thickness / 2, z: slabLength / 2)
        let localCrest = Vec3(x: 0, y: thickness / 2, z: -slabLength / 2)
        let rotatedLip = orientation.act(localLip)
        let center = Vec3(x: ramp.position.x, y: ramp.position.y - rotatedLip.y, z: ramp.position.z)
        return RampPose(
            center: center,
            orientation: orientation,
            size: Vec3(x: ramp.width, y: thickness, z: slabLength),
            lip: center + rotatedLip,
            crest: center + orientation.act(localCrest),
            climbDirection: orientation.act(Vec3(x: 0, y: 0, z: -1))
        )
    }

    public func contains(_ point: Vec3, margin: Double = 0) -> Bool {
        let local = orientation.inverse.act(point - center)
        return abs(local.x) <= size.x / 2 + margin
            && abs(local.y) <= size.y / 2 + margin
            && abs(local.z) <= size.z / 2 + margin
    }
}

extension WallSpec {
    public func contains(_ point: Vec3, margin: Double = 0) -> Bool {
        let delta = point - position
        return abs(delta.x) <= size.x / 2 + margin
            && abs(delta.y) <= size.y / 2 + margin
            && abs(delta.z) <= size.z / 2 + margin
    }
}

extension RingSpec {
    /// World Y of the bottom of the visual tube. Above the floor, the hoop is a closed circle.
    public var tubeBottomY: Double {
        center.y - radius - ArenaLayout.ringTubeRadius
    }
}

public enum GroundProbe {
    public static let maxDistance = 0.85
    public static let minimumNormalY = 0.35

    public struct Hit: Equatable, Sendable {
        public var distance: Double
        public var normalY: Double

        public init(distance: Double, normalY: Double) {
            self.distance = distance
            self.normalY = normalY
        }
    }

    public static func isGrounded(_ hits: [Hit]) -> Bool {
        hits.contains { hit in
            hit.distance >= 0 && hit.distance <= maxDistance && hit.normalY >= minimumNormalY
        }
    }
}
