import Testing
@testable import StuntCore

@Test func groundControlsThrottleAndSteer() {
    let command = ControlMapping.command(
        input: DriveInput(throttle: 1, steer: -1, boost: true),
        isGrounded: true,
        boostActive: true
    )
    #expect(command.longitudinal == 1)
    #expect(command.steer == -1)
    #expect(command.pitch == 0)
    #expect(command.roll == 0)
    #expect(command.thrustMultiplier == VehicleTuning.standard.boostMultiplier)
}

@Test func airControlsPitchAndRollWithTheSameKeys() {
    let command = ControlMapping.command(
        input: DriveInput(throttle: 1, steer: 1),
        isGrounded: false,
        boostActive: false
    )
    #expect(command.longitudinal == 0)
    #expect(command.steer == 0)
    #expect(command.pitch == -1)
    #expect(command.roll == 1)
    #expect(command.thrustMultiplier == 1)

    let backflip = ControlMapping.command(
        input: DriveInput(throttle: -1, steer: -0.5),
        isGrounded: false,
        boostActive: false
    )
    #expect(backflip.pitch == 1)
    #expect(backflip.roll == -0.5)
}

@Test func inputIsClamped() {
    let command = ControlMapping.command(
        input: DriveInput(throttle: 4, steer: -3),
        isGrounded: true,
        boostActive: false
    )
    #expect(command.longitudinal == 1)
    #expect(command.steer == -1)
}

@Test func forceSignsMatchTheCarAxes() {
    var tuning = VehicleTuning.standard
    tuning.quadraticDrag = 0
    tuning.lateralGrip = 0
    tuning.downforce = 0
    tuning.steerSpeedForFullYaw = 6
    let command = DriveCommand(
        longitudinal: 1,
        steer: 1,
        pitch: 1,
        roll: 1,
        boostActive: false,
        thrustMultiplier: 1,
        reset: false
    )
    let moving = Vec3(x: 0, y: 0, z: -tuning.steerSpeedForFullYaw)
    let forces = VehicleDynamics.forces(
        command: command,
        velocity: moving,
        orientation: .identity,
        isGrounded: true,
        tuning: tuning
    )
    #expect(forces.forwardNewtons == tuning.engineForce)
    #expect(forces.torqueX > 0)
    #expect(forces.torqueY < 0)
    #expect(forces.torqueZ < 0)
}

@Test func steerWorksWhileStoppedAndReachesFullLockWithSpeed() {
    var tuning = VehicleTuning.standard
    tuning.quadraticDrag = 0
    let steer = DriveCommand(longitudinal: 0, steer: 1, pitch: 0, roll: 0, boostActive: false, thrustMultiplier: 1, reset: false)
    let stopped = VehicleDynamics.forces(
        command: steer,
        velocity: .zero,
        orientation: .identity,
        isGrounded: true,
        tuning: tuning
    )
    let restTorque = abs(stopped.torqueY)
    #expect(abs(restTorque - tuning.yawTorque * tuning.steerAuthorityAtRest) < 1e-6)
    #expect(restTorque > VehicleTuning.resistingYawMoment(tuning))

    let rolling = VehicleDynamics.forces(
        command: steer,
        velocity: Vec3(x: 0, y: 0, z: -tuning.steerSpeedForFullYaw),
        orientation: .identity,
        isGrounded: true,
        tuning: tuning
    )
    #expect(abs(rolling.torqueY + tuning.yawTorque) < 1e-6)

    let reversing = VehicleDynamics.forces(
        command: steer,
        velocity: Vec3(x: 0, y: 0, z: tuning.steerSpeedForFullYaw),
        orientation: .identity,
        isGrounded: true,
        tuning: tuning
    )
    #expect(abs(reversing.torqueY - tuning.yawTorque) < 1e-6)

    let airBoost = VehicleDynamics.forces(
        command: DriveCommand(longitudinal: 0, steer: 0, pitch: 1, roll: 0, boostActive: true, thrustMultiplier: tuning.boostMultiplier, reset: false),
        velocity: .zero,
        orientation: .identity,
        isGrounded: false,
        tuning: tuning
    )
    #expect(airBoost.forwardNewtons == tuning.airBoostForce)
    #expect(airBoost.torqueX == tuning.pitchTorque)
    #expect(airBoost.worldY == 0)
}

