import Testing
@testable import StuntCore

@Test func spawnDropDoesNotScoreCollectOrFinishObjectives() {
    let ring = RingSpec(id: 1, center: Vec3(x: 0, y: 1, z: 0), normal: .zAxis, radius: 4, thickness: 3)
    var session = GameSession(rings: [ring])

    _ = session.advance(
        sample: sample(time: 0, position: ring.center, velocity: Vec3(x: 0, y: -2, z: 0), grounded: false),
        input: .idle,
        deltaTime: 0.016
    )
    _ = session.advance(
        sample: sample(time: 0.6, position: ring.center, velocity: .zero, grounded: false),
        input: .idle,
        deltaTime: 0.6
    )
    let landed = session.advance(
        sample: sample(time: 0.7, position: .zero, grounded: true),
        input: .idle,
        deltaTime: 0.1
    )
    #expect(landed.landing == nil)
    #expect(session.score == 0)
    #expect(session.combo == 1)
    #expect(session.collectedRingCount == 0)
    #expect(!session.objectives.isComplete(.airtimeTwoSeconds))
    #expect(!session.objectives.isComplete(.collectAllRings))
    #expect(!session.isSettled)

    _ = session.advance(sample: sample(time: 0.85, grounded: true), input: .idle, deltaTime: 0.1)
    _ = session.advance(sample: sample(time: 1.0, grounded: false), input: .idle, deltaTime: 0.15)
    #expect(!session.isSettled)
    #expect(session.score == 0)

    _ = session.advance(
        sample: sample(time: 1.1, grounded: true),
        input: .idle,
        deltaTime: session.rules.settleGroundedDuration
    )
    #expect(session.isSettled)
    #expect(session.score == 0)
    #expect(session.combo == 1)
    #expect(session.collectedRingCount == 0)

    let away = Vec3(x: 0, y: 0, z: 30)
    _ = session.advance(sample: sample(time: 2, position: away, grounded: false), input: .idle, deltaTime: 0.05)
    let scored = session.advance(sample: sample(time: 2.6, position: away, grounded: true), input: .idle, deltaTime: 0.6)
    #expect(scored.landing?.pointsAwarded == 600)
    #expect(session.combo == 2)
    #expect(session.collectedRingCount == 0)
}

@Test func restartRearmsSettleSoAnotherDropDoesNotScore() {
    var session = GameSession()
    beginPlay(&session)
    _ = session.advance(sample: sample(time: 0, grounded: false), input: .idle, deltaTime: 0.05)
    _ = session.advance(sample: sample(time: 1, grounded: true), input: .idle, deltaTime: 1)
    #expect(session.score == 1000)

    session.reset()
    #expect(session.score == 0)
    #expect(session.combo == 1)
    #expect(!session.isSettled)

    _ = session.advance(sample: sample(time: 0, grounded: false), input: .idle, deltaTime: 0.016)
    let dropped = session.advance(sample: sample(time: 0.6, grounded: true), input: .idle, deltaTime: 0.6)
    #expect(dropped.landing == nil)
    #expect(session.score == 0)
    #expect(session.combo == 1)
}

@Test func uprightResetRearmsSettle() {
    var session = GameSession()
    beginPlay(&session)
    _ = session.advance(sample: sample(time: 0, grounded: false), input: .idle, deltaTime: 0.05)
    let reset = session.advance(
        sample: sample(time: 0.4, grounded: true),
        input: DriveInput(reset: true),
        deltaTime: 0.35
    )
    #expect(reset.landing == nil)
    #expect(!session.isSettled)
    #expect(session.score == 0)
    #expect(session.combo == 1)
}
