import SwiftUI
import UIKit

/// Full film editor: live preview card, Looks / Adjust / Effects / Frames tabs,
/// filmstrip thumbnails, date stamp, and full-resolution Save + Share export.
struct EditorScreen: View {
    @EnvironmentObject private var settings: SettingsStore
    @Environment(\.dismiss) private var dismiss

    @State private var shot: CapturedShot

    @State private var baseMode: BaseMode = .framed
    @State private var edit: EditSettings
    @State private var previewImage: UIImage?
    @State private var lookThumbnails: [FilmLook: UIImage] = [:]
    @State private var activeTab: EditorTab = .looks
    @State private var isSaving = false
    @State private var toast: String?
    @State private var toastTask: Task<Void, Never>?
    @State private var activeSheet: ActiveSheet?
    @State private var pendingLog: FilmLogEntry?
    @State private var undoStack: [EditSettings] = []
    @State private var redoStack: [EditSettings] = []
    @State private var isUndoing = false

    enum BaseMode: String, CaseIterable, Identifiable, Hashable {
        case framed = "Framed"
        case full = "Full"

        var id: String { rawValue }
    }

    enum EditorTab: String, CaseIterable, Identifiable {
        case looks = "Looks"
        case adjust = "Adjust"
        case effects = "Effects"
        case frames = "Frames"

        var id: String { rawValue }
    }

    private enum ActiveSheet: Identifiable {
        case settings
        case coach
        case ai
        case share(SharePayload)

        var id: String {
            switch self {
            case .settings: return "settings"
            case .coach: return "coach"
            case .ai: return "ai"
            case .share(let payload): return "share-\(payload.id.uuidString)"
            }
        }
    }

    private struct RenderKey: Hashable {
        let mode: BaseMode
        let settings: EditSettings
        let width: Int
        let shotID: UUID
    }

    private struct ThumbKey: Hashable {
        let mode: BaseMode
        let width: Int
        let shotID: UUID
    }

    init(shot: CapturedShot) {
        _shot = State(initialValue: shot)
        var initial = EditSettings()
        initial.date = shot.captureDate
        _edit = State(initialValue: initial)
    }

    private var baseImage: UIImage {
        baseMode == .framed ? shot.framedImage : shot.fullImage
    }

