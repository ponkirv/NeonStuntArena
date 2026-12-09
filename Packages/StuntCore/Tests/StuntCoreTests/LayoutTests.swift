import Testing
@testable import StuntCore

@Test func rampLipIsFlushAndTheCrestIsTheRampHeight() {
    for ramp in ArenaLayout.ramps {
        let pose = RampPose.make(ramp)
        #expect(abs(pose.lip.y) < 1e-6)
        #expect(abs(pose.crest.y - ramp.height) < 1e-6)
        #expect(pose.climbDirection.z < 0)
        #expect(pose.crest.z < pose.lip.z)

        let inFront = pose.lip + Vec3(x: 0, y: 0.35, z: 0.4)
        #expect(!pose.contains(inFront))
        let onTheFace = Vec3(x: pose.lip.x, y: 0.3, z: pose.lip.z)
        #expect(!pose.contains(onTheFace))
    }
}

@Test func ringsAreClosedCirclesSpreadOutAndReachableFromRamps() {
    #expect(ArenaLayout.rings.count == 6)
    for ring in ArenaLayout.rings {
        let facing = RingOrientation.looking(along: ring.normal).act(Vec3(x: 0, y: 0, z: -1))
        #expect(abs(facing.x - ring.normal.normalized.x) < 1e-6)
        #expect(abs(facing.y - ring.normal.normalized.y) < 1e-6)
        #expect(abs(facing.z - ring.normal.normalized.z) < 1e-6)
        #expect(ring.tubeBottomY >= 0.15)
        let driver = Vec3(x: ring.center.x, y: 0.45, z: ring.center.z)
        if ring.id <= 3 {
            #expect(ring.contains(driver))
        }
    }

    for ramp in ArenaLayout.ramps {
        let pose = RampPose.make(ramp)
        let climb = pose.climbDirection.normalized
        let launched = pose.crest + climb * 9 + Vec3(x: 0, y: 1.2, z: 0)
        #expect(ArenaLayout.rings.contains { $0.contains(launched) })
        #expect(!pose.contains(launched))
    }
}

@Test func spawnAndChaseCameraHaveOpenSpace() {
    let tuning = VehicleTuning.standard
    let spawn = ArenaLayout.spawnPosition
    let half = tuning.chassisSize * 0.5
    var corners: [Vec3] = []
    for x in [-half.x, half.x] {
        for y in [-half.y, half.y] {
            for z in [-half.z, half.z] {
                corners.append(spawn + Vec3(x: x, y: y, z: z))
            }
        }
    }
    let camera = ArenaLayout.chaseCameraPosition(carPosition: spawn, yawRadians: ArenaLayout.spawnYawRadians)
    var samples = corners
    samples.append(camera)
    samples.append(spawn)
    for step in 0...8 {
        let ahead = spawn + Vec3(x: 0, y: 0.6, z: -Double(step))
        samples.append(ahead)
        samples.append(ahead + Vec3(x: 2.5, y: 0, z: 0))
        samples.append(ahead + Vec3(x: -2.5, y: 0, z: 0))
    }

    let poses = ArenaLayout.ramps.map { RampPose.make($0) }
    for point in samples {
        for pose in poses {
            #expect(!pose.contains(point, margin: 0.4))
        }
        for wall in ArenaLayout.walls {
            #expect(!wall.contains(point, margin: 0.4))
        }
    }

    #expect(camera.z < ArenaLayout.halfExtent - 2)
    #expect(camera.z > spawn.z)
    #expect(camera.y > 1)

    // Behind the car, looking at the hood: that view direction is the car's forward,
    // toward the arena center and away from the rear wall.
    let forward = ArenaLayout.chaseForward(yawRadians: ArenaLayout.spawnYawRadians)
    let lookTarget = ArenaLayout.chaseLookTarget(carPosition: spawn)
    let view = (lookTarget - camera).normalized
    #expect(view.dot(forward) > 0.9)
    let interior = Vec3(x: 0, y: camera.y, z: 0)
    #expect((interior - camera).normalized.dot(view) > 0.5)
    let rearInnerFace = ArenaLayout.halfExtent - 0.75
    #expect(rearInnerFace - camera.z > 4)
}
