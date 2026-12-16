#if DEBUG
import Foundation
import simd
import StuntCore
import os

enum ScenePressLog {
    static let logger = Logger(subsystem: "personal.neonstuntarena", category: "press")
}

/// DEBUG-only launch arguments for press captures. Never compiled into Release.
///
/// - -pressDemo: scripted run down the large ramp, boosted backflip with gas jets, landing, then repeat.
/// - -pressShot <hero|overview|air|boost|hud>: a still setup for one screenshot.
enum PressMode: Equatable {
    case none
    case demo
    case shot(Shot)

    enum Shot: String {
        case hero
        case overview
        case air
        case boost
        case hud
    }

    static let current: PressMode = {
        let arguments = CommandLine.arguments
        if let index = arguments.firstIndex(of: "-pressShot"),
           index + 1 < arguments.count,
           let shot = Shot(rawValue: arguments[index + 1]) {
            return .shot(shot)
        }
        if arguments.contains("-pressDemo") { return .demo }
        return .none
    }()

    /// Where a run starts: in line with the large ramp, which sits at x = 20 and climbs toward -Z.
    static let runStart = SIMD3<Float>(20, 0.5, 26)
}

/// Scripted inputs for the press demo, decided from the car's pose each frame.
struct PressDriver {
    enum Phase {
        case runUp
        case climb
        case flip
        case level
        case landed
    }

    private(set) var phase = Phase.runUp
    private var phaseTime = 0.0
    private var airborneTime = 0.0
    private var turned = 0.0
    private var lastPitch: Double?
    private var lastUp: SIMD3<Float>?
    private var wasAirborne = false

    var wantsRestart: Bool { phase == .landed && phaseTime > 2.2 }
    /// True once the car is back on the ground after the jump, so the demo can stop it before the wall.
    var isLanded: Bool { phase == .landed }

    mutating func reset() {
        phase = .runUp
        phaseTime = 0
        airborneTime = 0
        turned = 0
        lastPitch = nil
        lastUp = nil
        wasAirborne = false
    }

    /// Signed rotation about the car's right axis since the previous frame, in radians.
    /// Positive raises the nose. Uses the change in the car's up vector, so it stays
    /// continuous through a full flip, unlike the nose angle above the horizon.
    static func pitchStep(from previous: SIMD3<Float>, to current: SIMD3<Float>, right: SIMD3<Float>) -> Double {
        let a = previous - right * simd_dot(previous, right)
        let b = current - right * simd_dot(current, right)
        guard simd_length(a) > 1e-4, simd_length(b) > 1e-4 else { return 0 }
        let sinTerm = simd_dot(simd_cross(a, b), right)
        let cosTerm = simd_dot(a, b)
        return Double(atan2(sinTerm, cosTerm))
    }

    mutating func update(position: SIMD3<Float>, orientation: simd_quatf, airborne: Bool, deltaTime: Double) -> Set<PlayKey> {
        phaseTime += deltaTime
        let up = orientation.act(SIMD3<Float>(0, 1, 0))
        let right = orientation.act(SIMD3<Float>(1, 0, 0))
        if airborne {
            airborneTime += deltaTime
        }
        if airborne != wasAirborne {
            let air = airborneTime
            let turn = turned
            ScenePressLog.logger.info("press airborne=\(airborne, privacy: .public) airtime=\(air, privacy: .public) turned=\(turn, privacy: .public) z=\(position.z, privacy: .public) y=\(position.y, privacy: .public)")
            wasAirborne = airborne
            if airborne { airborneTime = 0 }
        }
        var keys: Set<PlayKey> = []
        switch phase {
        case .runUp:
            keys = [.throttle]
            if position.z < 6 { enter(.climb) }
        case .climb:
            // No boost on the ramp: at full speed the jump carries past the far wall.
            keys = [.throttle]
            if airborne {
                if airborneTime > 0.06 { enter(.flip) }
            }
        case .flip:
            keys = [.brake, .boost]
            if let lastUp {
                turned += Self.pitchStep(from: lastUp, to: up, right: right)
            }
            lastUp = up
            // Stop the flip once most of a full turn is done, so the car lands on its wheels.
            if phaseTime > 0.55 || !airborne {
                enter(.level)
            }
        case .level:
            if airborne {
                if let lastUp {
                    turned += Self.pitchStep(from: lastUp, to: up, right: right)
                }
                lastUp = up
                // Counter-rotate to kill the backflip spin, then coast to the landing.
                if phaseTime < 0.32 { keys = [.throttle, .boost] }
            } else {
                enter(.landed)
            }
        case .landed:
            break
        }
        return keys
    }

    private mutating func enter(_ next: Phase) {
        phase = next
        phaseTime = 0
    }
}
#endif
