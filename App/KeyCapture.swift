import AppKit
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
        if fact.command || fact.control { return false }
        guard let action = Self.action(for: fact) else { return false }
        if fact.isKeyUp {
            if case .held(let control) = action {
                model.set(control, held: false)
            }
            return true
        }
        if fact.isRepeat { return true }
        switch action {
        case .held(let control):
            model.set(control, held: true)
        case .pause:
            model.togglePause()
        case .reset:
            model.queueReset()
        case .camera:
            model.cycleCamera()
        }
        return true
    }

    private enum Action {
        case held(Control)
        case pause
        case reset
        case camera
    }

    private static func action(for fact: KeyFact) -> Action? {
        switch fact.keyCode {
        case 126: return .held(.throttle)
        case 125: return .held(.brake)
        case 123: return .held(.left)
        case 124: return .held(.right)
        case 49: return .held(.boost)
        case 53: return .pause
        default: break
        }
        switch fact.characters?.lowercased() {
        case "w": return .held(.throttle)
        case "s": return .held(.brake)
        case "a": return .held(.left)
        case "d": return .held(.right)
        case " ": return .held(.boost)
        case "r": return .reset
        case "c": return .camera
        default: return nil
        }
    }
}

/// The key fields the game reads, copied on the main actor from `NSEvent`.
private struct KeyFact: Sendable {
    var keyCode: UInt16
    var characters: String?
    var command: Bool
    var control: Bool
    var isRepeat: Bool
    var isKeyUp: Bool

    @MainActor
    init(_ event: NSEvent) {
        keyCode = event.keyCode
        characters = event.charactersIgnoringModifiers
        command = event.modifierFlags.contains(.command)
        control = event.modifierFlags.contains(.control)
        isRepeat = event.isARepeat
        isKeyUp = event.type == .keyUp
    }
}
