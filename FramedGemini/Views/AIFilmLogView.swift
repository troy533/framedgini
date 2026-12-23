import SwiftUI
import UIKit

/// Film Log: AI captions, tags, location mood and shot notes. Notes can be attached to the
/// photo (embedded in JPEG metadata on save) and stored in the local film log.
struct AIFilmLogView: View {
    @EnvironmentObject private var settings: SettingsStore
    @ObservedObject private var store = FilmLogStore.shared

    let image: UIImage
    let edit: EditSettings
    let onLogReady: (FilmLogEntry) -> Void

    @State private var caption = ""
    @State private var tagsText = ""
    @State private var locationMood = ""
    @State private var shotNote = ""
    @State private var note: String?
    @State private var usedOffline = false
    @State private var isLoading = false
    @State private var attached = false
    @State private var didRequest = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            generateCard
            if let note {
                AINotePill(text: note)
            }
            fieldsCard
            attachCard
            recentCard
        }
        .onAppear {
            if !didRequest {
                didRequest = true
                if caption.isEmpty && shotNote.isEmpty {
                    generate()
                }
            }
        }
    }

    private var generateCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Film Log")
                .font(Theme.serif(22, weight: .semibold))
                .foregroundStyle(Theme.creamInk)
            Text("Gemini writes a short caption, mood tags, location mood and a shot note for this frame. Saved notes go into the photo's JPEG metadata and the local film log.")
                .font(Theme.sans(13, weight: .medium))
                .foregroundStyle(Theme.creamInk.opacity(0.72))
                .fixedSize(horizontal: false, vertical: true)
            Button {
                generate()
            } label: {
                HStack(spacing: 8) {
                    if isLoading {
                        ProgressView()
                            .progressViewStyle(.circular)
                            .tint(.black)
                            .scaleEffect(0.8)
                    } else {
                        Image(systemName: "text.quote")
                            .font(.system(size: 14, weight: .bold))
                    }
                    Text(isLoading ? "Writing the film log…" : "Generate caption & notes")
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

    private var fieldsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Caption & metadata")
                .font(Theme.serif(20, weight: .bold))
                .foregroundStyle(.white)
            fieldBox(title: "Caption") {
                TextField("Short caption", text: $caption, axis: .vertical)
                    .lineLimit(1...3)
            }
            fieldBox(title: "Tags") {
                TextField("film, warm, street", text: $tagsText)
            }
            fieldBox(title: "Location / mood") {
                TextField("Quiet evening street", text: $locationMood)
            }
            fieldBox(title: "Shot note") {
                TextField("Light, composition, film look", text: $shotNote, axis: .vertical)
                    .lineLimit(2...5)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassRounded(24)
    }

    private func fieldBox<Content: View>(title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title.uppercased())
                .font(Theme.rounded(9, weight: .heavy))
                .tracking(0.7)
                .foregroundStyle(Theme.yellow.opacity(0.9))
            content()
                .font(Theme.sans(14, weight: .medium))
                .foregroundStyle(.white)
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(
                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                        .fill(Color.white.opacity(0.07))
                        .overlay(
                            RoundedRectangle(cornerRadius: 13, style: .continuous)
                                .stroke(Color.white.opacity(0.10), lineWidth: 1)
                        )
                )
        }
    }

    private var attachCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Button {
                attachAndSave()
            } label: {
                HStack(spacing: 7) {
                    Image(systemName: attached ? "checkmark.circle.fill" : "square.and.arrow.down.on.square")
                        .font(.system(size: 13, weight: .bold))
                    Text(attached ? "Note attached · tap Save in editor" : "Attach note, save log & copy")
                        .font(Theme.rounded(14, weight: .heavy))
                }
                .foregroundStyle(.black)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 13)
                .background(Capsule().fill(Theme.yellow))
            }
            .buttonStyle(.plain)

            Text("Saving the photo in the editor writes this caption, tags and note into the JPEG metadata and stores the entry in your local film log.")
                .font(Theme.sans(11, weight: .medium))
                .foregroundStyle(.white.opacity(0.5))
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassRounded(22)
    }

    private var recentCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Film log")
                    .font(Theme.serif(18, weight: .bold))
                    .foregroundStyle(.white)
                Spacer()
                Text("\(store.entries.count) saved")
                    .font(Theme.rounded(11, weight: .bold))
                    .foregroundStyle(.white.opacity(0.55))
            }
            if store.entries.isEmpty {
                Text("No film log entries yet. Attach a note to save your first one.")
                    .font(Theme.sans(12, weight: .medium))
                    .foregroundStyle(.white.opacity(0.55))
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                ForEach(Array(store.entries.prefix(3))) { entry in
                    VStack(alignment: .leading, spacing: 3) {
                        Text(entry.caption.isEmpty ? "Untitled frame" : entry.caption)
                            .font(Theme.rounded(13, weight: .bold))
                            .foregroundStyle(.white)
                            .lineLimit(2)
                        Text(logSubtitle(entry))
                            .font(Theme.sans(11, weight: .medium))
                            .foregroundStyle(.white.opacity(0.55))
                            .lineLimit(2)
                    }
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 13, style: .continuous).fill(Color.white.opacity(0.06)))
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassRounded(22)
    }

    private func logSubtitle(_ entry: FilmLogEntry) -> String {
        var parts: [String] = []
        if !entry.locationMood.isEmpty { parts.append(entry.locationMood) }
        if !entry.tags.isEmpty { parts.append(entry.tags.joined(separator: " · ")) }
        if !entry.look.isEmpty { parts.append(entry.look) }
        return parts.joined(separator: " — ")
    }

    // MARK: - Actions

    private func generate() {
        guard !isLoading else { return }
        isLoading = true
        note = nil
        attached = false
        let config = AIConfig(settings: settings)
        let target = image
        let currentEdit = edit
        Task {
            let outcome = await AIService.caption(image: target, edit: currentEdit, config: config)
            await MainActor.run {
                let value = outcome.value
                caption = value.caption
                tagsText = value.tags.joined(separator: ", ")
                locationMood = value.locationMood
                shotNote = value.shotNote
                usedOffline = outcome.usedOffline
                note = outcome.note
                isLoading = false
            }
        }
    }

    private func attachAndSave() {
        let tags = tagsText
            .split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
            .filter { !$0.isEmpty }
        let entry = FilmLogEntry(
            caption: caption.trimmingCharacters(in: .whitespacesAndNewlines),
            tags: tags,
            locationMood: locationMood.trimmingCharacters(in: .whitespacesAndNewlines),
            shotNote: shotNote.trimmingCharacters(in: .whitespacesAndNewlines),
            look: edit.look.name,
            frame: edit.frameStyle.name,
            aspect: aspectLabel()
        )
        store.add(entry)
        onLogReady(entry)
        UIPasteboard.general.string = entry.metadataText
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        attached = true
        note = "Film log saved and copied. Tap Save in the editor to embed it in the photo."
    }

    private func aspectLabel() -> String {
        let ratio = image.size.width / max(1, image.size.height)
        if ratio > 1.15 { return "4:3" }
        return "3:4"
    }
}
