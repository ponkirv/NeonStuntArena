import Testing
@testable import StuntCore

@Test func positivePitchRaisesTheNose() {
    let pitched = Quat.axisAngle(axis: .xAxis, radians: .pi / 2)
    let forward = pitched.act(Vec3(x: 0, y: 0, z: -1))
    #expect(forward.y > 0.99)
    #expect(abs(forward.z) < 0.01)
}

@Test func halfTurnCountUses180DegreeIncrementsWithSlack() {
    let slack = 25 * Double.pi / 180
    #expect(FlipAccumulator.halfTurnCount(radians: 0, slackRadians: slack) == 0)
    #expect(FlipAccumulator.halfTurnCount(radians: degrees(150), slackRadians: slack) == 0)
    #expect(FlipAccumulator.halfTurnCount(radians: degrees(160), slackRadians: slack) == 1)
    #expect(FlipAccumulator.halfTurnCount(radians: degrees(180), slackRadians: slack) == 1)
    #expect(FlipAccumulator.halfTurnCount(radians: degrees(320), slackRadians: slack) == 1)
    #expect(FlipAccumulator.halfTurnCount(radians: degrees(340), slackRadians: slack) == 2)
    #expect(FlipAccumulator.halfTurnCount(radians: degrees(360), slackRadians: slack) == 2)
    #expect(FlipAccumulator.halfTurnCount(radians: degrees(540), slackRadians: slack) == 3)
    #expect(FlipAccumulator.halfTurnCount(radians: degrees(-360), slackRadians: slack) == 2)
}

@Test func integratedBackflipSurvivesReturningToTheSameOrientation() {
    var accumulator = FlipAccumulator()
    var orientation = Quat.identity
    let steps = 36
    let step = (2 * Double.pi) / Double(steps)
    for _ in 0..<steps {
        let next = orientation * Quat.axisAngle(axis: .xAxis, radians: step)
        accumulator.integrate(from: orientation, to: next)
        orientation = next
    }
    #expect(abs(accumulator.pitch - 2 * .pi) < 0.02)
    #expect(abs(accumulator.roll) < 0.02)
    let tricks = Scorer.tricks(pitch: accumulator.pitch, roll: accumulator.roll, rules: .standard)
    #expect(tricks == [LandedTrick(kind: .backflip, halfTurns: 2, points: 3000)])
}

@Test func oneSampleCannotCountATurnPast180Degrees() {
    var accumulator = FlipAccumulator()
    let spun = Quat.axisAngle(axis: .xAxis, radians: degrees(270))
    accumulator.integrate(from: .identity, to: spun)
    #expect(abs(accumulator.pitch) < degrees(100))
    #expect(FlipAccumulator.halfTurnCount(radians: accumulator.pitch, slackRadians: Rules.standard.halfTurnSlackRadians) == 0)
}

@Test func oppositeQuaternionDoesNotLookLikeASpin() {
    var accumulator = FlipAccumulator()
    let orientation = Quat.axisAngle(axis: Vec3(x: 0.2, y: 0.8, z: -0.3), radians: 1.2)
    let flipped = Quat(x: -orientation.x, y: -orientation.y, z: -orientation.z, w: -orientation.w)
    accumulator.integrate(from: orientation, to: flipped)
    #expect(abs(accumulator.pitch) < 1e-8)
    #expect(abs(accumulator.roll) < 1e-8)
}

@Test func yawDoesNotCreateAFlip() {
    var accumulator = FlipAccumulator()
    var orientation = Quat.identity
    let step = (2 * Double.pi) / 20
    for _ in 0..<20 {
        let next = orientation * Quat.axisAngle(axis: .yAxis, radians: step)
        accumulator.integrate(from: orientation, to: next)
        orientation = next
    }
    #expect(abs(accumulator.pitch) < 0.02)
    #expect(abs(accumulator.roll) < 0.02)
    #expect(Scorer.tricks(pitch: accumulator.pitch, roll: accumulator.roll, rules: .standard).isEmpty)
}

@Test func frontflipAndBarrelRollUseOppositeAxes() {
    let front = Scorer.tricks(pitch: -degrees(360), roll: 0, rules: .standard)
    #expect(front.map(\.kind) == [.frontflip])
    #expect(front.first?.halfTurns == 2)

    let barrel = Scorer.tricks(pitch: 0, roll: degrees(360), rules: .standard)
    #expect(barrel.map(\.kind) == [.barrelRoll])
    #expect(barrel.first?.halfTurns == 2)
    #expect(barrel.first?.points == 2400)
}

@Test func pitchAndRollInOneJumpAreBothAwarded() {
    let tricks = Scorer.tricks(pitch: degrees(360), roll: degrees(-180), rules: .standard)
    #expect(tricks.contains { $0.kind == .backflip && $0.halfTurns == 2 })
    #expect(tricks.contains { $0.kind == .barrelRoll && $0.halfTurns == 1 })
}

@Test func groundedRotationDoesNotAccumulate() {
    var session = GameSession()
    var orientation = Quat.identity
    var outcomes: [TickOutcome] = []
    outcomes.append(session.advance(sample: sample(time: 0, grounded: true), input: .idle, deltaTime: 0))
    for index in 1...12 {
        orientation = orientation * Quat.axisAngle(axis: .xAxis, radians: degrees(30))
        outcomes.append(session.advance(
            sample: sample(time: Double(index) * 0.05, orientation: orientation, grounded: true),
            input: .idle,
            deltaTime: 0.05
        ))
    }
    #expect(outcomes.allSatisfy { $0.landing == nil })
    #expect(session.score == 0)
    #expect(!session.objectives.isComplete(.landBackflip))
}
