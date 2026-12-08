import Testing
@testable import StuntCore

@Test func clean360BackflipAwardsAirtimeAndTwoHalfTurns() {
    var session = GameSession()
    let outcomes = play(rotationFlight(axis: .xAxis, radians: 2 * .pi, airtime: 1, steps: 36), session: &session)
    let landing = outcomes.compactMap(\.landing).first
    #expect(landing?.kind == .clean)
    #expect(landing?.tricks == [LandedTrick(kind: .backflip, halfTurns: 2, points: 3000)])
    #expect(landing?.airtimePoints == 1000)
    #expect(landing?.pointsAwarded == 4000)
    #expect(landing?.comboMultiplierUsed == 1)
    #expect(landing?.comboAfter == 2)
    #expect(session.score == 4000)
    #expect(session.combo == 2)
    #expect(abs((landing?.airtime ?? 0) - 1) < 1e-9)
}

@Test func upsideDown180DoesNotScoreAndIsACrash() {
    var session = GameSession()
    let outcomes = play(rotationFlight(axis: .xAxis, radians: .pi, airtime: 0.8, steps: 18), session: &session)
    let landing = outcomes.compactMap(\.landing).first
    #expect(landing?.kind == .crash)
    #expect(landing?.tricks.contains { $0.kind == .backflip && $0.halfTurns == 1 } == true)
    #expect(landing?.pointsAwarded == 0)
    #expect(session.score == 0)
    #expect(session.combo == 1)
    #expect(!session.objectives.isComplete(.landBackflip))
}

@Test func landingThresholds() {
    let rules = Rules.standard
    #expect(Scorer.landingKind(upDot: 0.5, rules: rules) == .clean)
    #expect(Scorer.landingKind(upDot: 0.49, rules: rules) == .awkward)
    #expect(Scorer.landingKind(upDot: 0, rules: rules) == .awkward)
    #expect(Scorer.landingKind(upDot: -0.01, rules: rules) == .crash)
    #expect(Scorer.landingKind(upDot: 1, rules: rules) == .clean)
}

@Test func awkwardLandingScoresNothingAndKeepsCombo() {
    var session = GameSession()
    _ = play(rotationFlight(axis: .xAxis, radians: 2 * .pi, airtime: 1, steps: 24), session: &session)
    #expect(session.combo == 2)
    let score = session.score

    var orientation = Quat.identity
    var samples = [sample(time: 2, grounded: true), sample(time: 2, grounded: false)]
    let tilt = degrees(70)
    let steps = 10
    for index in 1...steps {
        orientation = orientation * Quat.axisAngle(axis: .zAxis, radians: tilt / Double(steps))
        samples.append(sample(
            time: 2 + 0.6 * Double(index) / Double(steps),
            orientation: orientation,
            grounded: index == steps
        ))
    }
    let outcomes = play(samples, session: &session)
    let landing = outcomes.compactMap(\.landing).first
    #expect(landing?.kind == .awkward)
    #expect(landing?.pointsAwarded == 0)
    #expect(session.score == score)
    #expect(session.combo == 2)
}

@Test func airtimeOnlyLandingScoresAndTinyHopsDoNot() {
    var session = GameSession()
    let hop = play([
        sample(time: 0, grounded: true),
        sample(time: 0, grounded: false),
        sample(time: 0.1, grounded: true),
    ], session: &session)
    #expect(hop.compactMap(\.landing).first?.pointsAwarded == 0)
    #expect(session.combo == 1)

    let float = play([
        sample(time: 1, grounded: true),
        sample(time: 1, grounded: false),
        sample(time: 1.5, grounded: true),
    ], session: &session)
    let landing = float.compactMap(\.landing).first
    #expect(landing?.airtimePoints == 500)
    #expect(landing?.tricks.isEmpty == true)
    #expect(landing?.pointsAwarded == 500)
    #expect(session.combo == 2)
}

@Test func fastFlipStillScoresWhenAirtimeIsTooShortForAirPoints() {
    var session = GameSession()
    let outcomes = play(
        rotationFlight(axis: .xAxis, radians: 2 * .pi, airtime: 0.2, steps: 20),
        session: &session
    )
    let landing = outcomes.compactMap(\.landing).first
    #expect(landing?.airtimePoints == 0)
    #expect(landing?.tricks.first?.kind == .backflip)
    #expect(landing?.pointsAwarded == 3000)
}

@Test func frontflipDoesNotSatisfyTheBackflipObjective() {
    var session = GameSession()
    _ = play(rotationFlight(axis: .xAxis, radians: -2 * .pi, airtime: 1, steps: 24), session: &session)
    #expect(session.score > 0)
    #expect(!session.objectives.isComplete(.landBackflip))
}

@Test func outOfOrderSampleDoesNotInventAFlip() {
    var session = GameSession()
    _ = session.advance(sample: sample(time: 3, orientation: .identity, grounded: false), input: .idle, deltaTime: 0.1)
    let spun = Quat.axisAngle(axis: .xAxis, radians: .pi)
    let outcome = session.advance(
        sample: sample(time: 1, orientation: spun, grounded: true),
        input: .idle,
        deltaTime: 0.1
    )
    #expect(outcome.landing == nil)
    #expect(session.score == 0)
}
