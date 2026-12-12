import Testing
@testable import StuntCore

@Test func carsInsideTheArenaAreInBounds() {
    #expect(!ArenaBounds.isOutOfBounds(ArenaLayout.spawnPosition))
    #expect(!ArenaBounds.isOutOfBounds(Vec3(x: 0, y: 0, z: 0)))
    #expect(!ArenaBounds.isOutOfBounds(Vec3(x: 39, y: 1, z: -39)))
    #expect(!ArenaBounds.isOutOfBounds(Vec3(x: -20, y: 12, z: 5)))
}

@Test func carsBelowTheFloorAreOutOfBounds() {
    #expect(!ArenaBounds.isOutOfBounds(Vec3(x: 0, y: -4.9, z: 0)))
    #expect(ArenaBounds.isOutOfBounds(Vec3(x: 0, y: -5.1, z: 0)))
    #expect(ArenaBounds.isOutOfBounds(Vec3(x: 10, y: -300, z: -10)))
}

@Test func carsOutsideTheWallsAreOutOfBounds() {
    let limit = ArenaBounds.horizontalLimit
    #expect(limit == 43)
    #expect(!ArenaBounds.isOutOfBounds(Vec3(x: limit - 0.1, y: 1, z: 0)))
    #expect(ArenaBounds.isOutOfBounds(Vec3(x: limit + 0.1, y: 1, z: 0)))
    #expect(ArenaBounds.isOutOfBounds(Vec3(x: -limit - 0.1, y: 1, z: 0)))
    #expect(ArenaBounds.isOutOfBounds(Vec3(x: 0, y: 1, z: limit + 0.1)))
    #expect(ArenaBounds.isOutOfBounds(Vec3(x: 0, y: 1, z: -limit - 0.1)))
    #expect(ArenaBounds.isOutOfBounds(Vec3(x: 80, y: 3, z: 80)))
}

@Test func wallsEncloseTheWholeFloorAndAreTallAndThick() {
    #expect(ArenaLayout.walls.count == 4)
    for wall in ArenaLayout.walls {
        #expect(wall.size.y >= 8)
        #expect(min(wall.size.x, wall.size.z) >= 1)
        #expect(abs(wall.position.y - wall.size.y / 2) < 1e-9)
    }
    let half = ArenaLayout.wallInnerFace
    #expect(half == ArenaLayout.halfExtent)
    // Just outside each inner face, and at both ends of that face, there is a wall.
    let probes: [Vec3] = [
        Vec3(x: half + 0.2, y: 4, z: 0), Vec3(x: -half - 0.2, y: 4, z: 0),
        Vec3(x: 0, y: 4, z: half + 0.2), Vec3(x: 0, y: 4, z: -half - 0.2),
        Vec3(x: half + 0.2, y: 7.9, z: half), Vec3(x: -half - 0.2, y: 7.9, z: -half),
        Vec3(x: half, y: 7.9, z: half + 0.2), Vec3(x: -half, y: 7.9, z: -half - 0.2),
    ]
    for probe in probes {
        #expect(ArenaLayout.walls.contains { $0.contains(probe) })
    }
    // The floor inside stays open, including the spawn and the far corners.
    for open in [ArenaLayout.spawnPosition, Vec3(x: 39.5, y: 1, z: 39.5), Vec3(x: -39.5, y: 1, z: -39.5)] {
        #expect(!ArenaLayout.walls.contains { $0.contains(open) })
    }
    #expect(ArenaLayout.edgeStrips.count == 4)
}

@Test func fallingOutOfBoundsBreaksTheComboButKeepsTheScore() {
    var session = GameSession()
    _ = play(rotationFlight(axis: .xAxis, radians: 2 * .pi, airtime: 1, steps: 24), session: &session)
    #expect(session.score == 4000)
    #expect(session.combo == 2)

    session.noteOutOfBounds()
    #expect(session.combo == 1)
    #expect(session.score == 4000)
    #expect(!session.isSettled)
}
