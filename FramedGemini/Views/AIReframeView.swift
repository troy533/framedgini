import SwiftUI
import PhotosUI
import UIKit

/// AI Reframe: open any library photo (or the current one) and generate alternative
/// composition crops with aspect, lens suggestion and rationale.
struct AIReframeView: View {
    @EnvironmentObject private var settings: SettingsStore

    let image: UIImage
    let onUseCrop: (UIImage, CGRect) -> Void
    let onReplaceImage: (UIImage) -> Void

    @State private var sourceImage: UIImage
    @State private var options: [ReframeOption] = []
    @State private var note: String?
    @State private var usedOffline = false
    @State private var isLoading = false
    @State private var pickerItem: PhotosPickerItem?
    @State private var appliedID: String?

    init(
        image: UIImage,
        onUseCrop: @escaping (UIImage, CGRect) -> Void,
        onReplaceImage: @escaping (UIImage) -> Void
    ) {
        self.image = image
        self.onUseCrop = onUseCrop
        self.onReplaceImage = onReplaceImage
        _sourceImage = State(initialValue: image)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            headerCard
            if let note {
                AINotePill(text: note)
            }
            if isLoading && options.isEmpty {
                loadingCard
            } else if !options.isEmpty {
                optionsList
            }
        }
        .onAppear {
            if options.isEmpty && !isLoading {
                runReframe(sourceImage)
            }
        }
        .onChange(of: pickerItem) { _, item in
            loadPicked(item)
        }
    }

    private var headerCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("AI Reframe")
                .font(Theme.serif(22, weight: .semibold))
                .foregroundStyle(Theme.creamInk)
            Text("Gemini proposes new crops for this photo: hero, rule of thirds, tight detail and cinematic wide. On-device Vision takes over offline.")
                .font(Theme.sans(13, weight: .medium))
                .foregroundStyle(Theme.creamInk.opacity(0.72))
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 10) {
                Button {
                    runReframe(sourceImage)
                } label: {
                    HStack(spacing: 7) {
                        if isLoading {
                            ProgressView()
                                .progressViewStyle(.circular)
                                .tint(.black)
                                .scaleEffect(0.8)
                        } else {
                            Image(systemName: "crop.rotate")
                                .font(.system(size: 13, weight: .bold))
                        }
                        Text(isLoading ? "Finding crops…" : "AI Reframe")
                            .font(Theme.rounded(14, weight: .heavy))
                    }
                    .foregroundStyle(.black)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(Capsule().fill(Theme.yellow))
                }
                .buttonStyle(.plain)
                .disabled(isLoading)

                PhotosPicker(selection: $pickerItem, matching: .images) {
                    HStack(spacing: 6) {
                        Image(systemName: "photo.on.rectangle")
                            .font(.system(size: 12, weight: .bold))
                        Text("Choose photo")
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

    private var loadingCard: some View {
        HStack(spacing: 10) {
            ProgressView()
                .tint(Theme.yellow)
            Text("Reading the composition…")
                .font(Theme.rounded(13, weight: .bold))
                .foregroundStyle(.white.opacity(0.8))
            Spacer()
        }
        .padding(16)
        .glassRounded(20)
    }

    private var optionsList: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Suggested crops")
                    .font(Theme.serif(20, weight: .bold))
                    .foregroundStyle(.white)
                Spacer()
                Text(usedOffline ? "On-device Vision" : "Gemini")
                    .font(Theme.rounded(10, weight: .heavy))
                    .foregroundStyle(Theme.yellow)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(options) { option in
                        optionCard(option)
                    }
                }
                .padding(.vertical, 4)
            }
        }
    }

    private func optionCard(_ option: ReframeOption) -> some View {
        let preview = sourceImage.croppedToNormalizedRect(option.crop.cgRect)
        return VStack(alignment: .leading, spacing: 8) {
            ZStack(alignment: .topLeading) {
                if let preview {
                    Image(uiImage: preview)
                        .resizable()
                        .scaledToFill()
                } else {
                    LinearGradient(
                        colors: [Theme.studioElevated, Theme.studio],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                }
            }
            .frame(width: 148, height: 184)
            .clipped()
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(alignment: .topLeading) {
                Text(option.aspect)
                    .font(Theme.rounded(10, weight: .heavy))
                    .foregroundStyle(.black)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(Theme.yellow))
                    .padding(7)
            }
            .overlay(alignment: .bottomTrailing) {
                Text(AIRecipeText.zoomLabel(option.zoom))
                    .font(Theme.rounded(10, weight: .heavy))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(Color.black.opacity(0.55)))
                    .padding(7)
            }

            Text(option.title)
                .font(Theme.rounded(13, weight: .heavy))
                .foregroundStyle(.white)
                .lineLimit(1)
            Text(option.rationale)
                .font(Theme.sans(11, weight: .medium))
                .foregroundStyle(.white.opacity(0.62))
                .lineLimit(3)
                .fixedSize(horizontal: false, vertical: true)
                .frame(height: 44, alignment: .topLeading)

            Button {
                onUseCrop(sourceImage, option.crop.cgRect)
                appliedID = option.id
                UINotificationFeedbackGenerator().notificationOccurred(.success)
            } label: {
                Text(appliedID == option.id ? "Crop applied" : "Use this crop")
                    .font(Theme.rounded(12, weight: .heavy))
                    .foregroundStyle(appliedID == option.id ? Theme.yellow : Color.black)
                    .frame(width: 148)
                    .padding(.vertical, 9)
                    .background(
                        Capsule().fill(appliedID == option.id ? Color.white.opacity(0.14) : Theme.yellow)
                    )
            }
            .buttonStyle(.plain)
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Color.white.opacity(0.06)))
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(Color.white.opacity(0.10), lineWidth: 1)
        )
    }

    // MARK: - Actions

    private func loadPicked(_ item: PhotosPickerItem?) {
        guard let item else { return }
        Task {
            if let data = try? await item.loadTransferable(type: Data.self),
               let picked = UIImage(data: data)?.normalizedUp() {
                await MainActor.run {
                    sourceImage = picked
                    pickerItem = nil
                    appliedID = nil
                    onReplaceImage(picked)
                    runReframe(picked)
                }
            } else {
                await MainActor.run {
                    pickerItem = nil
                    note = "Could not open that photo."
                }
            }
        }
    }

    private func runReframe(_ target: UIImage) {
        guard !isLoading else { return }
        isLoading = true
        note = nil
        options = []
        appliedID = nil
        let config = AIConfig(settings: settings)
        Task {
            let outcome = await AIService.reframe(image: target, config: config)
            await MainActor.run {
                options = outcome.value.options
                usedOffline = outcome.usedOffline
                note = outcome.note
                isLoading = false
            }
        }
    }
}
