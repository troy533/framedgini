import SwiftUI
import PhotosUI

/// Library curation / best-shot picker.
struct AICurationView: View {
    @EnvironmentObject private var settings: SettingsStore
    @State private var pickerItems: [PhotosPickerItem] = []
    @State private var images: [UIImage] = []
    @State private var result: CurationResult?
    @State private var note: String?
    @State private var usedOffline = false
    @State private var isLoading = false
    @State private var loadingImages = false
    @State private var pickedBestIndex: Int?

    let onReplaceImage: (UIImage) -> Void

    var body: some View {
        VStack(spacing: 14) {
            Text("Best Shot Picker")
                .font(Theme.serif(20, weight: .bold))
                .foregroundStyle(Theme.creamInk)
            PhotosPicker(selection: $pickerItems, maxSelectionCount: 6, matching: .images) {
                HStack(spacing: 6) {
                    Image(systemName: "photo.stack")
                    Text(loadingImages ? "Loading…" : "Select photos")
                }
                .font(Theme.rounded(14, weight: .heavy))
                .foregroundStyle(.black)
                .padding(.horizontal, 18)
                .padding(.vertical, 12)
                .background(Capsule().fill(Theme.yellow))
            }
            .buttonStyle(.plain)
            .disabled(loadingImages)
            .onChange(of: pickerItems) { _, items in
                loadSelection(items)
            }
            if !images.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(Array(images.enumerated()), id: \.offset) { pair in
                            Image(uiImage: pair.element)
                                .resizable()
                                .scaledToFill()
                                .frame(width: 62, height: 62)
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        }
                    }
                }
                Button {
                    runCuration()
                } label: {
                    HStack(spacing: 6) {
                        if isLoading { ProgressView().scaleEffect(0.8) }
                        Text(isLoading ? "Ranking…" : "Rank")
                    }
                    .font(Theme.rounded(14, weight: .heavy))
                    .foregroundStyle(.black)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 12)
                    .background(Capsule().fill(Theme.yellow))
                }
                .buttonStyle(.plain)
                .disabled(isLoading || images.count < 2)
            }
            if let result {
                Text(result.summary)
                    .font(Theme.sans(13, weight: .medium))
                    .foregroundStyle(Theme.creamInk)
                ForEach(Array(result.ranking.enumerated()), id: \.offset) { pair in
                    Text("Photo \(pair.element.index): \(String(format: "%.1f", pair.element.score))")
                        .font(Theme.sans(12, weight: .medium))
                        .foregroundStyle(Theme.creamInk.opacity(0.8))
                }
            }
            if let note {
                AINotePill(text: note)
            }
        }
        .padding(18)
    }

    private func loadSelection(_ items: [PhotosPickerItem]) {
        guard !items.isEmpty else { return }
        loadingImages = true
        result = nil
        note = nil
        pickedBestIndex = nil
        let batch = Array(items.prefix(6))
        Task {
            var loaded: [UIImage] = []
            for item in batch {
                if let data = try? await item.loadTransferable(type: Data.self),
                   let img = UIImage(data: data)?.normalizedUp() {
                    loaded.append(img)
                }
            }
            await MainActor.run {
                images = loaded
                loadingImages = false
                if loaded.count != batch.count && !batch.isEmpty {
                    note = "Some photos could not be loaded."
                }
            }
        }
    }

    private func runCuration() {
        guard !isLoading, images.count >= 2 else { return }
        isLoading = true
        note = nil
        let config = AIConfig(settings: settings)
        let batch = images
        Task {
            let outcome = await AIService.curate(images: batch, config: config)
            await MainActor.run {
                result = outcome.value
                usedOffline = outcome.usedOffline
                note = outcome.note
                isLoading = false
            }
        }
    }
}
