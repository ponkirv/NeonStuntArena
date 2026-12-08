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
    public static let ringTubeRadius: Double = 0.16
    public static let spawnPosition = Vec3(x: 0, y: 0.55, z: 6)
    public static let spawnYawRadians: Double = 0

    public static let rings: [RingSpec] = [
        RingSpec(id: 1, center: Vec3(x: 0, y: 2.3, z: -14), normal: Vec3.zAxis, radius: 2.5, thickness: 2.0),
        RingSpec(id: 2, center: Vec3(x: 16, y: 2.3, z: -6), normal: Vec3.xAxis, radius: 2.4, thickness: 2.0),
        RingSpec(id: 3, center: Vec3(x: -16, y: 2.3, z: 10), normal: Vec3.xAxis, radius: 2.4, thickness: 2.0),
        RingSpec(id: 4, center: Vec3(x: 0, y: 2.6, z: -32), normal: Vec3.zAxis, radius: 2.7, thickness: 2.2),
        RingSpec(id: 5, center: Vec3(x: 22, y: 2.5, z: 14), normal: Vec3.zAxis, radius: 2.5, thickness: 2.1),
        RingSpec(id: 6, center: Vec3(x: -18, y: 2.7, z: 30), normal: Vec3.zAxis, radius: 2.8, thickness: 2.2),
    ]

    public static let ramps: [RampSpec] = [
        RampSpec(name: "kicker", position: Vec3(x: 0, y: 0, z: -22), yawRadians: 0, width: 5, length: 8, height: 1.6),
        RampSpec(name: "medium", position: Vec3(x: 14, y: 0, z: 4), yawRadians: .pi / 2, width: 7, length: 11, height: 2.8),
        RampSpec(name: "large", position: Vec3(x: -14, y: 0, z: 20), yawRadians: .pi, width: 9, length: 14, height: 4.4),
    ]

    public static let walls: [WallSpec] = {
        let height = 5.0
        let thickness = 1.5
        let span = halfExtent * 2 + thickness
        let y = height / 2
        return [
            WallSpec(position: Vec3(x: 0, y: y, z: -halfExtent), size: Vec3(x: span, y: height, z: thickness)),
            WallSpec(position: Vec3(x: 0, y: y, z: halfExtent), size: Vec3(x: span, y: height, z: thickness)),
            WallSpec(position: Vec3(x: halfExtent, y: y, z: 0), size: Vec3(x: thickness, y: height, z: span)),
            WallSpec(position: Vec3(x: -halfExtent, y: y, z: 0), size: Vec3(x: thickness, y: height, z: span)),
        ]
    }()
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
