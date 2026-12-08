import SwiftUI

@MainActor
struct PauseOverlay: View {
    var model: GameModel

    var body: some View {
        ZStack {
            Color.black.opacity(0.55)
                .accessibilityHidden(true)
            VStack(spacing: 18) {
                Text(verbatim: String(localized: "pause.title"))
                    .font(.largeTitle.weight(.bold))
                    .foregroundStyle(ArenaPalette.ink)
                Text(verbatim: String(localized: "pause.note"))
                    .font(.body)
                    .foregroundStyle(ArenaPalette.dim)
                Button {
                    model.resume()
                } label: {
                    Text(verbatim: String(localized: "pause.resume"))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .tint(ArenaPalette.neon)
                .accessibilityHint(Text(verbatim: String(localized: "pause.note")))

                Button {
                    model.restart()
                } label: {
                    Text(verbatim: String(localized: "pause.restart"))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .controlSize(.large)
            }
            .padding(28)
            .frame(width: 320)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .accessibilityLabel(Text(verbatim: String(localized: "a11y.pause")))
        }
    }
}
