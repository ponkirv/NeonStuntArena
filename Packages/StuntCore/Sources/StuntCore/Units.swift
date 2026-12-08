public enum Units {
    /// Exact statute-mile conversion: 1 mph = 0.44704 m/s.
    public static let metersPerSecondPerMilePerHour = 0.44704

    public static func milesPerHour(metersPerSecond: Double) -> Double {
        metersPerSecond / metersPerSecondPerMilePerHour
    }

    public static func metersPerSecond(milesPerHour: Double) -> Double {
        milesPerHour * metersPerSecondPerMilePerHour
    }
}
