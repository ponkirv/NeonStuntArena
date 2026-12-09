import SwiftUI
import StuntCore

@MainActor
struct HUDView: View {
    var model: GameModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .largeTitle) private var speedSize: CGFloat = 68

    var body: some View {
        ZStack {
            VStack {
                HStack(alignment: .top) {
                    objectives
                    Spacer(minLength: 16)
                    score
                }
                Spacer()
                if let banner = model.banner {
                    TrickBannerView(banner: banner)
                        .transition(.opacity.combined(with: .scale(scale: 0.96)))
                }
                Spacer()
                speedometer
                cameraHint
            }
            .padding(28)
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: model.banner?.token)
        .allowsHitTesting(false)
    }

    private var objectives: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(model.session.objectives.statuses) { status in
                objectiveRow(status)
            }
        }
        .padding(14)
        .background(panel)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: String(localized: "a11y.objectives")))
    }

    private func objectiveRow(_ status: ObjectiveStatus) -> some View {
        let title = L10n.objective(status.id)
        let progress = status.id == .collectAllRings && !status.isComplete
            ? String(
                format: String(localized: "a11y.ringProgress"),
                locale: .current,
                model.session.collectedRingCount,
                model.session.ringCount
            )
            : nil
        let spoken = [title, progress].compactMap { $0 }.joined(separator: ", ")
        return HStack(spacing: 10) {
            Image(systemName: status.isComplete ? "checkmark.square.fill" : "square")
                .foregroundStyle(status.isComplete ? ArenaPalette.neon : ArenaPalette.dim)
                .accessibilityHidden(true)
            Text(verbatim: title)
                .font(.body)
                .foregroundStyle(status.isComplete ? ArenaPalette.ink : ArenaPalette.dim)
                .strikethrough(status.isComplete, color: ArenaPalette.dim)
            if status.id == .collectAllRings && !status.isComplete {
                Text("\(model.session.collectedRingCount)/\(model.session.ringCount)")
                    .font(.body.monospacedDigit())
                    .foregroundStyle(ArenaPalette.dim)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: L10n.objectiveAccessibility(title: spoken, complete: status.isComplete)))
    }

    private var score: some View {
        VStack(alignment: .trailing, spacing: 2) {
            Text(verbatim: String(localized: "hud.score"))
                .font(.caption.weight(.semibold))
                .foregroundStyle(ArenaPalette.dim)
                .textCase(.uppercase)
            Text(model.session.score, format: .number)
                .font(.system(.title, design: .rounded).weight(.bold))
                .monospacedDigit()
                .foregroundStyle(ArenaPalette.ink)
            if model.session.combo > 1 {
                Text("×\(model.session.combo)")
                    .font(.title3.weight(.bold).monospacedDigit())
                    .foregroundStyle(ArenaPalette.neon)
            }
        }
        .padding(14)
        .background(panel)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: scoreLabel))
    }

    private var scoreLabel: String {
        let base = L10n.score(model.session.score)
        guard model.session.combo > 1 else { return base }
        return "\(base), ×\(model.session.combo)"
    }

    private var speedometer: some View {
        VStack(spacing: 8) {
            if model.isAirborne {
                Text(verbatim: L10n.liveAirtime(model.airborneTime))
                    .font(.caption.weight(.semibold).monospacedDigit())
                    .foregroundStyle(ArenaPalette.neon)
            }
            Text(Int(model.speedMPH.rounded()), format: .number)
                .font(.system(size: speedSize, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(ArenaPalette.ink)
                .minimumScaleFactor(0.5)
                .lineLimit(1)
                .accessibilityLabel(Text(verbatim: L10n.speed(Int(model.speedMPH.rounded()))))
            Text(verbatim: String(localized: "hud.mph"))
                .font(.caption.weight(.bold))
                .foregroundStyle(ArenaPalette.dim)
                .textCase(.uppercase)
                .accessibilityHidden(true)
            boostBar
        }
    }

    private var boostBar: some View {
        let fraction = min(1, max(0, model.session.boostFraction))
        return VStack(spacing: 4) {
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.white.opacity(0.14))
                    Capsule()
                        .fill(ArenaPalette.neon)
                        .frame(width: proxy.size.width * fraction)
                }
            }
            .frame(width: 220, height: 8)
            Text(verbatim: String(localized: "hud.boost"))
                .font(.caption2.weight(.semibold))
                .foregroundStyle(ArenaPalette.dim)
                .textCase(.uppercase)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: L10n.boost(percent: Int((fraction * 100).rounded()))))
    }

    private var cameraHint: some View {
        VStack(spacing: 4) {
            Text(verbatim: model.cameraMode == .chase
                ? String(localized: "hud.camera.chase")
                : String(localized: "hud.camera.hood"))
                .font(.caption.weight(.semibold).monospaced())
                .foregroundStyle(ArenaPalette.ink)
            Text(verbatim: String(localized: "hud.controls"))
                .font(.caption2)
                .foregroundStyle(ArenaPalette.dim)
                .multilineTextAlignment(.center)
        }
        .padding(.top, 8)
        .accessibilityElement(children: .combine)
    }

    private var panel: some View {
        RoundedRectangle(cornerRadius: 12, style: .continuous)
            .fill(Color.black.opacity(0.45))
    }
}

@MainActor
private struct TrickBannerView: View {
    var banner: TrickBanner

    var body: some View {
        VStack(spacing: 4) {
            Text(verbatim: banner.title)
                .font(.system(.largeTitle, design: .rounded, weight: .heavy))
                .foregroundStyle(banner.isCrash ? ArenaPalette.neon : ArenaPalette.ink)
            ForEach(Array(banner.lines.enumerated()), id: \.offset) { _, line in
                Text(verbatim: line)
                    .font(.title3.weight(.semibold).monospacedDigit())
                    .foregroundStyle(ArenaPalette.dim)
            }
            if let points = banner.points {
                Text(points, format: .number.sign(strategy: .always()))
                    .font(.system(.title, design: .rounded).weight(.bold))
                    .monospacedDigit()
                    .foregroundStyle(ArenaPalette.neon)
            }
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, 28)
        .padding(.vertical, 16)
        .background(panel)
        .accessibilityElement(children: .combine)
    }

    private var panel: some View {
        RoundedRectangle(cornerRadius: 16, style: .continuous)
            .fill(Color.black.opacity(0.55))
    }
}

enum ArenaPalette {
    static let neon = Color(red: 1, green: 0.22, blue: 0.32)
    static let ink = Color.white
    static let dim = Color.white.opacity(0.66)
}
