import AppKit
import RealityKit
import SwiftUI
import simd
import StuntCore

/// Drives the RealityKit scene from `GameSession`. Physics poses go in; forces come back out.
@MainActor
final class ArenaController {
    let model: GameModel
    var reduceMotion = false

    private var car: ModelEntity?
    private var wheels: [ModelEntity] = []
    private var thrusters: [ModelEntity] = []
    private var smoke: [ModelEntity] = []
    private var rings: [Int: Entity] = [:]
    private var searchlights: [SpotLight] = []
    private var camera = PerspectiveCamera()
    private var updateSubscription: EventSubscription?
    private var simTime = 0.0
    private var wheelSpin: Float = 0
    private var appliedRestart = 0
    private var frozen = false
    private var smoothedCamera = SIMD3<Float>(0, 4, 16)
    private var cameraReady = false

    init(model: GameModel) {
        self.model = model
    }

    func build(_ content: inout RealityViewCameraContent) {
        guard content.entities.isEmpty else { return }
        let arena = ArenaBuilder.makeArena()
        content.add(arena.root)
        car = arena.car
        wheels = arena.wheels
        thrusters = arena.thrusters
        smoke = arena.smoke
        rings = arena.rings
        searchlights = arena.searchlights

        camera.camera.fieldOfViewInDegrees = 68
        camera.camera.near = 0.08
        camera.camera.far = 500
        content.add(camera)
        // macOS RealityView is non-AR. `.virtual` uses the PerspectiveCamera
        // added above. `.default` takes the SwiftUI background (black on ArenaView).
        // RealityViewEnvironment has no solid-color case; the other case is a skybox.
        content.camera = .virtual
        content.environment = .default

        // SceneEvents.Update is delivered on the main thread. The handler
        // parameter is not main-actor isolated, so the hop is explicit.
        updateSubscription = content.subscribe(to: SceneEvents.Update.self) { [weak self] event in
            let delta = event.deltaTime
            MainActor.assumeIsolated {
                self?.frame(deltaTime: delta)
            }
        }
        appliedRestart = model.restartToken
    }

    private func frame(deltaTime: Double) {
        let dt = min(max(deltaTime, 0), 0.05)
        guard let car else { return }

        if model.restartToken != appliedRestart {
            appliedRestart = model.restartToken
            frozen = false
            snapCar(to: spawnPosition, yaw: Float(ArenaLayout.spawnYawRadians))
            wheelSpin = 0
            simTime = 0
            cameraReady = false
            for ring in rings.values {
                ring.isEnabled = true
            }
        }

        updateRings()
        if model.isPaused {
            if !frozen {
                freezeCar()
                frozen = true
            }
            updateCamera(car: car, deltaTime: dt)
            return
        }
        if frozen {
            unfreezeCar()
            frozen = false
        }

        if model.isResetQueued {
            let yaw = yawAngle(car.orientation(relativeTo: nil))
            var position = car.position(relativeTo: nil)
            position.y = max(position.y, 1.05)
            snapCar(to: position, yaw: yaw)
        }

        simTime += dt
        let sample = readSample(car: car)
        let outcome = model.advance(sample: sample, deltaTime: dt)
        apply(outcome.forces, to: car)
        updateDamping(airborne: outcome.isAirborne, car: car)
        updateVisuals(car: car, boostActive: outcome.boostActive, deltaTime: dt)
        updateSearchlights()
        updateCamera(car: car, deltaTime: dt)
    }

    private var spawnPosition: SIMD3<Float> {
        let spawn = ArenaLayout.spawnPosition
        return SIMD3(Float(spawn.x), Float(spawn.y), Float(spawn.z))
    }

    private func readSample(car: ModelEntity) -> VehicleSample {
        let worldPosition = car.position(relativeTo: nil)
        let worldOrientation = car.orientation(relativeTo: nil)
        let motion = car.components[PhysicsMotionComponent.self]
        let linear = motion?.linearVelocity ?? .zero
        let grounded = groundContact(car: car, origin: worldPosition)
        return VehicleSample(
            time: simTime,
            position: Vec3(x: Double(worldPosition.x), y: Double(worldPosition.y), z: Double(worldPosition.z)),
            velocity: Vec3(x: Double(linear.x), y: Double(linear.y), z: Double(linear.z)),
            orientation: Quat(
                x: Double(worldOrientation.vector.x),
                y: Double(worldOrientation.vector.y),
                z: Double(worldOrientation.vector.z),
                w: Double(worldOrientation.vector.w)
            ),
            isGrounded: grounded
        )
    }

    private func groundContact(car: Entity, origin: SIMD3<Float>) -> Bool {
        guard let scene = car.scene else { return true }
        let hits = scene.raycast(
            origin: origin,
            direction: [0, -1, 0],
            length: 1.3,
            query: .all,
            mask: .all,
            relativeTo: nil
        )
        let contacts = hits.compactMap { hit -> GroundProbe.Hit? in
            guard !belongsToCar(hit.entity) else { return nil }
            return GroundProbe.Hit(distance: Double(hit.distance), normalY: Double(hit.normal.y))
        }
        return GroundProbe.isGrounded(contacts)
    }

    private func belongsToCar(_ entity: Entity) -> Bool {
        var current: Entity? = entity
        while let node = current {
            if node === car { return true }
            current = node.parent
        }
        return false
    }

