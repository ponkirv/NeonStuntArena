import Testing
@testable import StuntCore

private func key(
    _ characters: String,
    code: UInt16 = 0,
    command: Bool = false,
    control: Bool = false,
    function: Bool = false,
    numericPad: Bool = false
) -> PhysicalKey {
    PhysicalKey(
        keyCode: code,
        characters: characters,
        command: command,
        control: control,
        function: function,
        numericPad: numericPad
    )
}

@Test func everyDocumentedKeyProducesTheMatchingInput() {
    let cases: [(PhysicalKey, PlayKey, DriveInput)] = [
        (key("w"), .throttle, DriveInput(throttle: 1)),
        (key("", code: KeyBindings.arrowUp), .throttle, DriveInput(throttle: 1)),
        (key("s"), .brake, DriveInput(throttle: -1)),
        (key("", code: KeyBindings.arrowDown), .brake, DriveInput(throttle: -1)),
        (key("a"), .steerLeft, DriveInput(steer: -1)),
        (key("", code: KeyBindings.arrowLeft, function: true, numericPad: true), .steerLeft, DriveInput(steer: -1)),
        (key("d"), .steerRight, DriveInput(steer: 1)),
        (key("", code: KeyBindings.arrowRight, function: true, numericPad: true), .steerRight, DriveInput(steer: 1)),
        (key(" "), .boost, DriveInput(boost: true)),
        (key("", code: KeyBindings.space), .boost, DriveInput(boost: true)),
        (key("r"), .reset, DriveInput(reset: true)),
        (key("c"), .camera, .idle),
        (key("", code: KeyBindings.escape), .pause, .idle),
    ]

    for (physical, play, expected) in cases {
        #expect(KeyBindings.playKey(for: physical) == play)
        let held: Set<PlayKey> = KeyBindings.isHeld(play) ? [play] : []
        let input = KeyBindings.driveInput(held: held, reset: play == .reset)
        #expect(input == expected)
    }
}

@Test func commandAndControlChordsDoNotDriveAndArrowFlagsDoNotBlockSteer() {
    let commandD = key("d", command: true)
    let controlLeft = key("", code: KeyBindings.arrowLeft, control: true, function: true, numericPad: true)
    #expect(KeyBindings.playKey(for: commandD) == nil)
    #expect(KeyBindings.playKey(for: controlLeft) == nil)

    let arrow = key("", code: KeyBindings.arrowRight, function: true, numericPad: true)
    #expect(KeyBindings.playKey(for: arrow) == .steerRight)
    let input = KeyBindings.driveInput(held: [.steerRight, .throttle], reset: false)
    #expect(input.throttle == 1)
    #expect(input.steer == 1)
    #expect(!input.boost)
    #expect(!input.reset)
}

@Test func oppositeSteerKeysCancel() {
    let input = KeyBindings.driveInput(held: [.steerLeft, .steerRight, .throttle, .brake], reset: false)
    #expect(input.steer == 0)
    #expect(input.throttle == 0)
}
