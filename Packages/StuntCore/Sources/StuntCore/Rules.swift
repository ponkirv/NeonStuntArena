/// Scoring, trick, combo, objective, and boost rules. Physics feel lives in `VehicleTuning`.
public struct Rules: Equatable, Sendable {
    public var airtimePointsPerSecond: Int
    public var backflipPointsPerHalfTurn: Int
    public var frontflipPointsPerHalfTurn: Int
    public var barrelRollPointsPerHalfTurn: Int
    /// Hops shorter than this earn no airtime points. Flips still count.
    public var minimumAirtimeToScore: Double
    /// A rotation counts as the next 180° once it is within this many radians of that multiple.
    public var halfTurnSlackRadians: Double
    /// `up · worldUp` at or above this is a clean landing.
    public var cleanLandingUpDot: Double
    /// `up · worldUp` below this is a crash. Sideways landings sit between the two thresholds.
    public var crashUpDot: Double
    public var maxCombo: Int
    public var boostDrainPerSecond: Double
    public var boostRefillPerSecond: Double
    public var airtimeObjectiveSeconds: Double
    public var speedObjectiveMPH: Double
    /// Seconds the car must stay on the ground after spawn or a reset before score, combo, rings, and objectives count.
    public var settleGroundedDuration: Double

    public init(
        airtimePointsPerSecond: Int = 1000,
        backflipPointsPerHalfTurn: Int = 1500,
        frontflipPointsPerHalfTurn: Int = 1500,
        barrelRollPointsPerHalfTurn: Int = 1200,
        minimumAirtimeToScore: Double = 0.25,
        halfTurnSlackRadians: Double = 25 * .pi / 180,
        cleanLandingUpDot: Double = 0.5,
        crashUpDot: Double = 0,
        maxCombo: Int = 10,
        boostDrainPerSecond: Double = 0.34,
        boostRefillPerSecond: Double = 0.12,
        airtimeObjectiveSeconds: Double = 2,
        speedObjectiveMPH: Double = 60,
        settleGroundedDuration: Double = 0.45
    ) {
        self.airtimePointsPerSecond = airtimePointsPerSecond
        self.backflipPointsPerHalfTurn = backflipPointsPerHalfTurn
        self.frontflipPointsPerHalfTurn = frontflipPointsPerHalfTurn
        self.barrelRollPointsPerHalfTurn = barrelRollPointsPerHalfTurn
        self.minimumAirtimeToScore = minimumAirtimeToScore
        self.halfTurnSlackRadians = halfTurnSlackRadians
        self.cleanLandingUpDot = cleanLandingUpDot
        self.crashUpDot = crashUpDot
        self.maxCombo = maxCombo
        self.boostDrainPerSecond = boostDrainPerSecond
        self.boostRefillPerSecond = boostRefillPerSecond
        self.airtimeObjectiveSeconds = airtimeObjectiveSeconds
        self.speedObjectiveMPH = speedObjectiveMPH
        self.settleGroundedDuration = settleGroundedDuration
    }

    public static let standard = Rules()
}

/// Forces and body numbers the renderer applies. Signs are part of the contract
/// tested in `VehicleDynamics`.
public struct VehicleTuning: Equatable, Sendable {
    public var mass: Double
    public var inertiaX: Double
    public var inertiaY: Double
    public var inertiaZ: Double
    public var engineForce: Double
    public var brakeForce: Double
    public var airBoostForce: Double
    public var boostMultiplier: Double
    public var yawTorque: Double
    public var pitchTorque: Double
    public var rollTorque: Double
    /// Forward speed (m/s) at which steer reaches full yaw torque.
    public var steerSpeedForFullYaw: Double
    /// Share of full yaw torque available while stopped. Speed raises it to 1.
    public var steerAuthorityAtRest: Double
    /// Physics-material friction of the chassis. Combined with the road, this is what yaw has to overcome.
    public var chassisStaticFriction: Double
    public var chassisDynamicFriction: Double
    public var surfaceStaticFriction: Double
    public var surfaceDynamicFriction: Double
    public var quadraticDrag: Double
    public var lateralGrip: Double
    public var downforce: Double
    public var uprightTorque: Double
    /// Grounded righting turns off at or below this `up · worldUp`, so a roof landing stays a roof landing.
    public var uprightMinimumUpDot: Double
    public var linearDamping: Double
    public var groundedAngularDamping: Double
    public var airborneAngularDamping: Double
    /// Extra spin damping in the air while no pitch or roll key is held, so a released flip winds down.
    public var airborneIdleAngularDamping: Double
    /// Share of pitch and roll torque available in the air without boost. Boost plus a charged meter gives the with-boost share.
    public var airControlWithoutBoost: Double
    public var airControlWithBoost: Double
    /// Collision box around the chassis, meters. +Z is the car's rear (forward is −Z).
    public var chassisSize: Vec3

