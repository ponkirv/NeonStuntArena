import AppKit
import os
import RealityKit
import SwiftUI
import simd
import StuntCore

private enum SceneLog {
    static let logger = Logger(subsystem: "personal.neonstuntarena", category: "scene")
}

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
    private var loggedFirstUpdate = false
    private var nozzlesGlowing = false
    private var gas: [GasJet] = []
    #if DEBUG
    private let pressMode = PressMode.current
    private var pressDriver = PressDriver()
    private var pressPlaced = false
    private var pressTime = 0.0
    #endif

    /// DEBUG launch argument -demoFlip pretends the car is airborne, boosting, and pitching and rolling, for gas-puff screenshots.
    private static let demoFlip: Bool = {
        #if DEBUG
        return CommandLine.arguments.contains("-demoFlip")
        #else
        return false
        #endif
    }()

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
        gas = arena.gas
        rings = arena.rings
        searchlights = arena.searchlights

        camera.camera.fieldOfViewInDegrees = 68
        camera.camera.near = 0.08
        camera.camera.far = 500
        // Pose before the first frame. A PerspectiveCamera starts at the origin,
        // and the origin is the top face of the floor slab. The update subscription
        // is what used to move it; if that callback never runs, the lens stays
        // inside the floor and the view is black.
        let spawn = ArenaLayout.spawnPosition
        let eye = ArenaLayout.chaseCameraPosition(carPosition: spawn, yawRadians: ArenaLayout.spawnYawRadians)
        let look = ArenaLayout.chaseLookTarget(carPosition: spawn)
        smoothedCamera = SIMD3(Float(eye.x), Float(eye.y), Float(eye.z))
        cameraReady = true
        camera.look(
            at: SIMD3(Float(look.x), Float(look.y), Float(look.z)),
            from: smoothedCamera,
            relativeTo: nil
        )
        content.add(camera)
        // macOS RealityView is non-AR. `.virtual` uses the PerspectiveCamera
        // added above. `.default` takes the SwiftUI background (black on ArenaView).
        // RealityViewEnvironment has no solid-color case; the other case is a skybox.
        content.camera = .virtual
        content.environment = .default
        SceneLog.logger.info(
            "scene built entities=\(self.entityCount(arena.root) + 1, privacy: .public) camera=\(self.describe(self.camera.position(relativeTo: nil)), privacy: .public) forward=\(self.describe(self.cameraForward), privacy: .public) spawn=\(self.describe(SIMD3(Float(spawn.x), Float(spawn.y), Float(spawn.z))), privacy: .public)"
        )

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

    private var cameraForward: SIMD3<Float> {
        camera.orientation(relativeTo: nil).act(SIMD3<Float>(0, 0, -1))
    }

    private func entityCount(_ entity: Entity) -> Int {
        entity.children.reduce(1) { $0 + entityCount($1) }
    }

    private func describe(_ value: SIMD3<Float>) -> String {
        String(format: "(%.2f, %.2f, %.2f)", value.x, value.y, value.z)
    }

    private func frame(deltaTime: Double) {
        let dt = min(max(deltaTime, 0), 0.05)
        guard let car else { return }
        #if DEBUG
        if pressMode != .none {
            updatePressSetup(car: car, deltaTime: dt)
        }
        #endif
        if !loggedFirstUpdate {
            loggedFirstUpdate = true
            SceneLog.logger.info(
                "scene update fired camera=\(self.describe(self.camera.position(relativeTo: nil)), privacy: .public) forward=\(self.describe(self.cameraForward), privacy: .public) car=\(self.describe(car.position(relativeTo: nil)), privacy: .public)"
            )
        }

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
            SceneLog.logger.info(
                "scene reset to spawn car=\(self.describe(self.spawnPosition), privacy: .public)"
            )
        }

        updateRings()
        if model.isPaused {
            if !frozen {
                freezeCar()
                frozen = true
            }
            setGas(pitch: 0, roll: 0)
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
            SceneLog.logger.info(
                "scene upright reset car=\(self.describe(position), privacy: .public) yaw=\(yaw, privacy: .public)"
            )
            snapCar(to: position, yaw: yaw)
        }

        let worldPosition = car.position(relativeTo: nil)
        let carVec = Vec3(x: Double(worldPosition.x), y: Double(worldPosition.y), z: Double(worldPosition.z))
        if ArenaBounds.isOutOfBounds(carVec) {
            SceneLog.logger.info(
                "scene out of bounds car=\(self.describe(worldPosition), privacy: .public) respawn=\(self.describe(self.spawnPosition), privacy: .public)"
            )
            model.respawnAfterFall()
            snapCar(to: spawnPosition, yaw: Float(ArenaLayout.spawnYawRadians))
            wheelSpin = 0
            cameraReady = false
        }

        simTime += dt
        let sample = readSample(car: car)
        let outcome = model.advance(sample: sample, deltaTime: dt)
        apply(outcome.forces, to: car)
        let rotating = outcome.command.pitch != 0 || outcome.command.roll != 0
        updateDamping(airborne: outcome.isAirborne, rotating: rotating, car: car)
        let thrusting = outcome.boostActive || Self.demoFlip
        updateVisuals(car: car, boostActive: thrusting, deltaTime: dt)
        if Self.demoFlip {
            setGas(pitch: 1, roll: 1)
        } else if outcome.isAirborne && outcome.boostActive {
            setGas(pitch: Float(outcome.command.pitch), roll: Float(outcome.command.roll))
        } else {
            setGas(pitch: 0, roll: 0)
        }
        updateSearchlights()
        #if DEBUG
        if pressMode != .none {
            pressTime += dt
            updatePressCamera(car: car, outcome: outcome, deltaTime: dt)
            return
        }
        #endif
        updateCamera(car: car, deltaTime: dt)
    }

    #if DEBUG
    private func updatePressSetup(car: ModelEntity, deltaTime: Double) {
        switch pressMode {
        case .none:
            return
        case .demo, .shot(.air), .shot(.hud):
            // The air and HUD stills use the same scripted run as the demo, so the air shot
            // catches the boosted backflip and the HUD shot catches the scored landing.
            if !pressPlaced || pressDriver.wantsRestart {
                pressPlaced = true
                pressDriver.reset()
                model.restart()
                appliedRestart = model.restartToken
                snapCar(to: PressMode.runStart, yaw: 0)
                for ring in rings.values { ring.isEnabled = true }
                wheelSpin = 0
                simTime = 0
                cameraReady = false
                pressTime = 0
            }
            let airborne = !groundContact(car: car, origin: car.position(relativeTo: nil))
            model.scriptedKeys = pressDriver.update(
                position: car.position(relativeTo: nil),
                orientation: car.orientation(relativeTo: nil),
                airborne: airborne,
                deltaTime: deltaTime
            )
            if pressDriver.isLanded, var motion = car.components[PhysicsMotionComponent.self] {
                motion.linearVelocity *= 0.9
                car.components.set(motion)
            }
        case .shot(let shot):
            if shot == .air || shot == .hud { break }
            if !pressPlaced {
                pressPlaced = true
                if shot == .hud {
                    snapCar(to: PressMode.runStart, yaw: 0)
                } else if shot == .boost {
                    // Open floor away from the ground hoops, so the rear three-quarter view of the
                    // glowing nozzles is not blocked by the hoop beside the ramp run-up start.
                    snapCar(to: SIMD3<Float>(-4, 0.5, 30), yaw: 0)
                }
                cameraReady = false
            }
            switch shot {
            case .air:
                model.scriptedKeys = [.brake, .boost]
            case .boost:
                model.scriptedKeys = [.boost]
            case .hud:
                model.scriptedKeys = [.throttle, .boost]
            case .hero, .overview:
                model.scriptedKeys = []
            }
        }
    }

    private func updatePressCamera(car: Entity, outcome: TickOutcome, deltaTime: Double) {
        let position = car.position(relativeTo: nil)
        let yaw = yawAngle(car.orientation(relativeTo: nil))
        let forward = SIMD3<Float>(sin(yaw), 0, -cos(yaw))
        var desired = position
        var look = position
        switch pressMode {
        case .none:
            return
        case .demo, .shot(.air), .shot(.hud):
            // One fixed high side camera for the whole run, on the car's right and just past it
            // toward the far wall. Staying on the right keeps it out of the launch hoop 9 m past
            // the ramp lip, which a camera placed ahead of the car crossed on the run-up. The aim
            // point sits toward +Z so the arena floor, ramps, and neon rings stay behind the car.
            // Kept at x <= 30 to clear the corner poles.
            desired = SIMD3<Float>(min(position.x + 10, 30), max(11, position.y + 5), position.z - 7)
            look = position + SIMD3<Float>(-2, -1.5, 5)
        case .shot(.hero):
            desired = position + SIMD3<Float>(-3.3, 0.75, -4.1)
            look = position + SIMD3<Float>(0, 0.1, -0.2)
        case .shot(.overview):
            desired = SIMD3<Float>(-34, 30, 52)
            look = SIMD3<Float>(0, 0, -6)
        case .shot(.air):
            desired = position + SIMD3<Float>(8.5, 2.4, 1.5)
            look = position + SIMD3<Float>(0, 0.6, 0)
        case .shot(.boost):
            desired = position - forward * 5.5 + SIMD3<Float>(2.4, 1.4, 0)
            look = position + SIMD3<Float>(0, 0.3, 0)
        case .shot(.hud):
            let carPosition = Vec3(x: Double(position.x), y: Double(position.y), z: Double(position.z))
            let chase = ArenaLayout.chaseCameraPosition(carPosition: carPosition, yawRadians: Double(yaw))
            let target = ArenaLayout.chaseLookTarget(carPosition: carPosition)
            desired = SIMD3(Float(chase.x), Float(chase.y), Float(chase.z))
            look = SIMD3(Float(target.x), Float(target.y), Float(target.z))
        }
        if !cameraReady {
            smoothedCamera = desired
            cameraReady = true
        } else {
            smoothedCamera += (desired - smoothedCamera) * min(1, Float(deltaTime) * 4)
        }
        camera.look(at: look, from: smoothedCamera, relativeTo: nil)
    }
    #endif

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

    private func updateDamping(airborne: Bool, rotating: Bool, car: ModelEntity) {
        guard var body = car.components[PhysicsBodyComponent.self] else { return }
        body.angularDamping = Float(VehicleDynamics.angularDamping(isGrounded: !airborne, rotationInputHeld: rotating))
        car.components.set(body)
    }

    private func setGas(pitch: Float, roll: Float) {
        for index in gas.indices {
            let jet = gas[index]
            let wantsPitch = jet.pitchSign != 0 && pitch * jet.pitchSign > 0.1
            let wantsRoll = jet.rollSign != 0 && roll * jet.rollSign > 0.1
            let on = wantsPitch || wantsRoll
            guard on != jet.isOn, var emitter = jet.entity.components[ParticleEmitterComponent.self] else { continue }
            emitter.isEmitting = on
            jet.entity.components.set(emitter)
            gas[index].isOn = on
        }
    }

    private func updateVisuals(car: ModelEntity, boostActive: Bool, deltaTime: Double) {
        let velocity = car.components[PhysicsMotionComponent.self]?.linearVelocity ?? .zero
        let speed = sqrt(velocity.x * velocity.x + velocity.y * velocity.y + velocity.z * velocity.z)
        wheelSpin += speed / 0.34 * Float(deltaTime)
        let spin = simd_quatf(angle: wheelSpin, axis: [0, 1, 0])
        for wheel in wheels {
            wheel.orientation = spin
        }

        if boostActive != nozzlesGlowing {
            nozzlesGlowing = boostActive
            for nozzle in thrusters {
                if boostActive {
                    nozzle.model?.materials = [ArenaMaterials.nozzleGlow]
                } else {
                    nozzle.model?.materials = [ArenaMaterials.nozzleIdle]
                }
            }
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
            let carPosition = Vec3(x: Double(position.x), y: Double(position.y), z: Double(position.z))
            let chase = ArenaLayout.chaseCameraPosition(carPosition: carPosition, yawRadians: Double(yaw))
            let look = ArenaLayout.chaseLookTarget(carPosition: carPosition)
            desired = SIMD3(Float(chase.x), Float(chase.y), Float(chase.z))
            lookTarget = SIMD3(Float(look.x), Float(look.y), Float(look.z))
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
