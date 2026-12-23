import SwiftUI
import PhotosUI
import UIKit

/// Shared info row used across AI Studio cards.
struct AIInfoRow: View {
    let label: String
    let value: String

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Text(label)
                .font(Theme.sans(12, weight: .medium))
                .foregroundStyle(Theme.creamInk.opacity(0.58))
            Spacer(minLength: 8)
            Text(value)
                .font(Theme.rounded(12, weight: .bold))
                .foregroundStyle(Theme.creamInk)
                .multilineTextAlignment(.trailing)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// AI Studio: Auto Grade + Vibe prompt, Critique, Reframe, Best Shot and Film Log.
struct AIStudioSheet: View {
    @EnvironmentObject private var settings: SettingsStore
    @Environment(\.dismiss) private var dismiss

    let image: UIImage
    let edit: EditSettings
    let onApplyRecipe: (AIRecipe) -> Void
    let onApplyCrop: (CGRect) -> Void
    let onApplyFix: (CritiqueFix) -> Void
    let onReplaceImage: (UIImage) -> Void
    let onUseCrop: (UIImage, CGRect) -> Void
    let onLogReady: (FilmLogEntry) -> Void

    @State private var tab: StudioTab = .grade

    enum StudioTab: String, CaseIterable, Identifiable {
        case grade = "Auto Grade"
        case critique = "Critique"
        case reframe = "Reframe"
        case best = "Best Shot"
        case log = "Film Log"

        var id: String { rawValue }
    }

    var body: some View {
        ZStack {
            Theme.studio.ignoresSafeArea()
            RadialGradient(
                colors: [Theme.amber.opacity(0.16), .clear],
                center: .topTrailing,
                startRadius: 10,
                endRadius: 480
            )
            .ignoresSafeArea()

            VStack(spacing: 0) {
                header
                tabBar
                ScrollView {
                    Group {
                        switch tab {
                        case .grade:
                            AIGradeView(
                                image: image,
                                edit: edit,
                                onApplyRecipe: onApplyRecipe,
                                onApplyCrop: onApplyCrop
                            )
                        case .critique:
                            AICritiqueView(
                                image: image,
                                edit: edit,
                                onApplyFix: onApplyFix
                            )
                        case .reframe:
                            AIReframeView(
                                image: image,
                                onUseCrop: onUseCrop,
                                onReplaceImage: onReplaceImage
                            )
                        case .best:
                            AICurationView(onReplaceImage: onReplaceImage)
                        case .log:
                            AIFilmLogView(
                                image: image,
                                edit: edit,
                                onLogReady: onLogReady
                            )
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 12)
                    .padding(.bottom, 34)
                }
                .scrollDismissesKeyboard(.interactively)
            }
        }
        .preferredColorScheme(.dark)
    }

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 3) {
                Text("AI Studio")
                    .font(Theme.serif(30, weight: .bold))
                    .foregroundStyle(.white)
                Text(statusText)
                    .font(Theme.sans(12, weight: .semibold))
                    .foregroundStyle(Theme.yellow.opacity(0.9))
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
            .accessibilityLabel("Close AI Studio")
        }
        .padding(.horizontal, 20)
        .padding(.top, 14)
        .padding(.bottom, 10)
    }

    private var statusText: String {
        if settings.offlineMode { return "Offline mode · on-device Vision" }
        if !settings.hasKey { return "No Gemini key · on-device Vision fallback" }
        return "\(settings.model.name) · free tier · no limits"
    }

    private var tabBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(StudioTab.allCases) { item in
                    Button {
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                            tab = item
                        }
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    } label: {
                        Text(item.rawValue)
                            .font(Theme.rounded(12, weight: .heavy))
                            .foregroundStyle(tab == item ? Color.black : Color.white.opacity(0.8))
                            .padding(.horizontal, 13)
                            .padding(.vertical, 9)
                            .background {
                                Capsule().fill(tab == item ? Theme.yellow : Color.white.opacity(0.10))
                            }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(item.rawValue)
                    .accessibilityAddTraits(tab == item ? .isSelected : [])
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 8)
        }
    }
}