    public init(
        mass: Double = 900,
        inertiaX: Double = 520,
        inertiaY: Double = 980,
        inertiaZ: Double = 260,
        engineForce: Double = 16_000,
        brakeForce: Double = 22_000,
        airBoostForce: Double = 8_000,
        boostMultiplier: Double = 1.75,
        yawTorque: Double = 20_000,
        pitchTorque: Double = 16_000,
        rollTorque: Double = 14_000,
        steerSpeedForFullYaw: Double = 8,
        steerAuthorityAtRest: Double = 0.85,
        chassisStaticFriction: Double = 0.25,
        chassisDynamicFriction: Double = 0.18,
        surfaceStaticFriction: Double = 0.35,
        surfaceDynamicFriction: Double = 0.28,
        quadraticDrag: Double = 14,
        lateralGrip: Double = 4_500,
        downforce: Double = 2_000,
        uprightTorque: Double = 9_000,
        uprightMinimumUpDot: Double = 0.25,
        linearDamping: Double = 0.12,
        groundedAngularDamping: Double = 2.0,
        airborneAngularDamping: Double = 0.35,
        airborneIdleAngularDamping: Double = 0.8,
        airControlWithoutBoost: Double = 0.2,
        airControlWithBoost: Double = 1.0,
        chassisSize: Vec3 = Vec3(x: 1.85, y: 0.72, z: 4.15)
    ) {
        self.mass = mass
        self.inertiaX = inertiaX
        self.inertiaY = inertiaY
        self.inertiaZ = inertiaZ
        self.engineForce = engineForce
        self.brakeForce = brakeForce
        self.airBoostForce = airBoostForce
        self.boostMultiplier = boostMultiplier
        self.yawTorque = yawTorque
        self.pitchTorque = pitchTorque
        self.rollTorque = rollTorque
        self.steerSpeedForFullYaw = steerSpeedForFullYaw
        self.steerAuthorityAtRest = steerAuthorityAtRest
        self.chassisStaticFriction = chassisStaticFriction
        self.chassisDynamicFriction = chassisDynamicFriction
        self.surfaceStaticFriction = surfaceStaticFriction
        self.surfaceDynamicFriction = surfaceDynamicFriction
        self.quadraticDrag = quadraticDrag
        self.lateralGrip = lateralGrip
        self.downforce = downforce
        self.uprightTorque = uprightTorque
        self.uprightMinimumUpDot = uprightMinimumUpDot
        self.linearDamping = linearDamping
        self.groundedAngularDamping = groundedAngularDamping
        self.airborneAngularDamping = airborneAngularDamping
        self.airborneIdleAngularDamping = airborneIdleAngularDamping
        self.airControlWithoutBoost = airControlWithoutBoost
        self.airControlWithBoost = airControlWithBoost
        self.chassisSize = chassisSize
    }

    public static let standard = VehicleTuning()

    /// Yaw moment the contact patch can resist, using the larger of the two frictions
    /// and a patch radius of 0.4 times the chassis diagonal. Steering torque has to beat this.
    public static func resistingYawMoment(_ tuning: VehicleTuning) -> Double {
        let normal = tuning.mass * 9.81 + max(0, tuning.downforce)
        let diagonal = (tuning.chassisSize.x * tuning.chassisSize.x + tuning.chassisSize.z * tuning.chassisSize.z).squareRoot()
        let patchRadius = 0.4 * diagonal
        let friction = max(tuning.chassisStaticFriction, tuning.surfaceStaticFriction)
        return friction * normal * patchRadius
    }
}
