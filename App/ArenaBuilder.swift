import AppKit
import RealityKit
import simd
import StuntCore

/// Materials and the physics surface are RealityKit values. They are not
/// `Sendable`, and `PhysicsMaterialResource.generate` is main-actor isolated,
/// so the cache lives on the main actor with the rest of the scene.
@MainActor
enum ArenaMaterials {
    static let floor: SimpleMaterial = {
        var material = SimpleMaterial()
        material.color = .init(tint: NSColor(red: 0.015, green: 0.016, blue: 0.022, alpha: 1))
        material.metallic = .init(floatLiteral: 1)
        material.roughness = .init(floatLiteral: 0.16)
        return material
    }()

    /// Aerospace-white satin: mostly matte, with a faint clearcoat sheen.
    static let paint: PhysicallyBasedMaterial = {
        var material = PhysicallyBasedMaterial()
        material.baseColor = .init(tint: NSColor(red: 0.93, green: 0.94, blue: 0.95, alpha: 1))
        material.metallic = .init(floatLiteral: 0.12)
        material.roughness = .init(floatLiteral: 0.44)
        material.clearcoat = .init(floatLiteral: 0.3)
        material.clearcoatRoughness = .init(floatLiteral: 0.5)
        return material
    }()

    /// Gold-tinted canopy glass: metallic and fairly reflective.
    static let canopy: PhysicallyBasedMaterial = {
        var material = PhysicallyBasedMaterial()
        material.baseColor = .init(tint: NSColor(red: 0.9, green: 0.7, blue: 0.22, alpha: 1))
        material.metallic = .init(floatLiteral: 0.92)
        material.roughness = .init(floatLiteral: 0.14)
        material.clearcoat = .init(floatLiteral: 1)
        material.clearcoatRoughness = .init(floatLiteral: 0.05)
        return material
    }()

    static let titanium: SimpleMaterial = {
        var material = SimpleMaterial()
        material.color = .init(tint: NSColor(red: 0.21, green: 0.22, blue: 0.24, alpha: 1))
        material.metallic = .init(floatLiteral: 0.9)
        material.roughness = .init(floatLiteral: 0.38)
        return material
    }()

    static let spoke: SimpleMaterial = {
        var material = SimpleMaterial()
        material.color = .init(tint: NSColor(red: 0.72, green: 0.74, blue: 0.77, alpha: 1))
        material.metallic = .init(floatLiteral: 0.9)
        material.roughness = .init(floatLiteral: 0.3)
        return material
    }()

    static let dark: SimpleMaterial = {
        var material = SimpleMaterial()
        material.color = .init(tint: NSColor(red: 0.04, green: 0.04, blue: 0.05, alpha: 1))
        material.metallic = .init(floatLiteral: 0.4)
        material.roughness = .init(floatLiteral: 0.45)
        return material
    }()

    static let tire: SimpleMaterial = {
        var material = SimpleMaterial()
        material.color = .init(tint: NSColor(red: 0.07, green: 0.07, blue: 0.08, alpha: 1))
        material.metallic = .init(floatLiteral: 0)
        material.roughness = .init(floatLiteral: 0.85)
        return material
    }()

    static let ramp: SimpleMaterial = {
        var material = SimpleMaterial()
        material.color = .init(tint: NSColor(red: 0.07, green: 0.07, blue: 0.09, alpha: 1))
        material.metallic = .init(floatLiteral: 0.55)
        material.roughness = .init(floatLiteral: 0.32)
        return material
    }()

    static let neon = UnlitMaterial(
        color: NSColor(red: 1, green: 0.16, blue: 0.26, alpha: 1),
        applyPostProcessToneMap: false
    )

    static let headlamp = UnlitMaterial(
        color: NSColor(red: 0.82, green: 0.9, blue: 1, alpha: 1),
        applyPostProcessToneMap: false
    )

    static let nozzleIdle = titanium

