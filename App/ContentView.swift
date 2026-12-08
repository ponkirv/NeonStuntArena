import AppKit
import SwiftUI

@MainActor
struct ContentView: View {
    @State private var model: GameModel
    @State private var controller: ArenaController
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init() {
        let model = GameModel()
        _model = State(initialValue: model)
        _controller = State(initialValue: ArenaController(model: model))
    }

    var body: some View {
        ZStack {
            Color.black
            ArenaView(controller: controller)
                .accessibilityHidden(true)
            HUDView(model: model)
            if model.isPaused {
                PauseOverlay(model: model)
            }
        }
        .background(KeyCapture(model: model))
        .preferredColorScheme(.dark)
        .frame(minWidth: 960, minHeight: 640)
        .onAppear {
            controller.reduceMotion = reduceMotion
            NSApp.activate()
        }
        .onChange(of: reduceMotion) { _, value in
            controller.reduceMotion = value
        }
    }
}
