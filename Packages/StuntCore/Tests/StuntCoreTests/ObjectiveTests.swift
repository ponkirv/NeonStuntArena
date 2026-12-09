import Testing
@testable import StuntCore

@Test func speedObjectiveCompletesAt60MilesPerHour() {
    var session = GameSession()
    beginPlay(&session)
    let exactly = Units.metersPerSecond(milesPerHour: 60)
    let under = session.advance(
        sample: sample(time: 0, velocity: Vec3(x: 0, y: 0, z: -(exactly * 0.99)), grounded: true),
        input: .idle,
        deltaTime: 0.016
    )
    #expect(under.speedMPH < 60)
    #expect(!session.objectives.isComplete(.reach60MPH))

    _ = session.advance(
        sample: sample(time: 0.1, velocity: Vec3(x: 0, y: 0, z: -exactly), grounded: true),
        input: .idle,
        deltaTime: 0.1
    )
    #expect(session.objectives.isComplete(.reach60MPH))
    #expect(abs(Units.milesPerHour(metersPerSecond: exactly) - 60) < 1e-9)
}

@Test func airtimeObjectiveCompletesWhileStillAirborne() {
    var session = GameSession()
    beginPlay(&session)
    _ = session.advance(sample: sample(time: 0, grounded: true), input: .idle, deltaTime: 0)
    _ = session.advance(sample: sample(time: 0, grounded: false), input: .idle, deltaTime: 0)
    _ = session.advance(sample: sample(time: 1.9, grounded: false), input: .idle, deltaTime: 1.9)
    #expect(!session.objectives.isComplete(.airtimeTwoSeconds))
    _ = session.advance(sample: sample(time: 2, grounded: false), input: .idle, deltaTime: 0.1)
    #expect(session.objectives.isComplete(.airtimeTwoSeconds))
    #expect(session.score == 0)
}

@Test func crashingAfterTwoSecondsStillKeepsTheAirtimeObjective() {
    var session = GameSession()
    let outcomes = play(rotationFlight(axis: .xAxis, radians: .pi, airtime: 2.1, steps: 16), session: &session)
    #expect(outcomes.compactMap(\.landing).first?.kind == .crash)
    #expect(session.objectives.isComplete(.airtimeTwoSeconds))
    #expect(!session.objectives.isComplete(.landBackflip))
}

@Test func backflipObjectiveRequiresACleanBackflipLanding() {
    var session = GameSession()
    _ = play(rotationFlight(axis: .xAxis, radians: 2 * .pi, airtime: 1, steps: 20), session: &session)
    #expect(session.objectives.isComplete(.landBackflip))
}

@Test func ringsAreCollectedOnceAndFinishTheObjectiveTogether() {
    #expect(ArenaLayout.rings.count == 6)
    #expect(Set(ArenaLayout.rings.map(\.id)).count == 6)
    #expect(ArenaLayout.ramps.count == 3)
    #expect(Set(ArenaLayout.ramps.map(\.width)).count == 3)
    #expect(Set(ArenaLayout.ramps.map(\.height)).count == 3)
    #expect(ArenaLayout.walls.count == 4)

    for ring in ArenaLayout.rings {
        #expect(!ring.contains(ArenaLayout.spawnPosition))
    }
    for pair in ArenaLayout.rings.indices {
        for other in ArenaLayout.rings.indices where other > pair {
            let delta = ArenaLayout.rings[pair].center - ArenaLayout.rings[other].center
            #expect(delta.length > 8)
        }
    }

    let ring = RingSpec(id: 7, center: .zero, normal: .zAxis, radius: 2, thickness: 1)
    #expect(ring.contains(.zero))
    #expect(ring.contains(Vec3(x: 2, y: 0, z: 1)))
    #expect(!ring.contains(Vec3(x: 2.01, y: 0, z: 0)))
    #expect(!ring.contains(Vec3(x: 0, y: 0, z: 1.01)))
    #expect(!RingSpec(id: 8, center: .zero, normal: .zero, radius: 2, thickness: 1).contains(.zero))

    var session = GameSession()
    beginPlay(&session)
    let first = ArenaLayout.rings[0]
    let entered = session.advance(
        sample: sample(time: 0, position: first.center, grounded: true),
        input: .idle,
        deltaTime: 0.016
    )
    #expect(entered.newRingIDs == [first.id])
    let again = session.advance(
        sample: sample(time: 0.1, position: first.center, grounded: true),
        input: .idle,
        deltaTime: 0.1
    )
    #expect(again.newRingIDs.isEmpty)
    #expect(!session.objectives.isComplete(.collectAllRings))

    for ring in ArenaLayout.rings.dropFirst() {
        _ = session.advance(
            sample: sample(time: Double(ring.id), position: ring.center, grounded: true),
            input: .idle,
            deltaTime: 0.1
        )
    }
    #expect(session.collectedRingCount == 6)
    #expect(session.objectives.isComplete(.collectAllRings))
}

@Test func objectiveChecklistKeepsAStableOrder() {
    let board = ObjectiveBoard()
    #expect(board.statuses.map(\.id) == [.reach60MPH, .landBackflip, .collectAllRings, .airtimeTwoSeconds])
    #expect(board.statuses.allSatisfy { !$0.isComplete })
}

@Test func groundProbeRejectsWallsAndDistantHits() {
    #expect(!GroundProbe.isGrounded([]))
    #expect(!GroundProbe.isGrounded([GroundProbe.Hit(distance: 0.2, normalY: 0.1)]))
    #expect(!GroundProbe.isGrounded([GroundProbe.Hit(distance: 2, normalY: 1)]))
    #expect(GroundProbe.isGrounded([
        GroundProbe.Hit(distance: 0.2, normalY: 0.1),
        GroundProbe.Hit(distance: 0.4, normalY: 0.9),
    ]))
    #expect(GroundProbe.isGrounded([GroundProbe.Hit(distance: GroundProbe.maxDistance, normalY: GroundProbe.minimumNormalY)]))
}
