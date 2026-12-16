import Foundation
import Observation
import StuntCore

enum CameraMode: Equatable {
    case chase
    case hood
}

struct TrickBanner: Equatable {
    var token: Int
    var title: String
    var lines: [String]
    var points: Int?
    var isCrash: Bool
}

@MainActor
@Observable
final class GameModel {
    private(set) var session = GameSession()
    private(set) var speedMPH = 0.0
    private(set) var airborneTime = 0.0
    private(set) var isAirborne = false
    private(set) var restartToken = 0
    private(set) var banner: TrickBanner?
    var cameraMode: CameraMode = .chase
    var isPaused = false

    private var held: Set<PlayKey> = []
    private var resetQueued = false
    private var bannerTask: Task<Void, Never>?
    private var nextBannerToken = 0

    var isResetQueued: Bool { resetQueued }

    func set(_ control: PlayKey, held isHeld: Bool) {
        if isHeld {
            held.insert(control)
        } else {
            held.remove(control)
        }
    }

    func queueReset() {
        resetQueued = true
    }

    func togglePause() {
        isPaused.toggle()
        if isPaused {
            held.removeAll()
        }
    }

    func resume() {
        isPaused = false
    }

    func restart() {
        bannerTask?.cancel()
        banner = nil
        session.reset()
        speedMPH = 0
        airborneTime = 0
        isAirborne = false
        held.removeAll()
        resetQueued = false
        isPaused = false
        restartToken += 1
    }

    func cycleCamera() {
        cameraMode = cameraMode == .chase ? .hood : .chase
    }

    #if DEBUG
    /// Scripted keys that replace the keyboard while a press demo or still is running.
    var scriptedKeys: Set<PlayKey>?
    #endif

    func advance(sample: VehicleSample, deltaTime: Double) -> TickOutcome {
        var input = KeyBindings.driveInput(held: held, reset: resetQueued)
        #if DEBUG
        if let scriptedKeys {
            input = KeyBindings.driveInput(held: scriptedKeys, reset: resetQueued)
        }
        #endif
        resetQueued = false
        let outcome = session.advance(sample: sample, input: input, deltaTime: deltaTime)
        speedMPH = outcome.speedMPH
        airborneTime = outcome.airborneTime
        isAirborne = outcome.isAirborne
        if let landing = outcome.landing {
            present(landing)
        }
        return outcome
    }

    private func present(_ landing: LandingResult) {
        let showScore = landing.pointsAwarded > 0
        let showCrash = landing.kind == .crash
        guard showScore || showCrash else { return }

        nextBannerToken += 1
        let token = nextBannerToken
        if showCrash {
            banner = TrickBanner(
                token: token,
                title: String(localized: "trick.crash"),
                lines: [String(localized: "trick.comboLost")],
                points: nil,
                isCrash: true
            )
        } else {
            var lines: [String] = landing.tricks.map { trick in
                "\(L10n.trick(trick.kind))  \(L10n.halfTurns(trick.halfTurns))"
            }
            if landing.airtime >= 0.25 {
                lines.append(L10n.airtime(landing.airtime))
            }
            let title = landing.tricks.first.map { L10n.trick($0.kind) } ?? String(localized: "hud.airtimeTitle")
            banner = TrickBanner(
                token: token,
                title: title,
                lines: lines,
                points: landing.pointsAwarded,
                isCrash: false
            )
        }

        scheduleBannerClear(token: token)
    }

    /// The car left the arena and was put back at the spawn. Counts as a crash: the combo drops, the score stays.
    func respawnAfterFall() {
        session.noteOutOfBounds()
        nextBannerToken += 1
        let token = nextBannerToken
        banner = TrickBanner(
            token: token,
            title: String(localized: "trick.outOfBounds"),
            lines: [String(localized: "trick.comboLost")],
            points: nil,
            isCrash: true
        )
        scheduleBannerClear(token: token)
    }

    private func scheduleBannerClear(token: Int) {
        bannerTask?.cancel()
        bannerTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(2.8))
            guard !Task.isCancelled, self.banner?.token == token else { return }
            self.banner = nil
        }
    }
}

@MainActor
enum L10n {
    static func trick(_ kind: TrickKind) -> String {
        switch kind {
        case .backflip:
            String(localized: "trick.backflip")
        case .frontflip:
            String(localized: "trick.frontflip")
        case .barrelRoll:
            String(localized: "trick.barrelRoll")
        }
    }

    static func halfTurns(_ count: Int) -> String {
        String(format: String(localized: "trick.halfTurns"), locale: .current, count)
    }

    static func airtime(_ seconds: Double) -> String {
        String(format: String(localized: "hud.airtime"), locale: .current, seconds)
    }

    static func liveAirtime(_ seconds: Double) -> String {
        String(format: String(localized: "hud.air"), locale: .current, seconds)
    }

    static func objective(_ id: ObjectiveID) -> String {
        switch id {
        case .reach60MPH:
            String(localized: "objective.reach60MPH")
        case .landBackflip:
            String(localized: "objective.landBackflip")
        case .collectAllRings:
            String(localized: "objective.collectAllRings")
        case .airtimeTwoSeconds:
            String(localized: "objective.airtimeTwoSeconds")
        }
    }

    static func objectiveAccessibility(title: String, complete: Bool) -> String {
        if complete {
            String(format: String(localized: "a11y.objective.complete"), locale: .current, title)
        } else {
            String(format: String(localized: "a11y.objective.incomplete"), locale: .current, title)
        }
    }

    static func score(_ value: Int) -> String {
        String(format: String(localized: "a11y.score"), locale: .current, value)
    }

    static func speed(_ mph: Int) -> String {
        String(format: String(localized: "a11y.speed"), locale: .current, mph)
    }

    static func boost(percent: Int) -> String {
        String(format: String(localized: "a11y.boost"), locale: .current, percent)
    }
}
