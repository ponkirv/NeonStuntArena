public struct VehicleSample: Equatable, Sendable {
    public var time: Double
    public var position: Vec3
    public var velocity: Vec3
    public var orientation: Quat
    public var isGrounded: Bool

    public init(time: Double, position: Vec3, velocity: Vec3, orientation: Quat, isGrounded: Bool) {
        self.time = time
        self.position = position
        self.velocity = velocity
        self.orientation = orientation
        self.isGrounded = isGrounded
    }
}

public struct TickOutcome: Equatable, Sendable {
    public var landing: LandingResult?
    public var newRingIDs: [Int]
    public var boostActive: Bool
    public var command: DriveCommand
    public var forces: WorldForces
    public var speedMPH: Double
    public var airborneTime: Double
    public var isAirborne: Bool

    public init(
        landing: LandingResult?,
        newRingIDs: [Int],
        boostActive: Bool,
        command: DriveCommand,
        forces: WorldForces,
        speedMPH: Double,
        airborneTime: Double,
        isAirborne: Bool
    ) {
        self.landing = landing
        self.newRingIDs = newRingIDs
        self.boostActive = boostActive
        self.command = command
        self.forces = forces
        self.speedMPH = speedMPH
        self.airborneTime = airborneTime
        self.isAirborne = isAirborne
    }
}

public struct GameSession: Equatable, Sendable {
    public private(set) var score: Int
    public private(set) var combo: Int
    public private(set) var boostFraction: Double
    public private(set) var objectives: ObjectiveBoard
    public private(set) var collectedRings: Set<Int>
    public let rules: Rules
    public let tuning: VehicleTuning
    public let rings: [RingSpec]

    private var boost: BoostMeter
    private var flight: FlightTracker
    private var lastTime: Double?
    /// False until the car has been grounded long enough after spawn or a reset.
    public private(set) var isSettled = false
    private var groundedSettleTime = 0.0

    public init(
        rules: Rules = .standard,
        tuning: VehicleTuning = .standard,
        rings: [RingSpec] = ArenaLayout.rings
    ) {
        self.rules = rules
        self.tuning = tuning
        self.rings = rings
        score = 0
        combo = 1
        objectives = ObjectiveBoard()
        collectedRings = []
        boost = BoostMeter(
            fraction: 1,
            drainPerSecond: rules.boostDrainPerSecond,
            refillPerSecond: rules.boostRefillPerSecond
        )
        boostFraction = boost.fraction
        flight = FlightTracker()
        lastTime = nil
        isSettled = false
        groundedSettleTime = 0
    }

    public var collectedRingCount: Int { collectedRings.count }
    public var ringCount: Int { rings.count }

    public mutating func reset() {
        score = 0
        combo = 1
        objectives = ObjectiveBoard()
        collectedRings = []
        boost = BoostMeter(
            fraction: 1,
            drainPerSecond: rules.boostDrainPerSecond,
            refillPerSecond: rules.boostRefillPerSecond
        )
        boostFraction = boost.fraction
        flight = FlightTracker()
        lastTime = nil
        isSettled = false
        groundedSettleTime = 0
    }

    /// The car left the arena and was put back at the spawn. Counts as a crash: the combo drops to 1,
    /// the score stays, and the car must settle again before anything scores.
    public mutating func noteOutOfBounds() {
        combo = 1
        isSettled = false
        groundedSettleTime = 0
        flight = FlightTracker()
    }