    static let nozzleGlow = UnlitMaterial(
        color: NSColor(red: 0.55, green: 0.95, blue: 1, alpha: 1),
        applyPostProcessToneMap: false
    )

    static let smoke = UnlitMaterial(
        color: NSColor(red: 0.55, green: 0.58, blue: 0.62, alpha: 1),
        applyPostProcessToneMap: false
    )

    static let track = PhysicsMaterialResource.generate(
        staticFriction: Float(VehicleTuning.standard.surfaceStaticFriction),
        dynamicFriction: Float(VehicleTuning.standard.surfaceDynamicFriction),
        restitution: 0.02
    )
}

/// One reaction-control gas jet. It fires when the rotation input has the sign it pushes against:
/// the gas leaves the body the opposite way the car is turning.
@MainActor
struct GasJet {
    var entity: Entity
    /// Fires while command pitch has this sign (+1 is nose up). Zero means unused for pitch.
    var pitchSign: Float
    /// Fires while command roll has this sign (+1 is right side down). Zero means unused for roll.
    var rollSign: Float
    var isOn = false
}

@MainActor
struct ArenaBuild {
    var root: Entity
    var car: ModelEntity
    var wheels: [ModelEntity]
    var thrusters: [ModelEntity]
    var smoke: [ModelEntity]
    var gas: [GasJet]
    var rings: [Int: Entity]
    var searchlights: [SpotLight]
}

@MainActor
enum ArenaBuilder {
    static func makeArena() -> ArenaBuild {
        let root = Entity()
        root.name = "arena"
        addFloor(to: root)
        addGrid(to: root)
        addWalls(to: root)
        addRamps(to: root)
        let lights = addSearchlights(to: root)
        addFillLights(to: root)
        let rings = addRings(to: root)
        let car = makeCar()
        root.addChild(car.car)
        return ArenaBuild(
            root: root,
            car: car.car,
            wheels: car.wheels,
            thrusters: car.thrusters,
            smoke: car.smoke,
            gas: car.gas,
            rings: rings,
            searchlights: lights
        )
    }

    private static func addFloor(to root: Entity) {
        let extent = Float(ArenaLayout.halfExtent * 2 + 4)
        let thickness = Float(ArenaLayout.floorThickness)
        let floor = ModelEntity(
            mesh: .generateBox(size: [extent, thickness, extent]),
            materials: [ArenaMaterials.floor]
        )
        floor.name = "floor"
        floor.position = [0, -thickness / 2, 0]
        let shape = ShapeResource.generateBox(size: [extent, thickness, extent])
        floor.components.set(CollisionComponent(shapes: [shape]))
        floor.components.set(PhysicsBodyComponent(massProperties: .default, material: ArenaMaterials.track, mode: .static))
        root.addChild(floor)
    }

    private static func addGrid(to root: Entity) {
        let grid = Entity()
        grid.name = "grid"
        let span = Float(ArenaLayout.halfExtent * 2 - 4)
        let neon = ArenaMaterials.neon
        for coordinate in stride(from: -span / 2, through: span / 2, by: 4) {
            let alongZ = ModelEntity(
                mesh: .generateBox(size: [0.045, 0.02, span]),
                materials: [neon]
            )
            alongZ.position = [coordinate, 0.02, 0]
            grid.addChild(alongZ)

            let alongX = ModelEntity(
                mesh: .generateBox(size: [span, 0.02, 0.045]),
                materials: [neon]
            )
            alongX.position = [0, 0.02, coordinate]
            grid.addChild(alongX)
        }
        root.addChild(grid)
    }

