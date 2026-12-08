public struct BoostMeter: Equatable, Sendable {
    public private(set) var fraction: Double
    public let drainPerSecond: Double
    public let refillPerSecond: Double

    public init(fraction: Double = 1, drainPerSecond: Double, refillPerSecond: Double) {
        self.fraction = min(1, max(0, fraction))
        self.drainPerSecond = drainPerSecond
        self.refillPerSecond = refillPerSecond
    }

    /// Boost is active only when the button is held and the meter was not empty
    /// at the start of the step. Holding the button on an empty meter does not refill it.
    @discardableResult
    public mutating func advance(held: Bool, deltaTime: Double) -> Bool {
        let dt = max(0, deltaTime)
        if held && fraction > 0 {
            fraction = max(0, fraction - drainPerSecond * dt)
            return true
        }
        if !held {
            fraction = min(1, fraction + refillPerSecond * dt)
        }
        return false
    }
}