    public mutating func advance(sample: VehicleSample, input: DriveInput, deltaTime: Double) -> TickOutcome {
        if let lastTime, sample.time + 1e-4 < lastTime {
            return outcome(sample: sample, input: input, boostActive: boost.fraction > 0 && input.boost, landing: nil, newRings: [])
        }
        lastTime = sample.time

        let boostActive = boost.advance(held: input.boost, deltaTime: deltaTime)
        boostFraction = boost.fraction

        if input.reset {
            isSettled = false
            groundedSettleTime = 0
            flight = FlightTracker()
        }

        if !isSettled {
            if input.reset || !sample.isGrounded {
                groundedSettleTime = 0
            } else {
                groundedSettleTime += max(0, deltaTime)
            }
            if groundedSettleTime + 1e-9 >= rules.settleGroundedDuration {
                isSettled = true
            }
            flight = FlightTracker()
            return outcome(sample: sample, input: input, boostActive: boostActive, landing: nil, newRings: [])
        }

        let speed = Units.milesPerHour(metersPerSecond: sample.velocity.length)
        objectives.noteSpeed(milesPerHour: speed, rules: rules)

        var newRings: [Int] = []
        for ring in rings where !collectedRings.contains(ring.id) && ring.contains(sample.position) {
            collectedRings.insert(ring.id)
            newRings.append(ring.id)
        }
        newRings.sort()
        objectives.noteRingCount(collectedRings.count, required: rings.count)

        let landing = flight.consume(
            sample: sample,
            reset: input.reset,
            rules: rules,
            combo: combo,
            score: score
        )
        if flight.isAirborne {
            objectives.noteAirtime(flight.airborneTime(at: sample.time), rules: rules)
        }
        if let landing {
            score = landing.scoreAfter
            combo = landing.comboAfter
            objectives.noteLanding(landing)
            objectives.noteAirtime(landing.airtime, rules: rules)
        }

        return outcome(sample: sample, input: input, boostActive: boostActive, landing: landing, newRings: newRings)
    }

    private func outcome(
        sample: VehicleSample,
        input: DriveInput,
        boostActive: Bool,
        landing: LandingResult?,
        newRings: [Int]
    ) -> TickOutcome {
        let command = ControlMapping.command(
            input: input,
            isGrounded: sample.isGrounded,
            boostActive: boostActive,
            tuning: tuning
        )
        let applied = VehicleDynamics.forces(
            command: command,
            velocity: sample.velocity,
            orientation: sample.orientation,
            isGrounded: sample.isGrounded,
            tuning: tuning
        )
        return TickOutcome(
            landing: landing,
            newRingIDs: newRings,
            boostActive: boostActive,
            command: command,
            forces: applied,
            speedMPH: Units.milesPerHour(metersPerSecond: sample.velocity.length),
            airborneTime: flight.airborneTime(at: sample.time),
            isAirborne: flight.isAirborne
        )
    }
}

struct FlightTracker: Equatable, Sendable {
    var isAirborne = false
    var takeoffTime = 0.0
    var flips = FlipAccumulator()
    var previous = Quat.identity
    var hasPrevious = false

    mutating func consume(
        sample: VehicleSample,
        reset: Bool,
        rules: Rules,
        combo: Int,
        score: Int
    ) -> LandingResult? {
        if reset {
            isAirborne = false
            flips.reset()
            previous = sample.orientation
            hasPrevious = true
            return nil
        }

        if sample.isGrounded {
            var landing: LandingResult?
            if isAirborne {
                if hasPrevious {
                    flips.integrate(from: previous, to: sample.orientation)
                }
                let upDot = sample.orientation.act(Vec3.yAxis).y
                let airtime = max(0, sample.time - takeoffTime)
                landing = Scorer.resolve(
                    airtime: airtime,
                    pitch: flips.pitch,
                    roll: flips.roll,
                    upDot: upDot,
                    combo: combo,
                    score: score,
                    rules: rules
                )
                isAirborne = false
                flips.reset()
            }
            previous = sample.orientation
            hasPrevious = true
            return landing
        }

        if !isAirborne {
            isAirborne = true
            takeoffTime = sample.time
            flips.reset()
            previous = sample.orientation
            hasPrevious = true
            return nil
        }

        if hasPrevious {
            flips.integrate(from: previous, to: sample.orientation)
        }
        previous = sample.orientation
        hasPrevious = true
        return nil
    }

    func airborneTime(at time: Double) -> Double {
        guard isAirborne else { return 0 }
        return max(0, time - takeoffTime)
    }
}
