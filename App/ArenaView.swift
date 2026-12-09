import RealityKit
import SwiftUI

@MainActor
struct ArenaView: View {
    var controller: ArenaController

    var body: some View {
        RealityView { content in
            controller.build(&content)
        }
        .background(Color.black)
    }
}