/// Formats a recipe as short readable lines.
enum AIRecipeText {
    static func adjustments(_ recipe: AIRecipe) -> String {
        let a = recipe.adjustments
        let items: [(String, Double)] = [
            ("EV", a.exposure),
            ("Contrast", a.contrast),
            ("Highlights", a.highlights),
            ("Shadows", a.shadows),
            ("Warmth", a.warmth),
            ("Tint", a.tint),
            ("Vibrance", a.vibrance),
            ("Clarity", a.clarity),
            ("Vignette", a.vignette)
        ]
        let active = items.filter { abs($0.1) > 0.004 }
        guard !active.isEmpty else { return "Neutral" }
        return active
            .map { String(format: "%@ %+.2f", $0.0, AIAdjustments.unit($0.1)) }
            .joined(separator: " · ")
    }

    static func effects(_ recipe: AIRecipe) -> String {
        let e = recipe.effects
        let items: [(String, Double)] = [
            ("Grain", e.grain),
            ("Leak", e.lightLeak),
            ("Halation", e.halation),
            ("Dust", e.dust)
        ]
        return items
            .map { "\($0.0) \(Int((AIEffects.amount($0.1) * 100).rounded()))%" }
            .joined(separator: " · ")
    }

    static func zoomLabel(_ zoom: Double) -> String {
        if abs(zoom - 0.5) < 0.01 { return ".5x" }
        return "\(Int(zoom.rounded()))x"
    }
}

/// Reusable offline/Gemini note pill.
struct AINotePill: View {
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: 7) {
            Image(systemName: "bolt.horizontal.circle")
                .font(.system(size: 12, weight: .bold))
            Text(text)
                .font(Theme.sans(12, weight: .medium))
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .foregroundStyle(Theme.yellow.opacity(0.9))
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white.opacity(0.07)))
    }
}

// MARK: - Auto Grade + Vibe prompt

struct AIGradeView: View {
    @EnvironmentObject private var settings: SettingsStore

    let image: UIImage
    let edit: EditSettings
    let onApplyRecipe: (AIRecipe) -> Void
    let onApplyCrop: (CGRect) -> Void

    @State private var analysis: AISceneAnalysis?
    @State private var note: String?
    @State private var usedOffline = false
    @State private var isLoading = false
    @State private var appliedRecipe = false
    @State private var appliedCrop = false

    @State private var vibe = ""
    @State private var promptResult: LookPromptResult?
    @State private var promptNote: String?
    @State private var promptLoading = false
    @State private var appliedPrompt = false

