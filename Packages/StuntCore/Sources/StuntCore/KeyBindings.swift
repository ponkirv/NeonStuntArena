/// A physical key, reduced to the fields the game reads. Arrow keys on macOS
/// also set the function and numeric-pad flags; those are not modifiers.
public struct PhysicalKey: Equatable, Sendable {
    public var keyCode: UInt16
    public var characters: String
    public var command: Bool
    public var control: Bool
    public var function: Bool
    public var numericPad: Bool

    public init(
        keyCode: UInt16,
        characters: String,
        command: Bool = false,
        control: Bool = false,
        function: Bool = false,
        numericPad: Bool = false
    ) {
        self.keyCode = keyCode
        self.characters = characters
        self.command = command
        self.control = control
        self.function = function
        self.numericPad = numericPad
    }
}

public enum PlayKey: Hashable, Sendable {
    case throttle
    case brake
    case steerLeft
    case steerRight
    case boost
    case reset
    case pause
    case camera
}

public enum KeyBindings {
    public static let arrowUp: UInt16 = 126
    public static let arrowDown: UInt16 = 125
    public static let arrowLeft: UInt16 = 123
    public static let arrowRight: UInt16 = 124
    public static let space: UInt16 = 49
    public static let escape: UInt16 = 53

    public static func isHeld(_ key: PlayKey) -> Bool {
        switch key {
        case .throttle, .brake, .steerLeft, .steerRight, .boost:
            true
        case .reset, .pause, .camera:
            false
        }
    }

    /// Command and Control chords are left for the system. Function and numeric-pad flags are not.
    public static func playKey(for key: PhysicalKey) -> PlayKey? {
        if key.command || key.control { return nil }
        switch key.keyCode {
        case arrowUp: return .throttle
        case arrowDown: return .brake
        case arrowLeft: return .steerLeft
        case arrowRight: return .steerRight
        case space: return .boost
        case escape: return .pause
        default: break
        }
        switch key.characters.lowercased() {
        case "w": return .throttle
        case "s": return .brake
        case "a": return .steerLeft
        case "d": return .steerRight
        case " ": return .boost
        case "r": return .reset
        case "c": return .camera
        default: return nil
        }
    }

    public static func driveInput(held: Set<PlayKey>, reset: Bool) -> DriveInput {
        let throttle = (held.contains(.throttle) ? 1.0 : 0) + (held.contains(.brake) ? -1.0 : 0)
        let steer = (held.contains(.steerRight) ? 1.0 : 0) + (held.contains(.steerLeft) ? -1.0 : 0)
        return DriveInput(
            throttle: throttle,
            steer: steer,
            boost: held.contains(.boost),
            reset: reset || held.contains(.reset)
        )
    }
}
