import Testing
@testable import StuntCore

@Test func boostDrainsOnlyWhileHeldAndRefillsAfterRelease() {
    var meter = BoostMeter(fraction: 1, drainPerSecond: 0.5, refillPerSecond: 0.25)
    let draining = meter.advance(held: true, deltaTime: 1)
    #expect(draining)
    #expect(abs(meter.fraction - 0.5) < 1e-12)

    let emptied = meter.advance(held: true, deltaTime: 1)
    #expect(emptied)
    #expect(meter.fraction == 0)

    let heldEmpty = meter.advance(held: true, deltaTime: 1)
    #expect(!heldEmpty)
    #expect(meter.fraction == 0)

    let refilling = meter.advance(held: false, deltaTime: 1)
    #expect(!refilling)
    #expect(abs(meter.fraction - 0.25) < 1e-12)

    _ = meter.advance(held: false, deltaTime: 10)
    #expect(meter.fraction == 1)
}

@Test func negativeDeltaTimeDoesNotChangeTheMeter() {
    var meter = BoostMeter(fraction: 0.4, drainPerSecond: 1, refillPerSecond: 1)
    let held = meter.advance(held: true, deltaTime: -2)
    #expect(held)
    #expect(meter.fraction == 0.4)
    let released = meter.advance(held: false, deltaTime: -2)
    #expect(!released)
    #expect(meter.fraction == 0.4)
}

@Test func sessionBoostFeedsTheDriveCommand() {
    var rules = Rules.standard
    rules.boostDrainPerSecond = 0.5
    rules.boostRefillPerSecond = 0.2
    var session = GameSession(rules: rules)
    let draining = session.advance(
        sample: sample(time: 0, grounded: true),
        input: DriveInput(throttle: 1, boost: true),
        deltaTime: 1
    )
    #expect(draining.boostActive)
    #expect(draining.command.boostActive)
    #expect(draining.command.thrustMultiplier == VehicleTuning.standard.boostMultiplier)
    #expect(abs(session.boostFraction - 0.5) < 1e-12)

    let empty = session.advance(
        sample: sample(time: 1, grounded: true),
        input: DriveInput(boost: true),
        deltaTime: 1
    )
    #expect(empty.boostActive)
    #expect(session.boostFraction == 0)

    let heldEmpty = session.advance(
        sample: sample(time: 2, grounded: true),
        input: DriveInput(boost: true),
        deltaTime: 0.5
    )
    #expect(!heldEmpty.boostActive)
    #expect(heldEmpty.command.thrustMultiplier == 1)
    #expect(session.boostFraction == 0)

    let refilled = session.advance(
        sample: sample(time: 3, grounded: true),
        input: .idle,
        deltaTime: 1
    )
    #expect(!refilled.boostActive)
    #expect(abs(session.boostFraction - 0.2) < 1e-12)
}