    /// The walls have a collider and a physics body but no mesh, so they are invisible.
    /// The neon strips along the floor edge show where they are.
    private static func addWalls(to root: Entity) {
        for (index, wall) in ArenaLayout.walls.enumerated() {
            let size = SIMD3<Float>(Float(wall.size.x), Float(wall.size.y), Float(wall.size.z))
            let entity = Entity()
            entity.name = "wall-\(index)"
            entity.position = SIMD3(Float(wall.position.x), Float(wall.position.y), Float(wall.position.z))
            let shape = ShapeResource.generateBox(size: size)
            entity.components.set(CollisionComponent(shapes: [shape]))
            entity.components.set(PhysicsBodyComponent(massProperties: .default, material: ArenaMaterials.track, mode: .static))
            root.addChild(entity)
        }
        for (index, strip) in ArenaLayout.edgeStrips.enumerated() {
            let size = SIMD3<Float>(Float(strip.size.x), Float(strip.size.y), Float(strip.size.z))
            let entity = ModelEntity(mesh: .generateBox(size: size), materials: [ArenaMaterials.neon])
            entity.name = "edge-strip-\(index)"
            entity.position = SIMD3(Float(strip.position.x), Float(strip.position.y), Float(strip.position.z))
            root.addChild(entity)
        }
    }

    private static func addRamps(to root: Entity) {
        for ramp in ArenaLayout.ramps {
            let pose = RampPose.make(ramp)
            let size = SIMD3<Float>(Float(pose.size.x), Float(pose.size.y), Float(pose.size.z))
            let entity = ModelEntity(mesh: .generateBox(size: size), materials: [ArenaMaterials.ramp])
            entity.name = ramp.name
            let rotation = pose.orientation
            entity.orientation = simd_quatf(ix: Float(rotation.x), iy: Float(rotation.y), iz: Float(rotation.z), r: Float(rotation.w))
            entity.position = SIMD3(Float(pose.center.x), Float(pose.center.y), Float(pose.center.z))
            let shape = ShapeResource.generateBox(size: size)
            entity.components.set(CollisionComponent(shapes: [shape]))
            entity.components.set(PhysicsBodyComponent(massProperties: .default, material: ArenaMaterials.track, mode: .static))

            let lip = ModelEntity(
                mesh: .generateBox(size: [size.x * 0.98, 0.06, 0.12]),
                materials: [ArenaMaterials.neon]
            )
            lip.position = [0, size.y / 2 + 0.02, -size.z / 2 + 0.1]
            entity.addChild(lip)
            root.addChild(entity)
        }
    }

    private static func addRings(to root: Entity) -> [Int: Entity] {
        var built: [Int: Entity] = [:]
        for ring in ArenaLayout.rings {
            let anchor = Entity()
            anchor.name = "ring-\(ring.id)"
            let center = SIMD3<Float>(Float(ring.center.x), Float(ring.center.y), Float(ring.center.z))
            anchor.position = center
            let rotation = RingOrientation.looking(along: ring.normal)
            anchor.orientation = simd_quatf(ix: Float(rotation.x), iy: Float(rotation.y), iz: Float(rotation.z), r: Float(rotation.w))

            let segments = 48
            let radius = Float(ring.radius)
            let tube = Float(ArenaLayout.ringTubeRadius)
            let step = 2 * Float.pi / Float(segments)
            let span = 2 * radius * sin(step / 2) * 1.25
            for index in 0..<segments {
                let angle = Float(index) * step
                let segment = ModelEntity(
                    mesh: .generateBox(size: [span, tube * 2, tube * 2]),
                    materials: [ArenaMaterials.neon]
                )
                segment.position = [cos(angle) * radius, sin(angle) * radius, 0]
                segment.orientation = simd_quatf(angle: angle + .pi / 2, axis: [0, 0, 1])
                anchor.addChild(segment)
            }

            let glow = PointLight()
            glow.light.color = NSColor(red: 1, green: 0.22, blue: 0.3, alpha: 1)
            glow.light.intensity = 8_000
            glow.light.attenuationRadius = 9
            anchor.addChild(glow)

            root.addChild(anchor)
            built[ring.id] = anchor
        }
        return built
    }