    private let vibeIdeas = ["warm 90s disposable night", "moody editorial street", "bright airy portra"]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            analyzeCard
            if let note {
                AINotePill(text: note)
            }
            if let analysis {
                analysisCard(analysis)
            }
            vibeCard
            if let promptNote {
                AINotePill(text: promptNote)
            }
            if let promptResult {
                promptCard(promptResult)
            }
            privacyNote
        }
        .onAppear {
            if analysis == nil && !isLoading {
                runAnalysis()
            }
        }
    }

    private var privacyNote: some View {
        Text("Gemini runs on your free Google AI Studio key from Keychain. With no key, offline mode, or a rate limit, on-device Vision takes over automatically.")
            .font(Theme.sans(11, weight: .medium))
            .foregroundStyle(.white.opacity(0.45))
            .fixedSize(horizontal: false, vertical: true)
    }

    private var analyzeCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("What does Framed see?")
                .font(Theme.serif(22, weight: .semibold))
                .foregroundStyle(Theme.creamInk)
            Text("Scene analysis, smart crop, lens pick and a full film recipe (look, tone, effects, frame).")
                .font(Theme.sans(13, weight: .medium))
                .foregroundStyle(Theme.creamInk.opacity(0.72))
                .fixedSize(horizontal: false, vertical: true)
            Button {
                runAnalysis()
            } label: {
                HStack(spacing: 8) {
                    if isLoading {
                        ProgressView()
                            .progressViewStyle(.circular)
                            .tint(.black)
                            .scaleEffect(0.8)
                    } else {
                        Image(systemName: "sparkles")
                            .font(.system(size: 14, weight: .bold))
                    }
                    Text(isLoading ? "Reading the scene…" : "Analyze with Gemini")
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

    private func analysisCard(_ analysis: AISceneAnalysis) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Text("Scene Read")
                    .font(Theme.serif(20, weight: .bold))
                    .foregroundStyle(Theme.creamInk)
                Spacer()
                Text(usedOffline ? "On-device Vision" : "Gemini")
                    .font(Theme.rounded(10, weight: .heavy))
                    .foregroundStyle(Theme.creamInk.opacity(0.75))
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(Theme.yellow.opacity(0.55)))
            }

            if !analysis.summary.isEmpty {
                Text(analysis.summary)
                    .font(Theme.sans(13, weight: .medium))
                    .foregroundStyle(Theme.creamInk.opacity(0.82))
                    .fixedSize(horizontal: false, vertical: true)
            }

            if !analysis.subjects.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 7) {
                        ForEach(analysis.subjects) { subject in
                            VStack(alignment: .leading, spacing: 1) {
                                Text(subject.label)
                                    .font(Theme.rounded(11, weight: .bold))
                                    .foregroundStyle(Theme.creamInk)
                                Text("\(subject.kind)\(subject.leaderCue.isEmpty ? "" : " · \(subject.leaderCue)")")
                                    .font(Theme.sans(9, weight: .semibold))
                                    .foregroundStyle(Theme.creamInk.opacity(0.6))
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.creamInk.opacity(0.08)))
                        }
                    }
                }
            }

            Divider().overlay(Theme.creamInk.opacity(0.12))

            AIInfoRow(label: "Light", value: analysis.lighting.isEmpty ? analysis.mood : analysis.lighting)
            AIInfoRow(label: "Aspect", value: analysis.aspect)
            AIInfoRow(label: "Lens", value: AIRecipeText.zoomLabel(analysis.zoom))
            AIInfoRow(label: "Film look", value: analysis.recipe.filmLook.name)
            AIInfoRow(label: "Adjust", value: AIRecipeText.adjustments(analysis.recipe))
            AIInfoRow(label: "Effects", value: AIRecipeText.effects(analysis.recipe))
            AIInfoRow(label: "Frame", value: "\(analysis.recipe.frame.name)\(analysis.recipe.dateStamp ? " · date stamp" : "")")

            HStack(spacing: 10) {
                Button {
                    onApplyRecipe(analysis.recipe)
                    appliedRecipe = true
                    UINotificationFeedbackGenerator().notificationOccurred(.success)
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: appliedRecipe ? "checkmark.circle.fill" : "wand.and.stars")
                            .font(.system(size: 13, weight: .bold))
                        Text(appliedRecipe ? "Recipe applied" : "Apply recipe")
                            .font(Theme.rounded(14, weight: .heavy))
                    }
                    .foregroundStyle(.black)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(Capsule().fill(Theme.yellow))
                }
                .buttonStyle(.plain)

                Button {
                    onApplyCrop(analysis.smartCrop.cgRect)
                    appliedCrop = true
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: appliedCrop ? "checkmark.circle.fill" : "crop")
                            .font(.system(size: 12, weight: .bold))
                        Text(appliedCrop ? "Cropped" : "Smart crop")
                            .font(Theme.rounded(13, weight: .heavy))
                    }
                    .foregroundStyle(Theme.creamInk)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 12)
                    .background(Capsule().fill(Theme.creamInk.opacity(0.10)))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Theme.cream))
        .shadow(color: .black.opacity(0.35), radius: 18, y: 8)
    }

    private var vibeCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Describe a vibe")
                .font(Theme.serif(20, weight: .bold))
                .foregroundStyle(Theme.creamInk)
            Text("Type or dictate a mood. Framed turns it into real Core Image / LUT settings, effects, frame and date stamp.")
                .font(Theme.sans(12, weight: .medium))
                .foregroundStyle(Theme.creamInk.opacity(0.7))
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 8) {
                TextField("e.g. warm 90s disposable night", text: $vibe)
                    .font(Theme.sans(14, weight: .medium))
                    .foregroundStyle(Theme.creamInk)
                    .submitLabel(.done)
                    .onSubmit { runVibePrompt() }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 11)
                    .background(
                        RoundedRectangle(cornerRadius: 13, style: .continuous)
                            .fill(Theme.creamInk.opacity(0.07))
                    )

                Button {
                    runVibePrompt()
                } label: {
                    Group {
                        if promptLoading {
                            ProgressView()
                                .progressViewStyle(.circular)
                                .tint(.black)
                                .scaleEffect(0.8)
                        } else {
                            Image(systemName: "arrow.right")
                                .font(.system(size: 14, weight: .black))
                        }
                    }
                    .foregroundStyle(.black)
                    .frame(width: 44, height: 44)
                    .background(Circle().fill(Theme.yellow))
                }
                .buttonStyle(.plain)
                .disabled(promptLoading || vibe.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .opacity(vibe.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? 0.5 : 1)
                .accessibilityLabel("Translate vibe")
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 7) {
                    ForEach(vibeIdeas, id: \.self) { idea in
                        Button {
                            vibe = idea
                            runVibePrompt()
                        } label: {
                            Text(idea)
                                .font(Theme.rounded(11, weight: .bold))
                                .foregroundStyle(Theme.creamInk.opacity(0.85))
                                .padding(.horizontal, 11)
                                .padding(.vertical, 7)
                                .background(Capsule().fill(Theme.creamInk.opacity(0.09)))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Theme.cream))
        .shadow(color: .black.opacity(0.35), radius: 18, y: 8)
    }

    private func promptCard(_ result: LookPromptResult) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Vibe recipe")
                    .font(Theme.serif(20, weight: .bold))
                    .foregroundStyle(Theme.creamInk)
                Spacer()
                Text(result.vibe.isEmpty ? "custom" : result.vibe)
                    .font(Theme.rounded(11, weight: .bold))
                    .foregroundStyle(Theme.creamInk.opacity(0.65))
                    .lineLimit(1)
            }
            if !result.explanation.isEmpty {
                Text(result.explanation)
                    .font(Theme.sans(13, weight: .medium))
                    .foregroundStyle(Theme.creamInk.opacity(0.8))
                    .fixedSize(horizontal: false, vertical: true)
            }
            Divider().overlay(Theme.creamInk.opacity(0.12))
            AIInfoRow(label: "Film look", value: result.recipe.filmLook.name)
            AIInfoRow(label: "Adjust", value: AIRecipeText.adjustments(result.recipe))
            AIInfoRow(label: "Effects", value: AIRecipeText.effects(result.recipe))
            AIInfoRow(label: "Frame", value: "\(result.recipe.frame.name)\(result.recipe.dateStamp ? " · date stamp" : "")")

            Button {
                onApplyRecipe(result.recipe)
                appliedPrompt = true
                UINotificationFeedbackGenerator().notificationOccurred(.success)
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: appliedPrompt ? "checkmark.circle.fill" : "wand.and.stars")
                        .font(.system(size: 13, weight: .bold))
                    Text(appliedPrompt ? "Vibe applied" : "Apply vibe recipe")
                        .font(Theme.rounded(14, weight: .heavy))
                }
                .foregroundStyle(.black)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background(Capsule().fill(Theme.yellow))
            }
            .buttonStyle(.plain)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Theme.cream))
        .shadow(color: .black.opacity(0.35), radius: 18, y: 8)
    }

    // MARK: - Actions

    private func runAnalysis() {
        guard !isLoading else { return }
        isLoading = true
        note = nil
        appliedRecipe = false
        appliedCrop = false
        let config = AIConfig(settings: settings)
        let target = image
        let aspect = target.size.width / max(1, target.size.height)
        Task {
            let outcome = await AIService.analyzeScene(
                image: target,
                config: config,
                horizonLevel: true,
                imageAspect: aspect
            )
            await MainActor.run {
                analysis = outcome.value
                usedOffline = outcome.usedOffline
                note = outcome.note
                isLoading = false
            }
        }
    }

    private func runVibePrompt() {
        let text = vibe.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !promptLoading else { return }
        promptLoading = true
        appliedPrompt = false
        promptNote = nil
        let config = AIConfig(settings: settings)
        let target = image
        Task {
            let outcome = await AIService.lookPrompt(text: text, image: target, config: config)
            await MainActor.run {
                promptResult = outcome.value
                promptNote = outcome.note
                promptLoading = false
            }
        }
    }
}
