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
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .keyUp]) { [weak self] event in
            guard let self else { return event }
            return self.handle(event)
        }
    }

    func stop() {
        guard let monitor else { return }
        NSEvent.removeMonitor(monitor)
        self.monitor = nil
    }

    private func handle(_ event: NSEvent) -> NSEvent? {
        if event.modifierFlags.contains(.command) || event.modifierFlags.contains(.control) {
            return event
        }
        guard let action = Self.action(for: event) else { return event }
        if event.type == .keyUp {
            if case .held(let control) = action {
                model.set(control, held: false)
            }
            return nil
        }
        if event.isARepeat { return nil }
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
        return nil
    }

    private enum Action {
        case held(Control)
        case pause
        case reset
        case camera
    }

    private static func action(for event: NSEvent) -> Action? {
        switch event.keyCode {
        case 126: return .held(.throttle)
        case 125: return .held(.brake)
        case 123: return .held(.left)
        case 124: return .held(.right)
        case 49: return .held(.boost)
        case 53: return .pause
        default: break
        }
        switch event.charactersIgnoringModifiers?.lowercased() {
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
