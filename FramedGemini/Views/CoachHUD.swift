import SwiftUI
import UIKit

/// Shot Coach panel: sends the frame to Gemini (or uses local offline advice),
/// then suggests a film look, adjustments, effects and frame.
struct CoachPanel: View {
    @EnvironmentObject private var settings: SettingsStore
    @Environment(\.dismiss) private var dismiss

    let image: UIImage?
    let framingRect: CGRect
    let viewAspect: CGFloat
    let horizonLevel: Bool
    let onApply: ((ShotCoachAdvice) -> Void)?

    @State private var advice: ShotCoachAdvice?
    @State private var isLoading = false
    @State private var infoNote: String?
    @State private var usedOffline = false

    var body: some View {
        ZStack {
            Theme.studio.ignoresSafeArea()
            RadialGradient(
                colors: [Theme.amber.opacity(0.18), .clear],
                center: .topTrailing,
                startRadius: 10,
                endRadius: 460
            )
            .ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    header
                    if isLoading && advice == nil {
                        ProgressView("Reading the frame…")
                            .tint(Theme.yellow)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 24)
                    }
                    if let advice {
                        adviceCard(advice)
                    }
                    footerNote
                }
                .padding(.horizontal, 20)
                .padding(.top, 16)
                .padding(.bottom, 30)
            }
        }
        .preferredColorScheme(.dark)
        .onAppear {
            if advice == nil && !isLoading {
                ask()
            }
        }
    }

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Shot Coach")
                    .font(Theme.serif(30, weight: .bold))
                    .foregroundStyle(.white)
                Text("Gemini reads the light and framing, then suggests a look, grade, effects, and frame.")
                    .font(Theme.sans(13, weight: .medium))
                    .foregroundStyle(.white.opacity(0.6))
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 10)
            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 38, height: 38)
                    .glass(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Close shot coach")
        }
    }

    private func adviceCard(_ advice: ShotCoachAdvice) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center, spacing: 12) {
                ZStack {
                    Circle()
                        .fill(Theme.yellow.opacity(0.22))
                        .frame(width: 56, height: 56)
                    Text(String(format: "%.1f", advice.compositionScore))
                        .font(Theme.rounded(18, weight: .heavy))
                        .monospacedDigit()
                        .foregroundStyle(Theme.creamInk)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(advice.framingTip)
                        .font(Theme.serif(21, weight: .bold))
                        .foregroundStyle(Theme.creamInk)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(usedOffline ? "Offline advice" : "Gemini advice")
                        .font(Theme.sans(11, weight: .semibold))
                        .foregroundStyle(Theme.creamInk.opacity(0.55))
                }
            }

            if !advice.summary.isEmpty {
                Text(advice.summary)
                    .font(Theme.sans(13, weight: .medium))
                    .foregroundStyle(Theme.creamInk.opacity(0.78))
                    .fixedSize(horizontal: false, vertical: true)
            }

            Divider().overlay(Theme.creamInk.opacity(0.12))

            VStack(spacing: 8) {
                adviceRow(label: "Film look", value: advice.look.name)
                adviceRow(label: "Frame", value: advice.frameStyle.name)
                adviceRow(
                    label: "Grade",
                    value: gradeSummary(advice)
                )
                adviceRow(label: "Grain", value: "\(Int((advice.grain * 100).rounded()))%")
            }

            if let onApply {
                Button {
                    onApply(advice)
                    dismiss()
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 14, weight: .bold))
                        Text("Apply suggestions")
                            .font(Theme.rounded(15, weight: .heavy))
                    }
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 13)
                    .background(Capsule().fill(Theme.studio))
                }
                .buttonStyle(.plain)
            }
            if let infoNote {
                Text(infoNote)
                    .font(Theme.sans(12, weight: .medium))
                    .foregroundStyle(Theme.creamInk.opacity(0.65))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .fill(Theme.cream)
        )
        .shadow(color: .black.opacity(0.35), radius: 18, y: 8)
    }

    private func adviceRow(label: String, value: String) -> some View {
        HStack {
            Text(label)
                .font(Theme.sans(12, weight: .medium))
                .foregroundStyle(Theme.creamInk.opacity(0.55))
            Spacer()
            Text(value)
                .font(Theme.rounded(12, weight: .bold))
                .foregroundStyle(Theme.creamInk)
                .multilineTextAlignment(.trailing)
        }
    }

    private func gradeSummary(_ advice: ShotCoachAdvice) -> String {
        let parts: [String] = [
            signed("EV", advice.exposure),
            signed("C", advice.contrast),
            signed("W", advice.warmth),
            signed("V", advice.vibrance)
        ]
        return parts.joined(separator: " · ")
    }

    private func signed(_ name: String, _ value: Double) -> String {
        String(format: "%@ %+.2f", name, value)
    }

    private var footerNote: some View {
        HStack(alignment: .top, spacing: 7) {
            Image(systemName: "lock.fill")
                .font(.system(size: 10, weight: .bold))
            Text("Your key stays in the iOS Keychain. Camera and editor work fully offline.")
                .font(Theme.sans(12, weight: .medium))
                .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(.white.opacity(0.45))
        .padding(.horizontal, 4)
    }

    // MARK: - Request

    private func ask() {
        guard !isLoading else { return }
        isLoading = true
        infoNote = nil

        let source = image
        let rect = framingRect
        let aspect = viewAspect
        let horizon = horizonLevel
        let offline = settings.offlineMode
        let key = settings.trimmedKey
        let model = settings.model

        Task {
            let target = source.flatMap { $0.cropFramed(rect: rect, viewAspect: aspect) } ?? source

            if offline || key.isEmpty {
                let local = OfflineCoach.advice(for: target, framingRect: rect, horizonLevel: horizon)
                await MainActor.run {
                    advice = local
                    usedOffline = true
                    infoNote = offline
                        ? "Offline mode is on. Showing local advice."
                        : "Add a free Gemini API key in Settings for AI advice. Showing local advice."
                    isLoading = false
                }
                return
            }

            do {
                guard let target else { throw GeminiCoachService.CoachError.decoding }
                let result = try await GeminiCoachService().analyze(image: target, apiKey: key, model: model)
                await MainActor.run {
                    advice = result
                    usedOffline = false
                    isLoading = false
                }
            } catch {
                let local = OfflineCoach.advice(for: target, framingRect: rect, horizonLevel: horizon)
                await MainActor.run {
                    advice = local
                    usedOffline = true
                    infoNote = "Gemini was not reachable. Showing local advice."
                    isLoading = false
                }
            }
        }
    }
}