    private func apply(_ forces: WorldForces, to car: ModelEntity) {
        car.clearForcesAndTorques()
        car.addForce([0, 0, -Float(forces.forwardNewtons)], relativeTo: car)
        car.addTorque(
            [Float(forces.torqueX), Float(forces.torqueY), Float(forces.torqueZ)],
            relativeTo: car
        )
        car.addForce(
            [Float(forces.worldX), Float(forces.worldY), Float(forces.worldZ)],
            relativeTo: nil
        )
        car.addTorque(
            [Float(forces.worldTorqueX), Float(forces.worldTorqueY), Float(forces.worldTorqueZ)],
            relativeTo: nil
        )
    }

    private func updateDamping(airborne: Bool, car: ModelEntity) {
        guard var body = car.components[PhysicsBodyComponent.self] else { return }
        let tuning = VehicleTuning.standard
        body.angularDamping = Float(airborne ? tuning.airborneAngularDamping : tuning.groundedAngularDamping)
        car.components.set(body)
    }

    private func updateVisuals(car: ModelEntity, boostActive: Bool, deltaTime: Double) {
        let velocity = car.components[PhysicsMotionComponent.self]?.linearVelocity ?? .zero
        let speed = sqrt(velocity.x * velocity.x + velocity.y * velocity.y + velocity.z * velocity.z)
        wheelSpin += speed / 0.34 * Float(deltaTime)
        let spin = simd_quatf(angle: wheelSpin, axis: [0, 1, 0])
        for wheel in wheels {
            wheel.orientation = spin
        }

        let flame: Float = boostActive ? 1.7 : 0.35
        for thruster in thrusters {
            thruster.scale = SIMD3(repeating: flame)
        }

        let puff = min(1, speed / 18)
        for (index, blob) in smoke.enumerated() {
            let wobble: Float = reduceMotion ? 0 : sin(Float(simTime) * 7 + Float(index)) * 0.08
            let scale = 0.15 + puff * 0.7
            blob.scale = SIMD3(repeating: scale)
            var position = blob.position
            position.y = 0.2 + wobble
            blob.position = position
        }
    }

    private func updateSearchlights() {
        guard !reduceMotion else { return }
        for (index, spot) in searchlights.enumerated() {
            let angle = Float(simTime) * 0.35 + Float(index) * 1.4
            let target = SIMD3<Float>(cos(angle) * 18, 0, sin(angle) * 18)
            spot.look(at: target, from: spot.position, relativeTo: nil)
        }
    }

    private func updateRings() {
        let collected = model.session.collectedRings
        for (id, ring) in rings {
            ring.isEnabled = !collected.contains(id)
        }
    }

    private func updateCamera(car: Entity, deltaTime: Double) {
        let orientation = car.orientation(relativeTo: nil)
        let yaw = yawAngle(orientation)
        let forward = SIMD3<Float>(sin(yaw), 0, -cos(yaw))
        let position = car.position(relativeTo: nil)
        let desired: SIMD3<Float>
        let lookTarget: SIMD3<Float>
        switch model.cameraMode {
        case .chase:
            let chase = ArenaLayout.chaseCameraPosition(
                carPosition: Vec3(x: Double(position.x), y: Double(position.y), z: Double(position.z)),
                yawRadians: Double(yaw)
            )
            desired = SIMD3(Float(chase.x), Float(chase.y), Float(chase.z))
            lookTarget = position + SIMD3<Float>(0, 0.8, 0)
        case .hood:
            desired = position + forward * 0.9 + SIMD3<Float>(0, 0.72, 0)
            lookTarget = desired + forward * 18
        }
        if !cameraReady || reduceMotion {
            smoothedCamera = desired
            cameraReady = true
        } else {
            let blend = min(1, Float(deltaTime) * 5)
            smoothedCamera += (desired - smoothedCamera) * blend
        }
        camera.look(at: lookTarget, from: smoothedCamera, relativeTo: nil)
    }

    private func snapCar(to position: SIMD3<Float>, yaw: Float) {
        guard let car else { return }
        setMode(.kinematic, car: car)
        var motion = car.components[PhysicsMotionComponent.self] ?? PhysicsMotionComponent()
        motion.linearVelocity = .zero
        motion.angularVelocity = .zero
        car.components.set(motion)
        car.setPosition(position, relativeTo: nil)
        car.setOrientation(simd_quatf(angle: yaw, axis: [0, 1, 0]), relativeTo: nil)
        if !frozen {
            setMode(.dynamic, car: car)
        }
    }

    private func freezeCar() {
        guard let car else { return }
        setMode(.kinematic, car: car)
        var motion = car.components[PhysicsMotionComponent.self] ?? PhysicsMotionComponent()
        motion.linearVelocity = .zero
        motion.angularVelocity = .zero
        car.components.set(motion)
    }

    private func unfreezeCar() {
        guard let car else { return }
        setMode(.dynamic, car: car)
    }

    private func setMode(_ mode: PhysicsBodyMode, car: ModelEntity) {
        guard var body = car.components[PhysicsBodyComponent.self] else { return }
        body.mode = mode
        car.components.set(body)
    }

    private func yawAngle(_ orientation: simd_quatf) -> Float {
        let forward = orientation.act(SIMD3<Float>(0, 0, -1))
        return atan2(forward.x, -forward.z)
    }
}
