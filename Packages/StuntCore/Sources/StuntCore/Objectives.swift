public enum ObjectiveID: String, CaseIterable, Sendable, Identifiable {
    case reach60MPH
    case landBackflip
    case collectAllRings
    case airtimeTwoSeconds

    public var id: String { rawValue }
}

public struct ObjectiveStatus: Equatable, Sendable, Identifiable {
    public var id: ObjectiveID
    public var isComplete: Bool

    public init(id: ObjectiveID, isComplete: Bool) {
        self.id = id
        self.isComplete = isComplete
    }
}

public struct ObjectiveBoard: Equatable, Sendable {
    public private(set) var completed: Set<ObjectiveID>

    public init(completed: Set<ObjectiveID> = []) {
        self.completed = completed
    }

    public func isComplete(_ id: ObjectiveID) -> Bool {
        completed.contains(id)
    }

    public var statuses: [ObjectiveStatus] {
        ObjectiveID.allCases.map { ObjectiveStatus(id: $0, isComplete: completed.contains($0)) }
    }

    public mutating func noteSpeed(milesPerHour: Double, rules: Rules) {
        if milesPerHour >= rules.speedObjectiveMPH {
            completed.insert(.reach60MPH)
        }
    }

    public mutating func noteAirtime(_ airtime: Double, rules: Rules) {
        if airtime >= rules.airtimeObjectiveSeconds {
            completed.insert(.airtimeTwoSeconds)
        }
    }

    public mutating func noteLanding(_ landing: LandingResult) {
        let landedBackflip = landing.kind == .clean && landing.tricks.contains { trick in
            trick.kind == .backflip && trick.halfTurns >= 1
        }
        if landedBackflip {
            completed.insert(.landBackflip)
        }
    }

    public mutating func noteRingCount(_ count: Int, required: Int) {
        if required > 0 && count >= required {
            completed.insert(.collectAllRings)
        }
    }
}
