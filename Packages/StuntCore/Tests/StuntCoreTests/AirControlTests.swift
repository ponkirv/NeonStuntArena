import Testing
@testable import StuntCore

private func command(pitch: Double = 0, roll: Double = 0, boost: Bool) -> DriveCommand {
    DriveCommand(
        longitudinal: 0,
        steer: 0,
        pitch: pitch,
        roll: roll,
        boostActive: boost,
        thrustMultiplier: boost ? VehicleTuning.standard.boostMultiplier : 1,
        reset: false
    )
}

private func airForces(_ command: DriveCommand) -> WorldForces {
    VehicleDynamics.forces(command: command, velocity: .zero, orientation: .identity, isGrounded: false)
}

@Test func airPitchAndRollWithoutBoostAreAFifthOfTheBoostedTorque() {
    let tuning = VehicleTuning.standard
    #expect(tuning.airControlWithoutBoost == 0.2)
    #expect(tuning.airControlWithBoost == 1)

    let boosted = airForces(command(pitch: 1, roll: 1, boost: true))
    let plain = airForces(command(pitch: 1, roll: 1, boost: false))
    #expect(boosted.torqueX == tuning.pitchTorque)
    #expect(boosted.torqueZ == -tuning.rollTorque)
    #expect(abs(plain.torqueX / boosted.torqueX - 0.2) < 1e-12)
    #expect(abs(plain.torqueZ / boosted.torqueZ - 0.2) < 1e-12)

    let nosedown = airForces(command(pitch: -1, boost: false))
    #expect(nosedown.torqueX < 0)
    #expect(abs(nosedown.torqueX + 0.2 * tuning.pitchTorque) < 1e-9)
}

@Test func groundTorqueIgnoresTheAirAuthority() {
    let tuning = VehicleTuning.standard
    for boost in [false, true] {
        let forces = VehicleDynamics.forces(
            command: command(pitch: 1, roll: 1, boost: boost),
            velocity: .zero,
            orientation: .identity,
            isGrounded: true
        )
        #expect(forces.torqueX == tuning.pitchTorque)
        #expect(forces.torqueZ == -tuning.rollTorque)
    }
    let steer = DriveCommand(longitudinal: 0, steer: 1, pitch: 0, roll: 0, boostActive: false, thrustMultiplier: 1, reset: false)
    let grounded = VehicleDynamics.forces(command: steer, velocity: Vec3(x: 0, y: 0, z: -20), orientation: .identity, isGrounded: true)
    #expect(abs(grounded.torqueY + tuning.yawTorque) < 1e-9)
}

@Test func anEmptyBoostMeterGivesOnlyTheReducedAirAuthority() {
    var rules = Rules.standard
    rules.boostDrainPerSecond = 1
    rules.boostRefillPerSecond = 0
    var session = GameSession(rules: rules)
    let backflip = DriveInput(throttle: -1, boost: true)
    let tuning = VehicleTuning.standard

    let charged = session.advance(sample: sample(time: 0, grounded: false), input: backflip, deltaTime: 1)
    #expect(charged.boostActive)
    #expect(charged.forces.torqueX == tuning.pitchTorque)

    let drained = session.advance(sample: sample(time: 1, grounded: false), input: backflip, deltaTime: 1)
    #expect(!drained.boostActive)
    #expect(abs(drained.forces.torqueX - 0.2 * tuning.pitchTorque) < 1e-9)
}

@Test func releasedFlipsWindDownFasterThanHeldOnes() {
    let tuning = VehicleTuning.standard
    let held = VehicleDynamics.angularDamping(isGrounded: false, rotationInputHeld: true)
    let idle = VehicleDynamics.angularDamping(isGrounded: false, rotationInputHeld: false)
    #expect(held == tuning.airborneAngularDamping)
    #expect(idle == tuning.airborneIdleAngularDamping)
    #expect(idle > held)
    #expect(VehicleDynamics.angularDamping(isGrounded: true, rotationInputHeld: false) == tuning.groundedAngularDamping)
    #expect(VehicleDynamics.angularDamping(isGrounded: true, rotationInputHeld: true) == tuning.groundedAngularDamping)
}
