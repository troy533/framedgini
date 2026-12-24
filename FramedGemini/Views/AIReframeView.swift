import SwiftUI
import PhotosUI

/// AI Reframe view: suggests alternative crops for a photo.
struct AIReframeView: View {
    @EnvironmentObject private var settings: SettingsStore
    @State private var target: UIImage?
    @State private var result: ReframeResult?
    @State private var isRunning = false
    @State private var note: String?
    @State private var usedOffline = false

    let onApplyCrop: (CGRect) -> Void
    let onReplaceImage: (UIImage) -> Void

    var body: some View {
        VStack(spacing: 14) {
            Text("AI Reframe")
                .font(Theme.serif(20, weight: .bold))
                .foregroundStyle(Theme.creamInk)
            if let target {
                Image(uiImage: target)
                    .resizable()
                    .scaledToFit()
                    .frame(maxHeight: 200)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                if isRunning {
                    ProgressView()
                } else {
                    Button("Suggest Crops") {
                        runReframe()
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(Theme.yellow)
                }
                if let result {
                    Text(result.suggestion)
                        .font(Theme.sans(13, weight: .medium))
                        .foregroundStyle(Theme.creamInk)
                    ForEach(result.options, id: \.title) { option in
                        Button(option.title) {
                            onApplyCrop(option.crop)
                        }
                        .buttonStyle(.bordered)
                    }
                }
            } else {
                Text("No photo selected")
                    .font(Theme.sans(13, weight: .medium))
                    .foregroundStyle(Theme.creamInk.opacity(0.6))
            }
            if let note {
                AINotePill(text: note)
            }
        }
        .padding(18)
    }

    private func runReframe() {
        guard let target else { return }
        isRunning = true
        let config = AIConfig(settings: settings)
        Task {
            let outcome = await AIService.reframe(image: target, config: config)
            await MainActor.run {
                result = outcome.value
                usedOffline = outcome.usedOffline
                note = outcome.note
                isRunning = false
            }
        }
    }
}