    private static func addSearchlights(to root: Entity) -> [SpotLight] {
        let corners: [SIMD3<Float>] = [
            [32, 14, 32],
            [-32, 14, 32],
            [32, 14, -32],
            [-32, 14, -32],
        ]
        return corners.enumerated().map { index, position in
            let pole = ModelEntity(
                mesh: .generateCylinder(height: position.y, radius: 0.12),
                materials: [ArenaMaterials.dark]
            )
            pole.position = [position.x, position.y / 2, position.z]
            root.addChild(pole)

            let head = ModelEntity(
                mesh: .generateSphere(radius: 0.28),
                materials: [ArenaMaterials.headlamp]
            )
            head.position = position
            root.addChild(head)

            let spot = SpotLight()
            spot.light.color = NSColor(red: 0.9, green: 0.94, blue: 1, alpha: 1)
            spot.light.intensity = 450_000
            spot.light.innerAngleInDegrees = 7
            spot.light.outerAngleInDegrees = 18
            spot.light.attenuationRadius = 60
            spot.position = position
            spot.look(at: .zero, from: position, relativeTo: nil)
            spot.name = "searchlight-\(index)"
            root.addChild(spot)
            return spot
        }
    }

    private static func addFillLights(to root: Entity) {
        let moon = DirectionalLight()
        moon.light.color = NSColor(red: 0.45, green: 0.52, blue: 0.7, alpha: 1)
        moon.light.intensity = 400
        moon.look(at: .zero, from: [-18, 36, 12], relativeTo: nil)
        root.addChild(moon)

        let wash = PointLight()
        wash.light.color = NSColor(red: 1, green: 0.25, blue: 0.32, alpha: 1)
        wash.light.intensity = 18_000
        wash.light.attenuationRadius = 36
        wash.position = [0, 6, 0]
        root.addChild(wash)
    }

