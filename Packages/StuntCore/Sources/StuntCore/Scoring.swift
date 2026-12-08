public enum TrickKind: Equatable, Sendable {
    case backflip
    case frontflip
    case barrelRoll
}

public enum LandingKind: Equatable, Sendable {
    case clean
    case awkward
    case crash
}

public struct LandedTrick: Equatable, Sendable {
    public var kind: TrickKind
    /// How many 180° increments were completed. A clean 360° flip is 2.
    public var halfTurns: Int
    /// Points for this trick before the combo multiplier.
    public var points: Int

    public init(kind: TrickKind, halfTurns: Int, points: Int) {
        self.kind = kind
        self.halfTurns = halfTurns
        self.points = points
    }
}

public struct LandingResult: Equatable, Sendable {
    public var kind: LandingKind
    public var airtime: Double
    public var tricks: [LandedTrick]
    /// Airtime points before the combo multiplier. Zero when the hop is too short or the landing is not clean.
    public var airtimePoints: Int
    public var pointsAwarded: Int
    public var comboMultiplierUsed: Int
    public var comboAfter: Int
    public var scoreAfter: Int

    public init(
        kind: LandingKind,
        airtime: Double,
        tricks: [LandedTrick],
        airtimePoints: Int,
        pointsAwarded: Int,
        comboMultiplierUsed: Int,
        comboAfter: Int,
        scoreAfter: Int
    ) {
        self.kind = kind
        self.airtime = airtime
        self.tricks = tricks
        self.airtimePoints = airtimePoints
        self.pointsAwarded = pointsAwarded
        self.comboMultiplierUsed = comboMultiplierUsed
        self.comboAfter = comboAfter
        self.scoreAfter = scoreAfter
    }
}

public enum Scorer {
    public static func landingKind(upDot: Double, rules: Rules) -> LandingKind {
        if upDot < rules.crashUpDot {
            return .crash
        }
        if upDot >= rules.cleanLandingUpDot {
            return .clean
        }
        return .awkward
    }

    public static func tricks(pitch: Double, roll: Double, rules: Rules) -> [LandedTrick] {
        var found: [LandedTrick] = []
        let backCount = pitch > 0
            ? FlipAccumulator.halfTurnCount(radians: pitch, slackRadians: rules.halfTurnSlackRadians)
            : 0
        let frontCount = pitch < 0
            ? FlipAccumulator.halfTurnCount(radians: pitch, slackRadians: rules.halfTurnSlackRadians)
            : 0
        let rollCount = FlipAccumulator.halfTurnCount(radians: roll, slackRadians: rules.halfTurnSlackRadians)
        if backCount > 0 {
            found.append(LandedTrick(
                kind: .backflip,
                halfTurns: backCount,
                points: backCount * rules.backflipPointsPerHalfTurn
            ))
        }
        if frontCount > 0 {
            found.append(LandedTrick(
                kind: .frontflip,
                halfTurns: frontCount,
                points: frontCount * rules.frontflipPointsPerHalfTurn
            ))
        }
        if rollCount > 0 {
            found.append(LandedTrick(
                kind: .barrelRoll,
                halfTurns: rollCount,
                points: rollCount * rules.barrelRollPointsPerHalfTurn
            ))
        }
        return found
    }

    /// Awards flip and airtime points only for a clean landing. A crash clears the combo.
    /// An awkward landing (on the side, still right-side-ish of upside down) scores nothing and leaves the combo alone.
    public static func resolve(
        airtime: Double,
        pitch: Double,
        roll: Double,
        upDot: Double,
        combo: Int,
        score: Int,
        rules: Rules
    ) -> LandingResult {
        let kind = landingKind(upDot: upDot, rules: rules)
        let recognized = tricks(pitch: pitch, roll: roll, rules: rules)
        let safeCombo = max(1, combo)
        let safeScore = max(0, score)

        guard kind == .clean else {
            let comboAfter = kind == .crash ? 1 : safeCombo
            return LandingResult(
                kind: kind,
                airtime: max(0, airtime),
                tricks: recognized,
                airtimePoints: 0,
                pointsAwarded: 0,
                comboMultiplierUsed: safeCombo,
                comboAfter: comboAfter,
                scoreAfter: safeScore
            )
        }

        let airtimePoints = airtime >= rules.minimumAirtimeToScore
            ? Int((max(0, airtime) * Double(rules.airtimePointsPerSecond)).rounded())
            : 0
        let trickPoints = recognized.reduce(0) { $0 + $1.points }
        let base = airtimePoints + trickPoints
        guard base > 0 else {
            return LandingResult(
                kind: .clean,
                airtime: max(0, airtime),
                tricks: recognized,
                airtimePoints: 0,
                pointsAwarded: 0,
                comboMultiplierUsed: safeCombo,
                comboAfter: safeCombo,
                scoreAfter: safeScore
            )
        }

        let awarded = base * safeCombo
        let comboAfter = min(rules.maxCombo, safeCombo + 1)
        return LandingResult(
            kind: .clean,
            airtime: max(0, airtime),
            tricks: recognized,
            airtimePoints: airtimePoints,
            pointsAwarded: awarded,
            comboMultiplierUsed: safeCombo,
            comboAfter: comboAfter,
            scoreAfter: safeScore + awarded
        )
    }
}
