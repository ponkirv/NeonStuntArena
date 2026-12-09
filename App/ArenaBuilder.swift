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

    static let paint: SimpleMaterial = {
        var material = SimpleMaterial()
        material.color = .init(tint: NSColor(red: 0.9, green: 0.92, blue: 0.95, alpha: 1))
        material.metallic = .init(floatLiteral: 0.72)
        material.roughness = .init(floatLiteral: 0.22)
        return material
    }()

    static let glass: SimpleMaterial = {
        var material = SimpleMaterial()
        material.color = .init(tint: NSColor(red: 0.04, green: 0.05, blue: 0.07, alpha: 1))
        material.metallic = .init(floatLiteral: 0.15)
        material.roughness = .init(floatLiteral: 0.08)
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

    static let thruster = UnlitMaterial(
        color: NSColor(red: 1, green: 0.42, blue: 0.14, alpha: 1),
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

@MainActor
struct ArenaBuild {
    var root: Entity
    var car: ModelEntity
    var wheels: [ModelEntity]
    var thrusters: [ModelEntity]
    var smoke: [ModelEntity]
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

    private static func addWalls(to root: Entity) {
        for (index, wall) in ArenaLayout.walls.enumerated() {
            let size = SIMD3<Float>(Float(wall.size.x), Float(wall.size.y), Float(wall.size.z))
            let entity = ModelEntity(mesh: .generateBox(size: size), materials: [ArenaMaterials.dark])
            entity.name = "wall-\(index)"
            entity.position = SIMD3(Float(wall.position.x), Float(wall.position.y), Float(wall.position.z))
            let shape = ShapeResource.generateBox(size: size)
            entity.components.set(CollisionComponent(shapes: [shape]))
            entity.components.set(PhysicsBodyComponent(massProperties: .default, material: ArenaMaterials.track, mode: .static))

            let capHeight: Float = 0.08
            let cap = ModelEntity(
                mesh: .generateBox(size: [size.x, capHeight, size.z]),
                materials: [ArenaMaterials.neon]
            )
            cap.position = [0, size.y / 2 + capHeight / 2, 0]
            entity.addChild(cap)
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

    private static func makeCar() -> (car: ModelEntity, wheels: [ModelEntity], thrusters: [ModelEntity], smoke: [ModelEntity]) {
        let tuning = VehicleTuning.standard
        let chassisSize = SIMD3<Float>(
            Float(tuning.chassisSize.x),
            Float(tuning.chassisSize.y),
            Float(tuning.chassisSize.z)
        )
        let car = ModelEntity(
            mesh: .generateBox(size: [chassisSize.x * 0.92, 0.36, chassisSize.z * 0.96], cornerRadius: 0.05),
            materials: [ArenaMaterials.paint]
        )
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

        let cabin = ModelEntity(
            mesh: .generateBox(size: [1.28, 0.36, 1.35], cornerRadius: 0.06),
            materials: [ArenaMaterials.glass]
        )
        cabin.position = [0, 0.3, 0.25]
        car.addChild(cabin)

        let hood = ModelEntity(
            mesh: .generateBox(size: [1.55, 0.1, 1.25], cornerRadius: 0.03),
            materials: [ArenaMaterials.paint]
        )
        hood.position = [0, 0.14, -1.15]
        car.addChild(hood)

        let spoiler = ModelEntity(
            mesh: .generateBox(size: [1.45, 0.05, 0.28]),
            materials: [ArenaMaterials.dark]
        )
        spoiler.position = [0, 0.52, 1.72]
        car.addChild(spoiler)

        for side in [-1, 1] as [Float] {
            let skirt = ModelEntity(
                mesh: .generateBox(size: [0.06, 0.05, chassisSize.z * 0.72]),
                materials: [ArenaMaterials.neon]
            )
            skirt.position = [side * (chassisSize.x * 0.46), -0.08, 0]
            car.addChild(skirt)

            let lamp = ModelEntity(
                mesh: .generateBox(size: [0.28, 0.08, 0.06]),
                materials: [ArenaMaterials.headlamp]
            )
            lamp.position = [side * 0.48, 0.08, -chassisSize.z * 0.48]
            car.addChild(lamp)

            let tail = ModelEntity(
                mesh: .generateBox(size: [0.32, 0.08, 0.05]),
                materials: [ArenaMaterials.neon]
            )
            tail.position = [side * 0.5, 0.12, chassisSize.z * 0.48]
            car.addChild(tail)
        }

        var wheels: [ModelEntity] = []
        let hubs: [SIMD3<Float>] = [
            [0.78, -0.02, -1.25],
            [-0.78, -0.02, -1.25],
            [0.78, -0.02, 1.28],
            [-0.78, -0.02, 1.28],
        ]
        for hub in hubs {
            let pivot = Entity()
            pivot.position = hub
            pivot.orientation = simd_quatf(angle: .pi / 2, axis: [0, 0, 1])
            let wheel = ModelEntity(
                mesh: .generateCylinder(height: 0.24, radius: 0.34),
                materials: [ArenaMaterials.tire]
            )
            pivot.addChild(wheel)
            car.addChild(pivot)
            wheels.append(wheel)
        }

        var thrusters: [ModelEntity] = []
        for side in [-1, 1] as [Float] {
            let flame = ModelEntity(
                mesh: .generateCylinder(height: 0.45, radius: 0.12),
                materials: [ArenaMaterials.thruster]
            )
            flame.position = [side * 0.42, 0.02, chassisSize.z * 0.5 + 0.15]
            flame.orientation = simd_quatf(angle: .pi / 2, axis: [1, 0, 0])
            flame.scale = [0.4, 0.4, 0.4]
            car.addChild(flame)
            thrusters.append(flame)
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
        return (car, wheels, thrusters, smoke)
    }
}
