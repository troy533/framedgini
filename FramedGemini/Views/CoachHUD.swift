import SwiftUI

/// Coach HUD overlay showing shot advice.
struct CoachHUD: View {
    let advice: ShotCoachAdvice?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let advice {
                Text(advice.framingTip)
                    .font(Theme.rounded(12, weight: .semibold))
                    .foregroundStyle(.white)
                Text("Score: \(advice.compositionScore, specifier: "%.1f")")
                    .font(Theme.rounded(11, weight: .medium))
                    .foregroundStyle(.white.opacity(0.7))
                Text("Exposure: \(advice.exposure, specifier: "%.2f")")
                    .font(Theme.rounded(11, weight: .medium))
                    .foregroundStyle(.white.opacity(0.7))
                Text("Contrast: \(advice.contrast, specifier: "%.2f")")
                    .font(Theme.rounded(11, weight: .medium))
                    .foregroundStyle(.white.opacity(0.7))
                Text("Warmth: \(advice.warmth, specifier: "%.2f")")
                    .font(Theme.rounded(11, weight: .medium))
                    .foregroundStyle(.white.opacity(0.7))
                Text("Vibrance: \(advice.vibrance, specifier: "%.2f")")
                    .font(Theme.rounded(11, weight: .medium))
                    .foregroundStyle(.white.opacity(0.7))
            }
        }
        .padding(12)
        .glass(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

/// Coach panel for shot advice.
struct CoachPanel: View {
    let image: UIImage
    let framingRect: CGRect
    let viewAspect: CGFloat
    let horizonLevel: Bool
    let onApply: (ShotCoachAdvice) -> Void

    @EnvironmentObject private var settings: SettingsStore
    @State private var advice: ShotCoachAdvice?

    var body: some View {
        VStack(spacing: 14) {
            Text("Shot Coach")
                .font(Theme.serif(20, weight: .bold))
                .foregroundStyle(Theme.creamInk)
            if let advice {
                CoachHUD(advice: advice)
                Button("Apply Suggestions") {
                    onApply(advice)
                }
                .buttonStyle(.borderedProminent)
                .tint(Theme.yellow)
            } else {
                Button("Get Advice") {
                    advice = OfflineCoach.advice(for: image, framingRect: framingRect, horizonLevel: horizonLevel)
                }
                .buttonStyle(.borderedProminent)
                .tint(Theme.yellow)
            }
        }
        .padding(18)
    }
}
