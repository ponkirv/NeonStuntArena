import Testing
@testable import StuntCore

@Test func chainedLandingsMultiplyAndACrashBreaksTheCombo() {
    var session = GameSession()
    _ = play(rotationFlight(axis: .xAxis, radians: 2 * .pi, airtime: 1, steps: 24), session: &session)
    #expect(session.score == 4000)
    #expect(session.combo == 2)

    var second = rotationFlight(axis: .xAxis, radians: 2 * .pi, airtime: 1, steps: 24)
    second = second.map { sample in
        VehicleSample(
            time: sample.time + 2,
            position: sample.position,
            velocity: sample.velocity,
            orientation: sample.orientation,
            isGrounded: sample.isGrounded
        )
    }
    let outcomes = play(second, session: &session)
    let landing = outcomes.compactMap(\.landing).first
    #expect(landing?.comboMultiplierUsed == 2)
    #expect(landing?.pointsAwarded == 8000)
    #expect(session.score == 12_000)
    #expect(session.combo == 3)

    var crash = rotationFlight(axis: .zAxis, radians: .pi, airtime: 0.6, steps: 12)
    crash = crash.map { sample in
        VehicleSample(
            time: sample.time + 4,
            position: sample.position,
            velocity: sample.velocity,
            orientation: sample.orientation,
            isGrounded: sample.isGrounded
        )
    }
    let crashed = play(crash, session: &session).compactMap(\.landing).first
    #expect(crashed?.kind == .crash)
    #expect(crashed?.pointsAwarded == 0)
    #expect(session.score == 12_000)
    #expect(session.combo == 1)
}

@Test func comboCapsAtTheRuleMaximum() {
    var rules = Rules.standard
    rules.maxCombo = 3
    var session = GameSession(rules: rules)
    for jump in 0..<4 {
        let base = Double(jump) * 2
        _ = play([
            sample(time: base, grounded: true),
            sample(time: base, grounded: false),
            sample(time: base + 1, grounded: true),
        ], session: &session)
    }
    #expect(session.combo == 3)
    #expect(session.score == 1000 + 2000 + 3000 + 3000)
}

@Test func resetMidAirCancelsTheTrickWithoutTouchingScoreOrCombo() {
    var session = GameSession()
    _ = play(rotationFlight(axis: .xAxis, radians: 2 * .pi, airtime: 1, steps: 20), session: &session)
    let score = session.score
    let combo = session.combo

    _ = session.advance(sample: sample(time: 2, grounded: true), input: .idle, deltaTime: 0.05)
    _ = session.advance(sample: sample(time: 2, grounded: false), input: .idle, deltaTime: 0)
    var orientation = Quat.identity
    for index in 1...8 {
        orientation = orientation * Quat.axisAngle(axis: .xAxis, radians: degrees(40))
        _ = session.advance(
            sample: sample(time: 2 + Double(index) * 0.05, orientation: orientation, grounded: false),
            input: .idle,
            deltaTime: 0.05
        )
    }
    let reset = session.advance(
        sample: sample(time: 2.5, orientation: .identity, grounded: true),
        input: DriveInput(reset: true),
        deltaTime: 0.05
    )
    #expect(reset.landing == nil)
    #expect(reset.command.reset)
    #expect(session.score == score)
    #expect(session.combo == combo)

    let after = session.advance(
        sample: sample(time: 2.6, orientation: .identity, grounded: true),
        input: .idle,
        deltaTime: 0.1
    )
    #expect(after.landing == nil)
    #expect(session.score == score)
}

@Test func sessionResetClearsScoreComboBoostAndObjectives() {
    var session = GameSession()
    _ = play(rotationFlight(axis: .xAxis, radians: 2 * .pi, airtime: 1, steps: 16), session: &session)
    _ = session.advance(
        sample: sample(time: 2, position: ArenaLayout.rings[0].center, velocity: Vec3(x: 0, y: 0, z: -30), grounded: true),
        input: DriveInput(boost: true),
        deltaTime: 1
    )
    #expect(session.score > 0)
    #expect(session.boostFraction < 1)
    session.reset()
    #expect(session.score == 0)
    #expect(session.combo == 1)
    #expect(session.boostFraction == 1)
    #expect(session.collectedRingCount == 0)
    #expect(session.objectives.completed.isEmpty)
}
