import AppKit
import StuntCore
import SwiftUI

@MainActor
struct KeyCapture: NSViewRepresentable {
    var model: GameModel

    func makeNSView(context: Context) -> KeyView {
        KeyView(model: model)
    }

    func updateNSView(_ nsView: KeyView, context: Context) {
        nsView.model = model
    }

    static func dismantleNSView(_ nsView: KeyView, coordinator: Coordinator) {
        nsView.stop()
    }
}

@MainActor
final class KeyView: NSView {
    var model: GameModel
    private var monitor: Any?

    init(model: GameModel) {
        self.model = model
        super.init(frame: .zero)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("KeyView is created in code")
    }

    override var acceptsFirstResponder: Bool { true }
    override var isOpaque: Bool { false }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        guard let window else {
            stop()
            return
        }
        window.makeFirstResponder(self)
        start()
    }

    func start() {
        guard monitor == nil else { return }
        // AppKit delivers local monitors on the main thread. The handler is
        // not annotated main-actor isolated, and KeyView is. The hop returns
        // Bool: `assumeIsolated` requires a Sendable result, and NSEvent is not.
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .keyUp]) { [weak self] event in
            let consumed = MainActor.assumeIsolated { () -> Bool in
                guard let self else { return false }
                return self.handle(KeyFact(event))
            }
            return consumed ? nil : event
        }
    }

    func stop() {
        guard let monitor else { return }
        NSEvent.removeMonitor(monitor)
        self.monitor = nil
    }

    /// True when the event was consumed.
    private func handle(_ fact: KeyFact) -> Bool {
        guard let key = KeyBindings.playKey(for: fact.physicalKey) else { return false }
        if fact.isKeyUp {
            if KeyBindings.isHeld(key) {
                model.set(key, held: false)
            }
            return true
        }
        if fact.isRepeat { return true }
        switch key {
        case .throttle, .brake, .steerLeft, .steerRight, .boost:
            model.set(key, held: true)
        case .pause:
            model.togglePause()
        case .reset:
            model.queueReset()
        case .camera:
            model.cycleCamera()
        }
        return true
    }
}

/// The key fields the game reads, copied on the main actor from `NSEvent`.
private struct KeyFact: Sendable {
    var keyCode: UInt16
    var characters: String?
    var command: Bool
    var control: Bool
    var function: Bool
    var numericPad: Bool
    var isRepeat: Bool
    var isKeyUp: Bool

    @MainActor
    init(_ event: NSEvent) {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        keyCode = event.keyCode
        characters = event.charactersIgnoringModifiers
        command = flags.contains(.command)
        control = flags.contains(.control)
        function = flags.contains(.function)
        numericPad = flags.contains(.numericPad)
        isRepeat = event.isARepeat
        isKeyUp = event.type == .keyUp
    }

    var physicalKey: PhysicalKey {
        PhysicalKey(
            keyCode: keyCode,
            characters: characters ?? "",
            command: command,
            control: control,
            function: function,
            numericPad: numericPad
        )
    }
}
