import SwiftUI
import PhotosUI

/// AI Reframe view: suggests alternative crops for a photo.
struct AIReframeView: View {
    @EnvironmentObject private var settings: SettingsStore
    let image: UIImage
    let onApplyCrop: (CGRect) -> Void
    let onReplaceImage: (UIImage) -> Void

    @State private var result: ReframeResult?
    @State private var isRunning = false
    @State private var note: String?
    @State private var usedOffline = false

    var body: some View {
        VStack(spacing: 14) {
            Text("AI Reframe")
                .font(Theme.serif(20, weight: .bold))
                .foregroundStyle(Theme.creamInk)
            Image(uiImage: image)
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
                ForEach(result.options, id: \.title) { option in
                    Button(option.title) {
                        onApplyCrop(option.crop.cgRect)
                    }
                    .buttonStyle(.bordered)
                }
            }
            if let note {
                AINotePill(text: note)
            }
        }
        .padding(18)
    }

    private func runReframe() {
        isRunning = true
        let config = AIConfig(settings: settings)
        Task {
            let outcome = await AIService.reframe(image: image, config: config)
            await MainActor.run {
                result = outcome.value
                usedOffline = outcome.usedOffline
                note = outcome.note
                isRunning = false
            }
        }
    }
}
