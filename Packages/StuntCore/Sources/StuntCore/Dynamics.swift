public struct DriveInput: Equatable, Sendable {
    /// +1 is throttle (W / up), −1 is brake and reverse (S / down).
    public var throttle: Double
    /// +1 steers right (D / right arrow).
    public var steer: Double
    public var boost: Bool
    public var reset: Bool

    public init(throttle: Double = 0, steer: Double = 0, boost: Bool = false, reset: Bool = false) {
        self.throttle = throttle
        self.steer = steer
        self.boost = boost
        self.reset = reset
    }

    public static let idle = DriveInput()
}

public struct DriveCommand: Equatable, Sendable {
    public var longitudinal: Double
    public var steer: Double
    /// +1 pitches the nose up (backflip).
    public var pitch: Double
    /// +1 rolls right.
    public var roll: Double
    public var boostActive: Bool
    public var thrustMultiplier: Double
    public var reset: Bool

    public init(
        longitudinal: Double,
        steer: Double,
        pitch: Double,
        roll: Double,
        boostActive: Bool,
        thrustMultiplier: Double,
        reset: Bool
    ) {
        self.longitudinal = longitudinal
        self.steer = steer
        self.pitch = pitch
        self.roll = roll
        self.boostActive = boostActive
        self.thrustMultiplier = thrustMultiplier
        self.reset = reset
    }
}

public struct WorldForces: Equatable, Sendable {
    /// Newtons along the car's forward axis (−Z). Positive moves forward.
    public var forwardNewtons: Double
    /// Torque about local +X (positive raises the nose), +Y, and +Z.
    public var torqueX: Double
    public var torqueY: Double
    public var torqueZ: Double
    public var worldX: Double
    public var worldY: Double
    public var worldZ: Double
    /// World-space righting torque, newton-meters.
    public var worldTorqueX: Double
    public var worldTorqueY: Double
    public var worldTorqueZ: Double

    public init(
        forwardNewtons: Double = 0,
        torqueX: Double = 0,
        torqueY: Double = 0,
        torqueZ: Double = 0,
        worldX: Double = 0,
        worldY: Double = 0,
        worldZ: Double = 0,
        worldTorqueX: Double = 0,
        worldTorqueY: Double = 0,
        worldTorqueZ: Double = 0
    ) {
        self.forwardNewtons = forwardNewtons
        self.torqueX = torqueX
        self.torqueY = torqueY
        self.torqueZ = torqueZ
        self.worldX = worldX
        self.worldY = worldY
        self.worldZ = worldZ
        self.worldTorqueX = worldTorqueX
        self.worldTorqueY = worldTorqueY
        self.worldTorqueZ = worldTorqueZ
    }
}

public enum ControlMapping {
    public static func command(
        input: DriveInput,
        isGrounded: Bool,
        boostActive: Bool,
        tuning: VehicleTuning = .standard
    ) -> DriveCommand {
        let throttle = clampUnit(input.throttle)
        let steer = clampUnit(input.steer)
        let multiplier = boostActive ? tuning.boostMultiplier : 1
        if isGrounded {
            return DriveCommand(
                longitudinal: throttle,
                steer: steer,
                pitch: 0,
                roll: 0,
                boostActive: boostActive,
                thrustMultiplier: multiplier,
                reset: input.reset
            )
        }
        return DriveCommand(
            longitudinal: 0,
            steer: 0,
            pitch: -throttle,
            roll: steer,
            boostActive: boostActive,
            thrustMultiplier: multiplier,
            reset: input.reset
        )
    }

    private static func clampUnit(_ value: Double) -> Double {
        min(1, max(-1, value))
    }
}

public enum VehicleDynamics {
    /// Forward speed (m/s) below which a held S counts as backing up for steering.
    public static let reverseSteerDeadband: Double = 0.5

    /// Spin damping for the body: grounded, in the air while flipping, or in the air with no rotation key held.
    public static func angularDamping(isGrounded: Bool, rotationInputHeld: Bool, tuning: VehicleTuning = .standard) -> Double {
        if isGrounded { return tuning.groundedAngularDamping }
        return rotationInputHeld ? tuning.airborneAngularDamping : tuning.airborneIdleAngularDamping
    }

    public static func forces(
        command: DriveCommand,
        velocity: Vec3,
        orientation: Quat,
        isGrounded: Bool,
        tuning: VehicleTuning = .standard
    ) -> WorldForces {
        let forward = orientation.act(Vec3(x: 0, y: 0, z: -1))
        let right = orientation.act(Vec3.xAxis)
        let up = orientation.act(Vec3.yAxis)
        let forwardSpeed = velocity.dot(forward)

        var forwardNewtons = 0.0
        if isGrounded {
            if command.longitudinal >= 0 {
                forwardNewtons = command.longitudinal * tuning.engineForce * command.thrustMultiplier
            } else {
                forwardNewtons = command.longitudinal * tuning.brakeForce
            }
        } else if command.boostActive {
            forwardNewtons = tuning.airBoostForce
        }

        let speedScale = min(1, abs(forwardSpeed) / max(tuning.steerSpeedForFullYaw, 0.001))
        let steerAuthority = min(1, max(0, tuning.steerAuthorityAtRest + (1 - tuning.steerAuthorityAtRest) * speedScale))
        // Backing up turns the nose the other way, like a real car: S+A backs toward the car's left.
        let reversing = forwardSpeed < -VehicleDynamics.reverseSteerDeadband
            || (abs(forwardSpeed) <= VehicleDynamics.reverseSteerDeadband && command.longitudinal < 0)
        let travelSign: Double = reversing ? -1 : 1
        let torqueY = isGrounded ? -command.steer * travelSign * tuning.yawTorque * steerAuthority : 0
        // In the air, boost (with a charged meter: the session only reports boostActive then) restores full
        // pitch and roll authority. Without it the car only nudges.
        let airAuthority = isGrounded ? 1 : (command.boostActive ? tuning.airControlWithBoost : tuning.airControlWithoutBoost)
        let torqueX = command.pitch * tuning.pitchTorque * airAuthority
        let torqueZ = -command.roll * tuning.rollTorque * airAuthority

        var world = Vec3.zero
        let speed = velocity.length
        if tuning.quadraticDrag > 0, speed > 1e-4 {
            world = world + velocity * (-tuning.quadraticDrag * speed)
        }
        if isGrounded {
            let lateral = velocity.dot(right)
            world = world + right * (-tuning.lateralGrip * lateral)
            world = world + Vec3(x: 0, y: -tuning.downforce, z: 0)
        }

        var worldTorque = Vec3.zero
        if isGrounded, up.y >= tuning.uprightMinimumUpDot {
            worldTorque = up.cross(Vec3.yAxis) * tuning.uprightTorque
        }

        return WorldForces(
            forwardNewtons: forwardNewtons,
            torqueX: torqueX,
            torqueY: torqueY,
            torqueZ: torqueZ,
            worldX: world.x,
            worldY: world.y,
            worldZ: world.z,
            worldTorqueX: worldTorque.x,
            worldTorqueY: worldTorque.y,
            worldTorqueZ: worldTorque.z
        )
    }
}
