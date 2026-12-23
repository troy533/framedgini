import SwiftUI
import UIKit

/// Post-capture critique: overall score plus composition / light / story breakdown and
/// one-tap Apply Fix actions that change the live edit.
struct AICritiqueView: View {
    @EnvironmentObject private var settings: SettingsStore

    let image: UIImage
    let edit: EditSettings
    let onApplyFix: (CritiqueFix) -> Void

    @State private var critique: PhotoCritique?
    @State private var note: String?
    @State private var usedOffline = false
    @State private var isLoading = false
    @State private var appliedFixID: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            askCard
            if let note {
                AINotePill(text: note)
            }
            if let critique {
                scoreCard(critique)
                detailCard(critique)
                fixesCard(critique)
            }
        }
        .onAppear {
            if critique == nil && !isLoading {
                runCritique()
            }
        }
    }

    private var askCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Critique this shot")
                .font(Theme.serif(22, weight: .semibold))
                .foregroundStyle(Theme.creamInk)
            Text("Scores for composition, light and story, with concrete fixes you can apply in one tap.")
                .font(Theme.sans(13, weight: .medium))
                .foregroundStyle(Theme.creamInk.opacity(0.72))
                .fixedSize(horizontal: false, vertical: true)
            Button {
                runCritique()
            } label: {
                HStack(spacing: 8) {
                    if isLoading {
                        ProgressView()
                            .progressViewStyle(.circular)
                            .tint(.black)
                            .scaleEffect(0.8)
                    } else {
                        Image(systemName: "text.badge.checkmark")
                            .font(.system(size: 14, weight: .bold))
                    }
                    Text(isLoading ? "Judging light and story…" : "Critique with Gemini")
                        .font(Theme.rounded(15, weight: .heavy))
                }
                .foregroundStyle(.black)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 13)
                .background(Capsule().fill(Theme.yellow))
            }
            .buttonStyle(.plain)
            .disabled(isLoading)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Theme.cream))
        .shadow(color: .black.opacity(0.35), radius: 18, y: 8)
    }

    private func scoreCard(_ critique: PhotoCritique) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center, spacing: 14) {
                ZStack {
                    Circle()
                        .fill(Theme.yellow.opacity(0.28))
                        .frame(width: 66, height: 66)
                    VStack(spacing: -2) {
                        Text(String(format: "%.1f", critique.overall))
                            .font(Theme.rounded(21, weight: .heavy))
                            .monospacedDigit()
                            .foregroundStyle(Theme.creamInk)
                        Text("of 10")
                            .font(Theme.sans(8, weight: .bold))
                            .foregroundStyle(Theme.creamInk.opacity(0.55))
                    }
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text("Overall score")
                        .font(Theme.serif(20, weight: .bold))
                        .foregroundStyle(Theme.creamInk)
                    Text(usedOffline ? "On-device Vision critique" : "Gemini critique")
                        .font(Theme.sans(11, weight: .semibold))
                        .foregroundStyle(Theme.creamInk.opacity(0.55))
                }
                Spacer(minLength: 0)
            }

            scoreRow("Composition", critique.composition, critique.compositionNote)
            scoreRow("Light", critique.light, critique.lightNote)
            scoreRow("Story", critique.story, critique.storyNote)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Theme.cream))
        .shadow(color: .black.opacity(0.35), radius: 18, y: 8)
    }

    private func scoreRow(_ title: String, _ value: Double, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text(title)
                    .font(Theme.rounded(13, weight: .bold))
                    .foregroundStyle(Theme.creamInk)
                Spacer()
                Text(String(format: "%.1f", value))
                    .font(Theme.rounded(13, weight: .heavy))
                    .monospacedDigit()
                    .foregroundStyle(Theme.creamInk)
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.creamInk.opacity(0.12))
                    Capsule()
                        .fill(Theme.yellow)
                        .frame(width: max(8, geo.size.width * CGFloat(min(1, max(0, value / 10.0)))))
                }
            }
            .frame(height: 6)
            if !text.isEmpty {
                Text(text)
                    .font(Theme.sans(12, weight: .medium))
                    .foregroundStyle(Theme.creamInk.opacity(0.7))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func detailCard(_ critique: PhotoCritique) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            if !critique.strengths.isEmpty {
                Text("Strengths")
                    .font(Theme.serif(18, weight: .bold))
                    .foregroundStyle(Theme.creamInk)
                ForEach(critique.strengths, id: \.self) { item in
                    bullet(item, icon: "checkmark.circle.fill", tint: Color(red: 0.16, green: 0.55, blue: 0.32))
                }
            }
            if !critique.improvements.isEmpty {
                Text("Improve")
                    .font(Theme.serif(18, weight: .bold))
                    .foregroundStyle(Theme.creamInk)
                    .padding(.top, 2)
                ForEach(critique.improvements, id: \.self) { item in
                    bullet(item, icon: "arrow.up.right.circle.fill", tint: Theme.amber)
                }
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Theme.cream))
        .shadow(color: .black.opacity(0.35), radius: 18, y: 8)
    }

    private func bullet(_ text: String, icon: String, tint: Color) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(tint)
                .padding(.top, 1)
            Text(text)
                .font(Theme.sans(13, weight: .medium))
                .foregroundStyle(Theme.creamInk.opacity(0.85))
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
    }

    private func fixesCard(_ critique: PhotoCritique) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Apply Fix")
                .font(Theme.serif(20, weight: .bold))
                .foregroundStyle(Theme.creamInk)
            if critique.fixes.isEmpty {
                Text("No fixes needed. This frame is ready.")
                    .font(Theme.sans(13, weight: .medium))
                    .foregroundStyle(Theme.creamInk.opacity(0.7))
            }
            ForEach(critique.fixes) { fix in
                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(fix.title)
                            .font(Theme.rounded(14, weight: .heavy))
                            .foregroundStyle(Theme.creamInk)
                        if !fix.detail.isEmpty {
                            Text(fix.detail)
                                .font(Theme.sans(12, weight: .medium))
                                .foregroundStyle(Theme.creamInk.opacity(0.68))
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    Spacer(minLength: 8)
                    Button {
                        onApplyFix(fix)
                        appliedFixID = fix.id
                        UINotificationFeedbackGenerator().notificationOccurred(.success)
                    } label: {
                        Text(appliedFixID == fix.id ? "Applied" : "Apply Fix")
                            .font(Theme.rounded(12, weight: .heavy))
                            .foregroundStyle(appliedFixID == fix.id ? Theme.creamInk : Color.black)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 9)
                            .background(
                                Capsule().fill(appliedFixID == fix.id ? Theme.creamInk.opacity(0.14) : Theme.yellow)
                            )
                    }
                    .buttonStyle(.plain)
                }
                .padding(12)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.creamInk.opacity(0.06)))
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Theme.cream))
        .shadow(color: .black.opacity(0.35), radius: 18, y: 8)
    }

    private func runCritique() {
        guard !isLoading else { return }
        isLoading = true
        note = nil
        appliedFixID = nil
        let config = AIConfig(settings: settings)
        let target = image
        let currentEdit = edit
        Task {
            let outcome = await AIService.critique(image: target, edit: currentEdit, config: config)
            await MainActor.run {
                critique = outcome.value
                usedOffline = outcome.usedOffline
                note = outcome.note
                isLoading = false
            }
        }
    }
}