    var body: some View {
        ZStack {
            Theme.studio.ignoresSafeArea()

            VStack(spacing: 0) {
                topBar
                previewArea
                editorPanel
            }

            if let toast {
                Text(toast)
                    .font(Theme.rounded(13, weight: .bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .glassCapsule()
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                    .padding(.top, 68)
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .allowsHitTesting(false)
            }
        }
        .animation(.spring(response: 0.3, dampingFraction: 0.84), value: toast)
        .preferredColorScheme(.dark)
        .onChange(of: edit) { old, new in
            guard !isUndoing, old != new else { return }
            undoStack.append(old)
            if undoStack.count > 40 { undoStack.removeFirst() }
            redoStack.removeAll()
        }
        .task(id: RenderKey(mode: baseMode, settings: edit, width: Int(baseImage.size.width), shotID: shot.id)) {
            await renderPreview()
        }
        .task(id: ThumbKey(mode: baseMode, width: Int(baseImage.size.width), shotID: shot.id)) {
            await renderThumbnails()
        }
        .sheet(item: $activeSheet) { sheet in
            sheetContent(sheet)
        }
    }

    // MARK: - Sheets

    @ViewBuilder
    private func sheetContent(_ sheet: ActiveSheet) -> some View {
        switch sheet {
        case .settings:
            SettingsSheet()
                .environmentObject(settings)
        case .coach:
            CoachPanel(
                image: baseImage,
                framingRect: CGRect(x: 0, y: 0, width: 1, height: 1),
                viewAspect: baseImage.size.width / max(1, baseImage.size.height),
                horizonLevel: true,
                onApply: { advice in
                    edit = advice.applying(to: edit)
                    showToast("Coach suggestions applied")
                }
            )
            .environmentObject(settings)
        case .ai:
            AIStudioSheet(
                image: baseImage,
                edit: edit,
                onApplyRecipe: { recipe in
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                        edit = recipe.apply(to: edit)
                    }
                    showToast("AI recipe applied · \(recipe.filmLook.name)")
                },
                onApplyCrop: { rect in
                    applyCrop(rect)
                },
                onApplyFix: { fix in
                    applyFix(fix)
                },
                onReplaceImage: { newImage in
                    replaceImage(newImage)
                },
                onUseCrop: { source, rect in
                    useCrop(source: source, rect: rect)
                },
                onLogReady: { entry in
                    pendingLog = entry
                }
            )
            .environmentObject(settings)
        case .share(let payload):
            ShareSheet(items: payload.items)
        }
    }

    // MARK: - Top bar

    private var topBar: some View {
        HStack(spacing: 10) {
            Button {
                dismiss()
            } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 40, height: 40)
                    .glass(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Back to camera")

            Spacer(minLength: 4)

            baseModeToggle

            Spacer(minLength: 4)

            Button {
                activeSheet = .ai
            } label: {
                Image(systemName: "wand.and.stars")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(Theme.yellow)
                    .frame(width: 40, height: 40)
                    .glass(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Open AI Studio")

            Button {
                activeSheet = .coach
            } label: {
                Image(systemName: "sparkles")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(Theme.yellow)
                    .frame(width: 40, height: 40)
                    .glass(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Ask Gemini Shot Coach")

            Button {
                activeSheet = .settings
            } label: {
                Image(systemName: "gearshape.fill")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 40, height: 40)
                    .glass(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Open settings")
        }
        .padding(.horizontal, 16)
        .padding(.top, 4)
    }

    private var baseModeToggle: some View {
        HStack(spacing: 2) {
            ForEach(BaseMode.allCases) { mode in
                Button {
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                        baseMode = mode
                    }
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                } label: {
                    Text(mode.rawValue)
                        .font(Theme.rounded(11, weight: .heavy))
                        .foregroundStyle(baseMode == mode ? Color.black : Color.white.opacity(0.8))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background {
                            if baseMode == mode {
                                Capsule().fill(Theme.yellow)
                            }
                        }
                }
                .buttonStyle(.plain)
                .accessibilityLabel(mode.rawValue)
                .accessibilityAddTraits(baseMode == mode ? .isSelected : [])
            }
        }
        .padding(3)
        .glassCapsule()
    }

    // MARK: - Preview

    private var previewArea: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .fill(Color.white)
                .shadow(color: .black.opacity(0.45), radius: 24, y: 12)

            if let previewImage {
                Image(uiImage: previewImage)
                    .resizable()
                    .scaledToFit()
                    .clipShape(RoundedRectangle(cornerRadius: 3, style: .continuous))
                    .padding(12)
            } else {
                ProgressView()
                    .tint(Theme.creamInk)
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Editor panel

    private var editorPanel: some View {
        VStack(spacing: 10) {
            tabBar
            Group {
                switch activeTab {
                case .looks:
                    LooksPanel(edit: $edit, thumbnails: lookThumbnails)
                case .adjust:
                    AdjustPanel(adjustments: $edit.adjustments)
                case .effects:
                    EffectsPanel(effects: $edit.effects)
                case .frames:
                    FramesPanel(edit: $edit)
                }
            }
            .frame(height: 166)
            bottomActions
        }
        .padding(.top, 8)
    }

    private var tabBar: some View {
        HStack(spacing: 6) {
            ForEach(EditorTab.allCases) { tab in
                Button {
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                        activeTab = tab
                    }
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                } label: {
                    VStack(spacing: 5) {
                        Text(tab.rawValue)
                            .font(Theme.rounded(13, weight: activeTab == tab ? .heavy : .semibold))
                            .foregroundStyle(activeTab == tab ? Color.white : Color.white.opacity(0.55))
                        Capsule()
                            .fill(activeTab == tab ? Theme.yellow : Color.clear)
                            .frame(width: 20, height: 3)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .background {
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(activeTab == tab ? Color.white.opacity(0.08) : Color.clear)
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel(tab.rawValue)
                .accessibilityAddTraits(activeTab == tab ? .isSelected : [])
            }
        }
        .padding(.horizontal, 14)
    }

    private var bottomActions: some View {
        HStack(spacing: 10) {
            Button {
                dismiss()
            } label: {
                Image(systemName: "trash")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 44, height: 44)
                    .glass(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Delete")

            Button {
                undo()
            } label: {
                Image(systemName: "arrow.uturn.backward")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(undoStack.isEmpty ? Color.white.opacity(0.35) : .white)
                    .frame(width: 40, height: 40)
                    .glass(Circle())
            }
            .buttonStyle(.plain)
            .disabled(undoStack.isEmpty)
            .accessibilityLabel("Undo")

            Button {
                redo()
            } label: {
                Image(systemName: "arrow.uturn.forward")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(redoStack.isEmpty ? Color.white.opacity(0.35) : .white)
                    .frame(width: 40, height: 40)
                    .glass(Circle())
            }
            .buttonStyle(.plain)
            .disabled(redoStack.isEmpty)
            .accessibilityLabel("Redo")

            Spacer()

            Button {
                saveOriginal()
            } label: {
                Text("Save Original")
                    .font(Theme.rounded(12, weight: .heavy))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 12)
                    .glassCapsule()
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Save Original")

            Button {
                saveSelected()
            } label: {
                HStack(spacing: 7) {
                    if isSaving {
                        ProgressView()
                            .progressViewStyle(.circular)
                            .tint(.black)
                            .scaleEffect(0.8)
                    } else {
                        Image(systemName: "arrow.down.to.line")
                            .font(.system(size: 13, weight: .heavy))
                    }
                    Text("Save")
                        .font(Theme.rounded(16, weight: .heavy))
                }
                .foregroundStyle(.black)
                .padding(.horizontal, 30)
                .padding(.vertical, 13)
                .background(Capsule().fill(Theme.yellow))
                .shadow(color: Theme.yellow.opacity(0.35), radius: 12, y: 4)
            }
            .buttonStyle(.plain)
            .disabled(isSaving)
            .accessibilityLabel("Save photo")
        }
        .padding(.horizontal, 18)
        .padding(.top, 4)
        .padding(.bottom, 12)
    }

    private func undo() {
        guard let previous = undoStack.popLast() else { return }
        isUndoing = true
        redoStack.append(edit)
        edit = previous
        DispatchQueue.main.async { isUndoing = false }
    }

    private func redo() {
        guard let next = redoStack.popLast() else { return }
        isUndoing = true
        undoStack.append(edit)
        edit = next
        DispatchQueue.main.async { isUndoing = false }
    }

    // MARK: - Rendering

    @MainActor
    private func renderPreview() async {
        let source = baseImage.scaledDown(maxDimension: CGFloat(820))
        let settingsCopy = edit
        try? await Task.sleep(for: .milliseconds(70))
        if Task.isCancelled { return }
        let rendered = FilmRenderer.shared.render(image: source, settings: settingsCopy)
        if Task.isCancelled { return }
        previewImage = rendered
    }

    @MainActor
    private func renderThumbnails() async {
        let source = baseImage
        var result: [FilmLook: UIImage] = [:]
        for look in [FilmLook.original, .cine, .honey, .sienna, .arc] {
            if Task.isCancelled { return }
            result[look] = FilmRenderer.shared.thumbnail(image: source, look: look, maxDimension: CGFloat(180))
        }
        if Task.isCancelled { return }
        lookThumbnails = result
    }

    // MARK: - Export

    private func saveOriginal() {
        guard !isSaving else { return }
        isSaving = true
        let source = shot.fullImage
        Task {
            do {
                try await PhotoSaver.save(image: source)
                await MainActor.run {
                    isSaving = false
                    UINotificationFeedbackGenerator().notificationOccurred(.success)
                    showToast("Saved original photo")
                }
            } catch {
                await MainActor.run {
                    isSaving = false
                    showToast("Could not save. Check Photo Library access.")
                }
            }
        }
    }

    private func saveSelected() {
        guard !isSaving else { return }
        isSaving = true
        let source = baseImage
        let settingsCopy = edit
        // Original look saves the plain unedited photo with no frame, effects or date stamp.
        if edit.look == .original {
            Task {
                do {
                    try await PhotoSaver.save(image: source)
                    await MainActor.run {
                        isSaving = false
                        UINotificationFeedbackGenerator().notificationOccurred(.success)
                        showToast("Saved original photo")
                    }
                } catch {
                    await MainActor.run {
                        isSaving = false
                        showToast("Could not save. Check Photo Library access.")
                    }
                }
            }
            return
        }
        let logCandidate = pendingLog
        let lookName = edit.look.name
        let frameName = edit.frameStyle.name
        let aspectName = shot.aspect.rawValue
        Task {
            let rendered = await Task.detached(priority: .userInitiated) {
                FilmRenderer.shared.render(image: source, settings: settingsCopy)
            }.value
            let entry: FilmLogEntry? = {
                guard let logCandidate else { return nil }
                var updated = logCandidate
                updated.look = lookName
                updated.frame = frameName
                updated.aspect = aspectName
                return updated
            }()
            do {
                try await PhotoSaver.save(image: rendered, log: entry)
                if let entry, !FilmLogStore.shared.entries.contains(where: { $0.id == entry.id }) {
                    FilmLogStore.shared.add(entry)
                }
                await MainActor.run {
                    pendingLog = nil
                    isSaving = false
                    UINotificationFeedbackGenerator().notificationOccurred(.success)
                    showToast(entry == nil ? "Saved to Photos" : "Saved to Photos with film log")
                }
            } catch {
                await MainActor.run {
                    isSaving = false
                    showToast("Could not save. Check Photo Library access.")
                }
            }
        }
    }

    private func saveBoth() {
        guard !isSaving else { return }
        isSaving = true
        let framed = shot.framedImage
        let full = shot.fullImage
        let settingsCopy = edit
        Task {
            let outputs = await Task.detached(priority: .userInitiated) { () -> [UIImage] in
                let framedOut = FilmRenderer.shared.render(image: framed, settings: settingsCopy)
                let fullOut = FilmRenderer.shared.render(image: full, settings: settingsCopy)
                return [framedOut, fullOut]
            }.value
            do {
                for image in outputs {
                    try await PhotoSaver.save(image)
                }
                await MainActor.run {
                    isSaving = false
                    UINotificationFeedbackGenerator().notificationOccurred(.success)
                    showToast("Saved framed + full to Photos")
                }
            } catch {
                await MainActor.run {
                    isSaving = false
                    showToast("Could not save both. Check Photo Library access.")
                }
            }
        }
    }

    private func shareCurrent() {
        guard !isSaving else { return }
        isSaving = true
        let source = baseImage
        let settingsCopy = edit
        Task {
            let rendered = await Task.detached(priority: .userInitiated) {
                FilmRenderer.shared.render(image: source, settings: settingsCopy)
            }.value
            await MainActor.run {
                isSaving = false
                activeSheet = .share(SharePayload(items: [rendered]))
            }
        }
    }

    // MARK: - AI actions

    private func applyCrop(_ rect: CGRect) {
        let normalized = rect.intersection(CGRect(x: 0, y: 0, width: 1, height: 1))
        guard !normalized.isNull, normalized.width > 0.04, normalized.height > 0.04 else {
            showToast("That crop is too small")
            return
        }
        let source = baseImage
        guard let cropped = source.croppedToNormalizedRect(normalized) else {
            showToast("Could not crop this photo")
            return
        }
        shot = CapturedShot(
            fullImage: source,
            framedImage: cropped,
            framingRect: normalized,
            viewAspect: source.size.width / max(1, source.size.height),
            aspect: shot.aspect,
            captureDate: shot.captureDate
        )
        baseMode = .framed
        pendingLog = nil
        showToast("Smart crop applied")
    }

    private func replaceImage(_ newImage: UIImage) {
        let fixed = newImage.normalizedUp()
        let date = Date()
        shot = CapturedShot(
            fullImage: fixed,
            framedImage: fixed,
            framingRect: CGRect(x: 0, y: 0, width: 1, height: 1),
            viewAspect: fixed.size.width / max(1, fixed.size.height),
            aspect: .portrait34,
            captureDate: date
        )
        var next = EditSettings()
        next.look = edit.look
        next.date = date
        edit = next
        baseMode = .framed
        pendingLog = nil
        lookThumbnails = [:]
        previewImage = nil
        showToast("Photo loaded")
    }

    private func useCrop(source: UIImage, rect: CGRect) {
        let fixed = source.normalizedUp()
        let normalized = rect.intersection(CGRect(x: 0, y: 0, width: 1, height: 1))
        guard let cropped = fixed.croppedToNormalizedRect(normalized) else {
            showToast("Could not apply that crop")
            return
        }
        let date = Date()
        shot = CapturedShot(
            fullImage: fixed,
            framedImage: cropped,
            framingRect: normalized,
            viewAspect: fixed.size.width / max(1, fixed.size.height),
            aspect: shot.aspect,
            captureDate: date
        )
        var next = edit
        next.date = date
        edit = next
        baseMode = .framed
        pendingLog = nil
        showToast("Reframe applied")
    }

    private func applyFix(_ fix: CritiqueFix) {
        var appliedSomething = false
        if fix.hasRecipe {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                edit = fix.recipe.apply(to: edit)
            }
            appliedSomething = true
        }
        if fix.hasCrop && !fix.crop.isFullFrame {
            let normalized = fix.crop.cgRect
            let source = baseImage
            if let cropped = source.croppedToNormalizedRect(normalized) {
                shot = CapturedShot(
                    fullImage: source,
                    framedImage: cropped,
                    framingRect: normalized,
                    viewAspect: source.size.width / max(1, source.size.height),
                    aspect: shot.aspect,
                    captureDate: shot.captureDate
                )
                baseMode = .framed
                appliedSomething = true
            }
        }
        if appliedSomething {
            pendingLog = nil
            showToast("Fix applied: \(fix.title)")
        } else {
            showToast("This fix has no change to apply")
        }
    }

    private func showToast(_ message: String) {
        toastTask?.cancel()
        withAnimation(.spring(response: 0.3, dampingFraction: 0.84)) {
            toast = message
        }
        toastTask = Task {
            try? await Task.sleep(for: .seconds(2.2))
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.25)) {
                toast = nil
            }
        }
    }
}