    private static func makeCar() -> (car: ModelEntity, wheels: [ModelEntity], thrusters: [ModelEntity], smoke: [ModelEntity], gas: [GasJet]) {
        let tuning = VehicleTuning.standard
        let chassisSize = SIMD3<Float>(
            Float(tuning.chassisSize.x),
            Float(tuning.chassisSize.y),
            Float(tuning.chassisSize.z)
        )
        // Faceted wedge hull, nose at -Z. Each ring is a cross-section: bottom, belt line (widest), top.
        let hull = FacetedMesh.loft([
            FacetedMesh.hexRing(z: -2.07, bottom: (0.16, -0.20), belt: (0.30, -0.13), top: (0.16, -0.07)),
            FacetedMesh.hexRing(z: -1.75, bottom: (0.50, -0.26), belt: (0.62, -0.10), top: (0.48, 0.05)),
            FacetedMesh.hexRing(z: -1.25, bottom: (0.70, -0.30), belt: (0.93, 0.06), top: (0.82, 0.20)),
            FacetedMesh.hexRing(z: -0.55, bottom: (0.72, -0.30), belt: (0.93, 0.06), top: (0.80, 0.24)),
            FacetedMesh.hexRing(z: 0.90, bottom: (0.72, -0.30), belt: (0.93, 0.08), top: (0.82, 0.28)),
            FacetedMesh.hexRing(z: 2.07, bottom: (0.62, -0.27), belt: (0.88, 0.06), top: (0.76, 0.30)),
        ])
        let car = ModelEntity(mesh: hull, materials: [ArenaMaterials.paint])
        car.name = "car"
        let shape = ShapeResource.generateBox(size: chassisSize)
        car.components.set(CollisionComponent(shapes: [shape]))
        var body = PhysicsBodyComponent(
            massProperties: PhysicsMassProperties(
                mass: Float(tuning.mass),
                inertia: SIMD3(Float(tuning.inertiaX), Float(tuning.inertiaY), Float(tuning.inertiaZ))
            ),
            material: .generate(
                staticFriction: Float(tuning.chassisStaticFriction),
                dynamicFriction: Float(tuning.chassisDynamicFriction),
                restitution: 0.02
            ),
            mode: .dynamic
        )
        body.linearDamping = Float(tuning.linearDamping)
        body.angularDamping = Float(tuning.groundedAngularDamping)
        body.isContinuousCollisionDetectionEnabled = true
        car.components.set(body)
        car.components.set(PhysicsMotionComponent())

        func part(
            _ name: String,
            _ mesh: MeshResource,
            _ material: any Material,
            at position: SIMD3<Float>,
            orientation: simd_quatf = simd_quatf(angle: 0, axis: [0, 1, 0])
        ) -> ModelEntity {
            let entity = ModelEntity(mesh: mesh, materials: [material])
            entity.name = name
            entity.position = position
            entity.orientation = orientation
            car.addChild(entity)
            return entity
        }

        // Closed gold-glass canopy: raked windshield, flat roof, sloping rear glass.
        let canopy = FacetedMesh.loft([
            FacetedMesh.quadRing(z: -0.80, bottom: (0.66, 0.20), top: (0.64, 0.22)),
            FacetedMesh.quadRing(z: -0.05, bottom: (0.66, 0.20), top: (0.44, 0.60)),
            FacetedMesh.quadRing(z: 0.85, bottom: (0.66, 0.20), top: (0.44, 0.58)),
            FacetedMesh.quadRing(z: 1.55, bottom: (0.66, 0.20), top: (0.60, 0.30)),
        ])
        _ = part("canopy", canopy, ArenaMaterials.canopy, at: .zero)

        // Flush titanium skirts under the beltline.
        for side in [-1, 1] as [Float] {
            _ = part(
                "skirt",
                .generateBox(size: [0.05, 0.04, 2.5]),
                ArenaMaterials.titanium,
                at: [side * 0.74, -0.30, 0.2]
            )
        }

        // Hidden headlights: a thin light line along the front crease, one segment per side of the nose.
        for side in [-1, 1] as [Float] {
            let start = SIMD2<Float>(side * 0.30, -2.065)
            let end = SIMD2<Float>(side * 0.62, -1.74)
            let delta = end - start
            let length = simd_length(delta)
            _ = part(
                "front-light",
                .generateBox(size: [length, 0.03, 0.035]),
                ArenaMaterials.headlamp,
                at: [(start.x + end.x) / 2, -0.115, (start.y + end.y) / 2],
                orientation: simd_quatf(angle: atan2(-delta.y, delta.x), axis: [0, 1, 0])
            )
        }

        // Full-width rear light bar, with a small high stop lamp at the base of the rear glass.
        _ = part("rear-light", .generateBox(size: [1.62, 0.04, 0.04]), ArenaMaterials.neon, at: [0, 0.20, 2.085])
        _ = part("stop-lamp", .generateBox(size: [0.32, 0.03, 0.03]), ArenaMaterials.neon, at: [0, 0.31, 1.62])

        // Large flat rear wing on two struts.
        _ = part(
            "rear-wing",
            .generateBox(size: [1.74, 0.035, 0.40]),
            ArenaMaterials.paint,
            at: [0, 0.62, 1.90],
            orientation: simd_quatf(angle: -0.08, axis: [1, 0, 0])
        )
        for side in [-1, 1] as [Float] {
            _ = part(
                "wing-strut",
                .generateBox(size: [0.05, 0.34, 0.07]),
                ArenaMaterials.titanium,
                at: [side * 0.5, 0.46, 1.90]
            )
        }

        // Dark rear fascia with four round thruster nozzles. They glow while boost is active.
        _ = part("rear-fascia", .generateBox(size: [1.30, 0.24, 0.02]), ArenaMaterials.titanium, at: [0, -0.08, 2.085])
        var thrusters: [ModelEntity] = []
        for x in [-0.54, -0.18, 0.18, 0.54] as [Float] {
            let nozzle = part(
                "thruster-nozzle",
                .generateCylinder(height: 0.12, radius: 0.075),
                ArenaMaterials.nozzleIdle,
                at: [x, -0.08, 2.12],
                orientation: simd_quatf(angle: .pi / 2, axis: [1, 0, 0])
            )
            thrusters.append(nozzle)
        }

        // Light wheels: thin black tire, three crossing slim spoke bars.
        var wheels: [ModelEntity] = []
        let hubs: [SIMD3<Float>] = [
            [0.80, -0.02, -1.25],
            [-0.80, -0.02, -1.25],
            [0.80, -0.02, 1.28],
            [-0.80, -0.02, 1.28],
        ]
        for hub in hubs {
            let pivot = Entity()
            pivot.position = hub
            pivot.orientation = simd_quatf(angle: .pi / 2, axis: [0, 0, 1])
            let wheel = ModelEntity(
                mesh: .generateCylinder(height: 0.2, radius: 0.34),
                materials: [ArenaMaterials.tire]
            )
            for step in 0..<3 {
                let spoke = ModelEntity(
                    mesh: .generateBox(size: [0.04, 0.206, 0.56]),
                    materials: [ArenaMaterials.spoke]
                )
                spoke.orientation = simd_quatf(angle: Float(step) * .pi / 3, axis: [0, 1, 0])
                wheel.addChild(spoke)
            }
            pivot.addChild(wheel)
            car.addChild(pivot)
            wheels.append(wheel)
        }

        // Reaction-control jets. Each is a point emitter that only emits while its rotation is being pushed.
        // Pitch +1 raises the nose: gas leaves the nose underside going down and the rear deck going up.
        // Roll +1 drops the right side: gas leaves the right side going up and the left side going down.
        let jetSpecs: [(name: String, position: SIMD3<Float>, direction: SIMD3<Float>, pitch: Float, roll: Float)] = [
            ("rcs-nose-down", [0, -0.27, -1.80], [0, -1, 0], 1, 0),
            ("rcs-tail-up", [0, 0.31, 1.75], [0, 1, 0], 1, 0),
            ("rcs-nose-up", [0, 0.05, -1.80], [0, 1, 0], -1, 0),
            ("rcs-tail-down", [0, -0.28, 1.90], [0, -1, 0], -1, 0),
            ("rcs-right-up", [0.88, 0.09, 0.40], [0, 1, 0], 0, 1),
            ("rcs-left-down", [-0.76, -0.30, 0.40], [0, -1, 0], 0, 1),
            ("rcs-right-down", [0.76, -0.30, 0.40], [0, -1, 0], 0, -1),
            ("rcs-left-up", [-0.88, 0.09, 0.40], [0, 1, 0], 0, -1),
        ]
        var gas: [GasJet] = []
        for spec in jetSpecs {
            let jet = Entity()
            jet.name = spec.name
            jet.position = spec.position
            jet.components.set(gasEmitter(direction: spec.direction))
            car.addChild(jet)
            gas.append(GasJet(entity: jet, pitchSign: spec.pitch, rollSign: spec.roll))
        }

        var smoke: [ModelEntity] = []
        for index in 0..<3 {
            let puff = ModelEntity(
                mesh: .generateSphere(radius: 0.22),
                materials: [ArenaMaterials.smoke]
            )
            puff.position = [0, 0.25, chassisSize.z * 0.5 + 0.55 + Float(index) * 0.38]
            puff.scale = [0.2, 0.2, 0.2]
            car.addChild(puff)
            smoke.append(puff)
        }

        let spawn = ArenaLayout.spawnPosition
        car.position = SIMD3(Float(spawn.x), Float(spawn.y), Float(spawn.z))
        return (car, wheels, thrusters, smoke, gas)
    }

