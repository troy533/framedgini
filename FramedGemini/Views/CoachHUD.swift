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
