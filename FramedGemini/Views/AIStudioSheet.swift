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
                                onApplyCrop: onApplyCrop,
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
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.8))
                    .padding(10)
                    .background(Color.white.opacity(0.08))
                    .clipShape(Circle())
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 16)
    }

    private var tabBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(StudioTab.allCases) { t in
                    Button(t.rawValue) { tab = t }
                        .buttonStyle(.bordered)
                        .tint(tab == t ? Theme.yellow : .white)
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 10)
        }
    }

    private var statusText: String {
        ""
    }
}

/// Note pill shown under AI results.
struct AINotePill: View {
    let text: String
    var body: some View {
        Text(text)
            .font(Theme.sans(12, weight: .medium))
            .foregroundStyle(Theme.creamInk.opacity(0.7))
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(Color.white.opacity(0.08))
            .clipShape(Capsule())
    }
}

/// Auto-grade view: analyzes scene and suggests recipe.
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

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Auto Grade")
                .font(Theme.serif(20, weight: .bold))
                .foregroundStyle(Theme.creamInk)
            if isLoading {
                ProgressView()
            } else {
                Button("Analyze Scene") {
                    runAnalysis()
                }
                .buttonStyle(.borderedProminent)
                .tint(Theme.yellow)
            }
            if let analysis {
                Text(analysis.summary)
                    .font(Theme.sans(13, weight: .medium))
                    .foregroundStyle(Theme.creamInk)
                if let note {
                    AINotePill(text: note)
                }
                Button("Apply Recipe") {
                    onApplyRecipe(analysis.recipe)
                    appliedRecipe = true
                }
                .buttonStyle(.bordered)
                .disabled(appliedRecipe)
                Button("Apply Crop") {
                    onApplyCrop(analysis.smartCrop.cgRect)
                    appliedCrop = true
                }
                .buttonStyle(.bordered)
                .disabled(appliedCrop)
            }
            Divider().background(Color.white.opacity(0.1))
            Text("Vibe Prompt")
                .font(Theme.serif(16, weight: .bold))
                .foregroundStyle(Theme.creamInk)
            TextField("Describe a look...", text: $vibe)
                .textFieldStyle(.roundedBorder)
            if promptLoading {
                ProgressView()
            } else {
                Button("Generate Look") {
                    runPrompt()
                }
                .buttonStyle(.borderedProminent)
                .tint(Theme.yellow)
            }
            if let promptResult {
                Text(promptResult.explanation)
                    .font(Theme.sans(13, weight: .medium))
                    .foregroundStyle(Theme.creamInk)
                if let promptNote {
                    AINotePill(text: promptNote)
                }
                Button("Apply Prompt Recipe") {
                    onApplyRecipe(promptResult.recipe)
                    appliedPrompt = true
                }
                .buttonStyle(.bordered)
                .disabled(appliedPrompt)
            }
        }
        .padding(18)
    }

    private func runAnalysis() {
        isLoading = true
        let config = AIConfig(settings: settings)
        Task {
            let outcome = await AIService.analyzeScene(image: image, config: config)
            await MainActor.run {
                analysis = outcome.value
                usedOffline = outcome.usedOffline
                note = outcome.note
                isLoading = false
            }
        }
    }

    private func runPrompt() {
        guard !vibe.isEmpty else { return }
        promptLoading = true
        let config = AIConfig(settings: settings)
        Task {
            let outcome = await AIService.lookPrompt(text: vibe, image: image, config: config)
            await MainActor.run {
                promptResult = outcome.value
                promptNote = outcome.note
                promptLoading = false
            }
        }
    }
}
