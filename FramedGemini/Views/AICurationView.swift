import SwiftUI
import PhotosUI
import UIKit

/// Library curation / best-shot picker: select up to 6 burst photos, rank them by
/// composition and exposure balance, and open the best one in the editor.
struct AICurationView: View {
    @EnvironmentObject private var settings: SettingsStore

    let onReplaceImage: (UIImage) -> Void

    @State private var pickerItems: [PhotosPickerItem] = []
    @State private var images: [UIImage] = []
    @State private var result: CurationResult?
    @State private var note: String?
    @State private var usedOffline = false
    @State private var isLoading = false
    @State private var loadingImages = false
    @State private var pickedBestIndex: Int?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            pickCard
            if let note {
                AINotePill(text: note)
            }
            if !images.isEmpty {
                thumbStrip
            }
            if let result {
                resultCard(result)
            }
        }
        .onChange(of: pickerItems) { _, items in
            loadSelection(items)
        }
    }

    private var pickCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Best Shot Picker")
                .font(Theme.serif(22, weight: .semibold))
                .foregroundStyle(Theme.creamInk)
            Text("Pick 2 to 6 photos from a burst. Framed ranks them by composition and exposure balance and names the leader.")
                .font(Theme.sans(13, weight: .medium))
                .foregroundStyle(Theme.creamInk.opacity(0.72))
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 10) {
                PhotosPicker(
                    selection: $pickerItems,
                    maxSelectionCount: 6,
                    matching: .images
                ) {
                    HStack(spacing: 6) {
                        Image(systemName: "photo.stack")
                            .font(.system(size: 13, weight: .bold))
                        Text(loadingImages ? "Loading…" : "Select photos")
                            .font(Theme.rounded(14, weight: .heavy))
                    }
                    .foregroundStyle(Theme.creamInk)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(Capsule().fill(Theme.creamInk.opacity(0.10)))
                }
                .buttonStyle(.plain)
                .disabled(loadingImages)

                Button {
                    runCuration()
                } label: {
                    HStack(spacing: 6) {
                        if isLoading {
                            ProgressView()
                                .progressViewStyle(.circular)
                                .tint(.black)
                                .scaleEffect(0.8)
                        } else {
                            Image(systemName: "trophy.fill")
                                .font(.system(size: 12, weight: .bold))
                        }
                        Text(isLoading ? "Ranking…" : "Rank")
                            .font(Theme.rounded(14, weight: .heavy))
                    }
                    .foregroundStyle(.black)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 12)
                    .background(Capsule().fill(Theme.yellow))
                }
                .buttonStyle(.plain)
                .disabled(isLoading || images.count < 2)
                .opacity(images.count < 2 ? 0.5 : 1)
            }

            if images.count == 1 {
                Text("Select at least one more photo to compare.")
                    .font(Theme.sans(12, weight: .medium))
                    .foregroundStyle(Theme.creamInk.opacity(0.6))
            }
            if loadingImages {
                HStack(spacing: 8) {
                    ProgressView().tint(Theme.creamInk).scaleEffect(0.8)
                    Text("Loading selected photos…")
                        .font(Theme.sans(12, weight: .medium))
                        .foregroundStyle(Theme.creamInk.opacity(0.65))
                }
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Theme.cream))
        .shadow(color: .black.opacity(0.35), radius: 18, y: 8)
    }

    private var thumbStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(Array(images.enumerated()), id: \.offset) { pair in
                    ZStack(alignment: .topLeading) {
                        Image(uiImage: pair.element)
                            .resizable()
                            .scaledToFill()
                            .frame(width: 62, height: 62)
                            .clipped()
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        Text("\(pair.offset + 1)")
                            .font(Theme.rounded(10, weight: .heavy))
                            .foregroundStyle(.black)
                            .frame(width: 20, height: 20)
                            .background(Circle().fill(Theme.yellow))
                            .padding(4)
                    }
                }
            }
            .padding(.vertical, 2)
        }
    }

    private func resultCard(_ result: CurationResult) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Ranking")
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
            if !result.summary.isEmpty {
                Text(result.summary)
                    .font(Theme.sans(13, weight: .semibold))
                    .foregroundStyle(Theme.creamInk.opacity(0.82))
                    .fixedSize(horizontal: false, vertical: true)
            }
            ForEach(Array(result.ranking.enumerated()), id: \.element.id) { pair in
                rankingRow(pair.element, place: pair.offset + 1)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Theme.cream))
        .shadow(color: .black.opacity(0.35), radius: 18, y: 8)
    }

    private func rankingRow(_ item: CurationItem, place: Int) -> some View {
        let imageIndex = item.index - 1
        let thumb: UIImage? = (imageIndex >= 0 && imageIndex < images.count) ? images[imageIndex] : nil
        return HStack(alignment: .center, spacing: 12) {
            ZStack(alignment: .topLeading) {
                if let thumb {
                    Image(uiImage: thumb)
                        .resizable()
                        .scaledToFill()
                } else {
                    Theme.creamInk.opacity(0.10)
                }
            }
            .frame(width: 54, height: 54)
            .clipped()
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(alignment: .topLeading) {
                Text(place == 1 ? "BEST" : "#\(place)")
                    .font(Theme.rounded(8, weight: .heavy))
                    .foregroundStyle(.black)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(place == 1 ? Theme.yellow : Theme.cream.opacity(0.9)))
                    .padding(3)
            }

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text("Photo \(item.index)")
                        .font(Theme.rounded(14, weight: .heavy))
                        .foregroundStyle(Theme.creamInk)
                    Text(String(format: "%.1f", item.score))
                        .font(Theme.rounded(13, weight: .heavy))
                        .monospacedDigit()
                        .foregroundStyle(Theme.amber)
                }
                Text(String(format: "Composition %.1f · Exposure %.1f", item.composition, item.exposure))
                    .font(Theme.sans(11, weight: .semibold))
                    .foregroundStyle(Theme.creamInk.opacity(0.62))
                if !item.note.isEmpty {
                    Text(item.note)
                        .font(Theme.sans(11, weight: .medium))
                        .foregroundStyle(Theme.creamInk.opacity(0.72))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 6)
            if let thumb {
                Button {
                    onReplaceImage(thumb)
                    pickedBestIndex = item.index
                    UINotificationFeedbackGenerator().notificationOccurred(.success)
                } label: {
                    Text(pickedBestIndex == item.index ? "Opened" : "Use")
                        .font(Theme.rounded(12, weight: .heavy))
                        .foregroundStyle(pickedBestIndex == item.index ? Theme.creamInk : Color.black)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(
                            Capsule().fill(pickedBestIndex == item.index ? Theme.creamInk.opacity(0.14) : Theme.yellow)
                        )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.creamInk.opacity(0.06)))
    }

    // MARK: - Actions

    private func loadSelection(_ items: [PhotosPickerItem]) {
        guard !items.isEmpty else {
            images = []
            result = nil
            return
        }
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
        pickedBestIndex = nil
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