    private static func gasEmitter(direction: SIMD3<Float>) -> ParticleEmitterComponent {
        var emitter = ParticleEmitterComponent()
        emitter.isEmitting = false
        emitter.emitterShape = .point
        emitter.birthLocation = .surface
        emitter.birthDirection = .local
        emitter.emissionDirection = direction
        emitter.speed = 4
        emitter.speedVariation = 1.2
        emitter.mainEmitter.birthRate = 260
        emitter.mainEmitter.lifeSpan = 0.35
        emitter.mainEmitter.lifeSpanVariation = 0.1
        emitter.mainEmitter.size = 0.1
        emitter.mainEmitter.sizeVariation = 0.04
        emitter.mainEmitter.spreadingAngle = 0.3
        emitter.mainEmitter.blendMode = .additive
        emitter.mainEmitter.color = .evolving(
            start: .single(NSColor(red: 0.95, green: 1, blue: 1, alpha: 1)),
            end: .single(NSColor(red: 0.3, green: 0.85, blue: 1, alpha: 0))
        )
        return emitter
    }
}

/// Flat-shaded convex solids lofted through cross-sections. Triangles are wound outward
/// by checking each face against the solid's centroid, so ring order does not matter.
@MainActor
enum FacetedMesh {
    typealias Section = (w: Float, y: Float)

