/// The out-of-bounds safety net: the walls should keep the car in, and this catches the rest.
public enum ArenaBounds {
    /// Farthest |x| or |z| the car may reach: past the outer wall face, plus a margin.
    public static let horizontalLimit = ArenaLayout.halfExtent + ArenaLayout.wallThickness + ArenaLayout.outOfBoundsMargin

    public static func isOutOfBounds(_ position: Vec3) -> Bool {
        position.y < ArenaLayout.fallLimitY
            || abs(position.x) > horizontalLimit
            || abs(position.z) > horizontalLimit
    }
}