@Test func dragAndGripOpposeSlide() {
    var tuning = VehicleTuning.standard
    tuning.quadraticDrag = 2
    tuning.lateralGrip = 100
    tuning.downforce = 50
    tuning.uprightTorque = 0
    let forces = VehicleDynamics.forces(
        command: DriveCommand(longitudinal: 0, steer: 0, pitch: 0, roll: 0, boostActive: false, thrustMultiplier: 1, reset: false),
        velocity: Vec3(x: 5, y: 0, z: 0),
        orientation: .identity,
        isGrounded: true,
        tuning: tuning
    )
    #expect(forces.worldX < 0)
    #expect(forces.worldY == -50)

    let airborne = VehicleDynamics.forces(
        command: DriveCommand(longitudinal: 0, steer: 0, pitch: 0, roll: 0, boostActive: false, thrustMultiplier: 1, reset: false),
        velocity: Vec3(x: 5, y: 0, z: 0),
        orientation: .identity,
        isGrounded: false,
        tuning: tuning
    )
    #expect(abs(airborne.worldX - (-2 * 5 * 5)) < 1e-9)
    #expect(airborne.worldY == 0)
}

@Test func extremeSpeedDragOverpowersTheEngine() {
    let tuning = VehicleTuning.standard
    let command = DriveCommand(
        longitudinal: 1,
        steer: 0,
        pitch: 0,
        roll: 0,
        boostActive: false,
        thrustMultiplier: 1,
        reset: false
    )
    let forces = VehicleDynamics.forces(
        command: command,
        velocity: Vec3(x: 0, y: 0, z: -100),
        orientation: .identity,
        isGrounded: true,
        tuning: tuning
    )
    let forward = Vec3(x: 0, y: 0, z: -1)
    let world = Vec3(x: forces.worldX, y: forces.worldY, z: forces.worldZ)
    let net = forces.forwardNewtons + world.dot(forward)
    #expect(net < 0)
}

@Test func uprightTorqueRollsAGroundedCarBackAndLeavesARoofLandingAlone() {
    let tilted = Quat.axisAngle(axis: .zAxis, radians: 0.4)
    let up = tilted.act(.yAxis)
    let forces = VehicleDynamics.forces(
        command: DriveCommand(longitudinal: 0, steer: 0, pitch: 0, roll: 0, boostActive: false, thrustMultiplier: 1, reset: false),
        velocity: .zero,
        orientation: tilted,
        isGrounded: true
    )
    let torque = Vec3(x: forces.worldTorqueX, y: forces.worldTorqueY, z: forces.worldTorqueZ)
    #expect(torque.length > 0)
    let corrected = Quat.axisAngle(axis: torque.normalized, radians: 0.05) * tilted
    #expect(corrected.act(.yAxis).y > up.y)

    let roof = Quat.axisAngle(axis: .zAxis, radians: .pi)
    let crashed = VehicleDynamics.forces(
        command: DriveCommand(longitudinal: 0, steer: 0, pitch: 0, roll: 0, boostActive: false, thrustMultiplier: 1, reset: false),
        velocity: .zero,
        orientation: roof,
        isGrounded: true
    )
    #expect(crashed.worldTorqueX == 0)
    #expect(crashed.worldTorqueY == 0)
    #expect(crashed.worldTorqueZ == 0)
}

@Test func reverseSteeringBacksTowardTheSteeredSide() {
    let tuning = VehicleTuning.standard
    func yaw(steer: Double, longitudinal: Double, forwardSpeed: Double) -> Double {
        VehicleDynamics.forces(
            command: DriveCommand(longitudinal: longitudinal, steer: steer, pitch: 0, roll: 0, boostActive: false, thrustMultiplier: 1, reset: false),
            velocity: Vec3(x: 0, y: 0, z: -forwardSpeed),
            orientation: .identity,
            isGrounded: true,
            tuning: tuning
        ).torqueY
    }
    // Forward + left yaws the nose left (positive Y), reverse + left yaws it right.
    #expect(yaw(steer: -1, longitudinal: 1, forwardSpeed: 10) > 0)
    #expect(yaw(steer: -1, longitudinal: -1, forwardSpeed: -5) < 0)
    #expect(yaw(steer: 1, longitudinal: -1, forwardSpeed: -5) > 0)
    // Holding S from a standstill already steers like reverse.
    #expect(yaw(steer: -1, longitudinal: -1, forwardSpeed: 0) < 0)
    // Braking while still rolling forward keeps forward steering.
    #expect(yaw(steer: -1, longitudinal: -1, forwardSpeed: 6) > 0)
}