    /// Bottom-left, bottom-right, belt-right, top-right, top-left, belt-left.
    static func hexRing(z: Float, bottom: Section, belt: Section, top: Section) -> [SIMD3<Float>] {
        [
            SIMD3(-bottom.w, bottom.y, z), SIMD3(bottom.w, bottom.y, z),
            SIMD3(belt.w, belt.y, z), SIMD3(top.w, top.y, z),
            SIMD3(-top.w, top.y, z), SIMD3(-belt.w, belt.y, z),
        ]
    }

    static func quadRing(z: Float, bottom: Section, top: Section) -> [SIMD3<Float>] {
        [
            SIMD3(-bottom.w, bottom.y, z), SIMD3(bottom.w, bottom.y, z),
            SIMD3(top.w, top.y, z), SIMD3(-top.w, top.y, z),
        ]
    }

    static func loft(_ rings: [[SIMD3<Float>]]) -> MeshResource {
        var triangles: [(SIMD3<Float>, SIMD3<Float>, SIMD3<Float>)] = []
        for station in 0..<(rings.count - 1) {
            let near = rings[station]
            let far = rings[station + 1]
            for index in near.indices {
                let next = (index + 1) % near.count
                triangles.append((near[index], near[next], far[next]))
                triangles.append((near[index], far[next], far[index]))
            }
        }
        for cap in [rings[0], rings[rings.count - 1]] {
            for index in 1..<(cap.count - 1) {
                triangles.append((cap[0], cap[index], cap[index + 1]))
            }
        }
        return mesh(triangles)
    }

    private static func mesh(_ triangles: [(SIMD3<Float>, SIMD3<Float>, SIMD3<Float>)]) -> MeshResource {
        var sum = SIMD3<Float>.zero
        for triangle in triangles {
            sum += triangle.0 + triangle.1 + triangle.2
        }
        let centroid = sum / Float(triangles.count * 3)

        var positions: [SIMD3<Float>] = []
        var normals: [SIMD3<Float>] = []
        var indices: [UInt32] = []
        for triangle in triangles {
            let a = triangle.0
            var b = triangle.1
            var c = triangle.2
            var normal = simd_cross(b - a, c - a)
            guard simd_length(normal) > 1e-6 else { continue }
            if simd_dot(normal, (a + b + c) / 3 - centroid) < 0 {
                swap(&b, &c)
                normal = -normal
            }
            normal = simd_normalize(normal)
            let base = UInt32(positions.count)
            positions.append(contentsOf: [a, b, c])
            normals.append(contentsOf: [normal, normal, normal])
            indices.append(contentsOf: [base, base + 1, base + 2])
        }

        var descriptor = MeshDescriptor(name: "facets")
        descriptor.positions = MeshBuffer(positions)
        descriptor.normals = MeshBuffer(normals)
        descriptor.primitives = .triangles(indices)
        do {
            return try MeshResource.generate(from: [descriptor])
        } catch {
            return .generateBox(size: [1, 0.4, 2])
        }
    }
}
