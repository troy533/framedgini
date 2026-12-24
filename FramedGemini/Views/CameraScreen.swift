import SwiftUI
import PhotosUI
import UIKit

/// Main camera screen.
/// Launch state is a clean viewfinder with no framing box. Tapping "Analysis" spawns a fixed
/// target layer, runs Vision saliency + optional Gemini scene analysis, and lets the user drag
/// the movable "+" crosshair into the target. Once the "+" stays within 24pt of the target
/// center (dwell + haptic) the UI expands into full framing mode.
struct CameraScreen: View {
    @EnvironmentObject private var settings: SettingsStore
    @StateObject private var camera = CameraController()
    @Environment(\.scenePhase) private var scenePhase

    enum CameraPhase {
        case idle
        case reticle
        case expanded
    }

    @State private var phase: CameraPhase = .idle
    @State private var framingRect = CGRect(x: 0.16, y: 0.24, width: 0.68, height: 0.46)
    @State private var aspect: CameraAspectRatio = .portrait34
    @State private var framingMode: FramingMode = .manual
    @State private var lockAspect = false
    @State private var squareLock = false
    @State private var previewLook: FilmLook = .honey
    @State private var viewAspect: CGFloat = 9.0 / 19.5
    @State private var viewSize: CGSize = .zero
    @State private var miniPreview: UIImage?
    @State private var lastThumbnail: UIImage?
    @State private var pickerItem: PhotosPickerItem?
    @State private var toast: String?
    @State private var toastTask: Task<Void, Never>?
    @State private var activeSheet: CameraSheet?
    @State private var shot: CapturedShot?
    @State private var shutterFlash = false
    @State private var cameraClosed = false

    // Analysis / reticle flow state.
    @State private var reticleCenter = CGPoint(x: 0.5, y: 0.41)
    @State private var dwellProgress: Double = 0
    @State private var reticleAligned = false
    @State private var sceneAnalysis: AISceneAnalysis?
    @State private var analysisNote: String?
    @State private var analysisUsedOffline = false
    @State private var analysisStage = "Finding your subject…"
    @State private var analysisTask: Task<Void, Never>?
    @State private var analysisRequestTask: Task<Void, Never>?
    @State private var reticleOffset: CGSize = .zero
    @State private var dragStartOffset: CGSize = .zero
    @State private var isDraggingPlus = false
    @State private var analysisDistance: CGFloat = .greatestFiniteMagnitude

    private enum CameraSheet: Identifiable {
        case settings
        case coach

        var id: String {
            switch self {
            case .settings: return "settings"
            case .coach: return "coach"
            }
        }
    }

    private struct MiniKey: Hashable {
        let frameID: Int
        let x: CGFloat
        let y: CGFloat
        let width: CGFloat
        let height: CGFloat
        let aspect: CGFloat
        let look: FilmLook
    }

    private struct AutoKey: Hashable {
        let mode: FramingMode
        let expanded: Bool
    }

    private let safeBounds = CGRect(x: 0.045, y: 0.17, width: 0.91, height: 0.47)
    private let reticleLockDistance: CGFloat = 24
    private let reticleDwellDuration: TimeInterval = 0.35

    var body: some View {
        GeometryReader { geo in
            let size = geo.size
            let topInset = geo.safeAreaInsets.top
            cameraContent(size: size, topInset: topInset)
                .ignoresSafeArea()
                .onAppear {
                    viewAspect = size.width / max(1, size.height)
                    viewSize = size
                }
                .onChange(of: size) { _, newSize in
                    viewAspect = newSize.width / max(1, newSize.height)
                    viewSize = newSize
                }
        }
        .sheet(item: $activeSheet) { sheet in
            sheetContent(sheet)
        }
        .fullScreenCover(item: $shot) { captured in
            EditorScreen(shot: captured)
                .environmentObject(settings)
        }
        .onAppear {
            camera.prepareForCamera()
        }
        .onDisappear {
            cancelAnalysis()
            camera.stop()
        }
        .onChange(of: scenePhase) { _, newPhase in
            switch newPhase {
            case .active:
                if camera.isAuthorized && !cameraClosed {
                    camera.prepareForCamera()
                }
            case .background:
                cancelAnalysis()
                camera.stop()
            default:
                break
            }
        }
        .onChange(of: pickerItem) { _, item in
            loadPickedPhoto(item)
        }
        .task(id: MiniKey(frameID: camera.frameID, x: framingRect.minX, y: framingRect.minY, width: framingRect.width, height: framingRect.height, aspect: viewAspect, look: previewLook)) {
            renderMiniPreview()
        }
        .task(id: AutoKey(mode: framingMode, expanded: phase == .expanded)) {
            await runAutoFraming()
        }
    }

    @ViewBuilder
    private func sheetContent(_ sheet: CameraSheet) -> some View {
        switch sheet {
        case .settings:
            SettingsSheet()
                .environmentObject(settings)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        case .coach:
            CoachPanel(
                image: camera.liveFrame,
                framingRect: framingRect,
                viewAspect: viewAspect,
                horizonLevel: camera.horizonLevel,
                onApply: { advice in
                    previewLook = advice.look
                    showToast("\(advice.look.name) applied to live preview")
                }
            )
            .environmentObject(settings)
            .presentationDetents([.large])
            .presentationDragIndicator(.visible)
        }
    }

    // MARK: - Main content

    @ViewBuilder
    private func cameraContent(size: CGSize, topInset: CGFloat) -> some View {
        ZStack {
            Color.black.ignoresSafeArea()

            if camera.isAuthorized {
                CameraPreview(session: camera.session)
                    .ignoresSafeArea()
            } else {
                LinearGradient(
                    colors: [Color(red: 0.12, green: 0.10, blue: 0.08), .black],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .ignoresSafeArea()
            }

            if settings.showGrid && camera.isAuthorized && phase == .expanded {
                GridLines()
                    .stroke(Color.white.opacity(0.26), lineWidth: 0.8)
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
            }

            // Soft scrims so the glass HUD stays readable over bright scenes.
            VStack(spacing: 0) {
                LinearGradient(colors: [Color.black.opacity(0.58), .clear], startPoint: .top, endPoint: .bottom)
                    .frame(height: 160)
                Spacer()
                LinearGradient(colors: [.clear, Color.black.opacity(0.74)], startPoint: .top, endPoint: .bottom)
                    .frame(height: 300)
            }
            .ignoresSafeArea()
            .allowsHitTesting(false)

            if camera.isAuthorized && !camera.permissionDenied {
                analysisLayers(size: size)
            }

            VStack(spacing: 0) {
                topHUD(topClearance: topHUDClearance(for: topInset))
                Spacer()
                bottomHUD
            }
            .padding(.horizontal, 16)

            if camera.permissionDenied {
                permissionCard
            }

            if camera.timerCountdown > 0 {
                Text("\(camera.timerCountdown)")
                    .font(.system(size: 96, weight: .black, design: .rounded))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color.black.opacity(0.28))
                    .transition(.scale.combined(with: .opacity))
            }

            if cameraClosed {
                closedCover
            }
        }
        .overlay {
            Color.white
                .opacity(shutterFlash ? 0.85 : 0)
                .ignoresSafeArea()
                .allowsHitTesting(false)
        }
        .overlay(alignment: .top) {
            if let toast {
                Text(toast)
                    .font(Theme.rounded(13, weight: .bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .glassCapsule()
                    .padding(.top, topHUDClearance(for: topInset) + 96)
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .allowsHitTesting(false)
            }
        }
        .animation(.spring(response: 0.3, dampingFraction: 0.84), value: toast)
    }

    // MARK: - Phase overlays

    @ViewBuilder
    private func analysisLayers(size: CGSize) -> some View {
        switch phase {
        case .idle:
            EmptyView()
        case .reticle:
            ReticleOverlay(
                targetCenter: reticleCenter,
                reticleOffset: reticleOffset,
                progress: dwellProgress,
                inside: reticleAligned,
                statusText: analysisStage,
                accent: Theme.yellow,
                onDragChanged: { translation in
                    updateReticleDrag(translation)
                },
                onDragEnded: { translation in
                    endReticleDrag(translation)
                },
                onDistanceChanged: { distance in
                    analysisDistance = distance
                }
            )
            .ignoresSafeArea()
        case .expanded:
            FramingOverlay(
                rect: $framingRect,
                viewSize: size,
                bounds: safeBounds,
                lockAspect: lockAspect,
                squareLock: squareLock,
                snapToCenter: settings.snapToCenter,
                showReticle: settings.showReticle,
                isInteractive: framingMode == .manual,
                accent: Theme.yellow
            )
            .ignoresSafeArea()

            miniPreviewCard
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                .padding(.trailing, 12)
                .padding(.bottom, 236)
        }
    }

    // MARK: - Top HUD

    private func topHUDClearance(for safeTop: CGFloat) -> CGFloat {
        let resolvedTop = safeTop > 0 ? safeTop : 44
        return resolvedTop + 18
    }

    private func topHUD(topClearance: CGFloat) -> some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                roundButton(symbol: "xmark", label: "Close camera", action: closeCamera)
                Spacer(minLength: 4)
                aspectSelector
                Spacer(minLength: 4)
                roundButton(symbol: "gearshape.fill", label: "Settings") {
                    activeSheet = .settings
                }
            }

            HStack(spacing: 8) {
                Button {
                    toggleRAW()
                } label: {
                    Text(camera.rawEnabled ? "RAW ON" : "RAW")
                        .font(Theme.rounded(11, weight: .heavy))
                        .foregroundStyle(camera.rawEnabled ? Color.black : Color.white.opacity(0.9))
                        .padding(.horizontal, 11)
                        .padding(.vertical, 8)
                        .background {
                            Capsule().fill(camera.rawEnabled ? Theme.yellow : Color.white.opacity(0.16))
                        }
                        .overlay {
                            Capsule().stroke(Color.white.opacity(0.16), lineWidth: 1)
                        }
                }
                .buttonStyle(.plain)
                .accessibilityLabel(camera.rawEnabled ? "RAW on" : "RAW off")

                iconChip(
                    symbol: camera.flashOn ? "bolt.fill" : "bolt.slash.fill",
                    active: camera.flashOn,
                    label: "Flash",
                    action: { camera.toggleFlash() }
                )
                iconChip(
                    symbol: "timer",
                    active: camera.timerOn,
                    label: "Timer",
                    action: { camera.toggleTimer() }
                )
                iconChip(
                    symbol: "grid",
                    active: settings.showGrid,
                    label: "Grid",
                    action: { settings.showGrid.toggle() }
                )

                Spacer(minLength: 4)

                HStack(spacing: 5) {
                    Circle()
                        .fill(Color.white.opacity(0.7))
                        .frame(width: 5, height: 5)
                    Text("\(camera.shutterText) · \(camera.isoText)")
                        .font(Theme.rounded(11, weight: .bold))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.65)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .glassCapsule()
            }
        }
        .padding(.top, topClearance)
    }

    private func roundButton(symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            action()
        } label: {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 40, height: 40)
                .glass(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    private func iconChip(symbol: String, active: Bool, label: String, action: @escaping () -> Void) -> some View {
        Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            action()
        } label: {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(active ? Color.black : Color.white)
                .frame(width: 36, height: 36)
                .background {
                    Circle().fill(active ? Theme.yellow : Color.white.opacity(0.16))
                }
                .overlay {
                    Circle().stroke(Color.white.opacity(0.16), lineWidth: 1)
                }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityAddTraits(active ? .isSelected : [])
    }

    private var aspectSelector: some View {
        HStack(spacing: 2) {
            ForEach(CameraAspectRatio.allCases) { option in
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                        aspect = option
                    }
                    showToast("Photo aspect: \(option.rawValue)")
                } label: {
                    Text(option.rawValue)
                        .font(Theme.rounded(11, weight: .heavy))
                        .foregroundStyle(aspect == option ? Color.black : Color.white.opacity(0.85))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 7)
                        .background {
                            if aspect == option {
                                Capsule().fill(Theme.yellow)
                            }
                        }
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Aspect ratio \(option.rawValue)")
                .accessibilityAddTraits(aspect == option ? .isSelected : [])
            }
        }
        .padding(3)
        .glassCapsule()
    }

    // MARK: - Mini preview card

    private var miniPreviewCard: some View {
        VStack(spacing: 0) {
            ZStack {
                if let mini = miniPreview {
                    Image(uiImage: mini)
                        .resizable()
                        .scaledToFill()
                } else if let live = camera.liveFrame {
                    Image(uiImage: live)
                        .resizable()
                        .scaledToFill()
                } else {
                    LinearGradient(
                        colors: [Theme.amber.opacity(0.5), Theme.studio],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                }
            }
            .frame(width: 88, height: 88)
            .clipped()

            VStack(spacing: 1) {
                Text("WHAT FRAMED SEES")
                    .font(Theme.sans(7, weight: .heavy))
                    .tracking(0.7)
                    .foregroundStyle(Theme.creamInk.opacity(0.72))
                Text(previewLook.name)
                    .font(Theme.rounded(10, weight: .bold))
                    .foregroundStyle(Theme.creamInk)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .frame(width: 88)
            .padding(.vertical, 6)
        }
        .padding(6)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.cream))
        .shadow(color: .black.opacity(0.45), radius: 12, y: 6)
        .rotationEffect(.degrees(1.8))
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    // MARK: - Bottom HUD

    @ViewBuilder
    private var bottomHUD: some View {
        switch phase {
        case .idle:
            idleHUD
        case .reticle:
            reticleHUD
        case .expanded:
            expandedHUD
        }
    }

    private var analysisSubtitle: String {
        if settings.offlineMode { return "Find your subject · on-device Vision" }
        if !settings.hasKey { return "Find your subject · Vision fallback" }
        return "Find your subject · Gemini + Vision"
    }

    private var idleHUD: some View {
        VStack(spacing: 12) {
            Button {
                startAnalysis()
            } label: {
                HStack(spacing: 9) {
                    Image(systemName: "viewfinder")
                        .font(.system(size: 15, weight: .bold))
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Analysis")
                            .font(Theme.rounded(15, weight: .heavy))
                        Text(analysisSubtitle)
                            .font(Theme.sans(10, weight: .semibold))
                            .opacity(0.72)
                    }
                    Spacer(minLength: 6)
                    Image(systemName: "arrow.up.right")
                        .font(.system(size: 11, weight: .black))
                }
                .foregroundStyle(.black)
                .padding(.horizontal, 18)
                .padding(.vertical, 11)
                .background(Capsule().fill(Theme.yellow))
                .shadow(color: Theme.yellow.opacity(0.35), radius: 12, y: 4)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Start Analysis")

            HStack(alignment: .center, spacing: 0) {
                galleryButton
                Spacer()
                shutterButton
                Spacer()
                coachButton
            }
            .padding(.horizontal, 12)
        }
        .padding(.bottom, 8)
    }

    private var reticleGuidance: String {
        if reticleAligned { return "Hold steady — locking…" }
        let w = max(1, viewSize.width)
        let h = max(1, viewSize.height)
        let plusX = w / 2 + reticleOffset.width
        let plusY = h / 2 + reticleOffset.height
        let dx = reticleCenter.x * w - plusX
        let dy = reticleCenter.y * h - plusY
        if abs(dx) > abs(dy) {
            return dx > 0 ? "Drag the + right" : "Drag the + left"
        }
        return dy > 0 ? "Drag the + down" : "Drag the + up"
    }

    private var reticleHUD: some View {
        VStack(spacing: 12) {
            HStack(spacing: 7) {
                Image(systemName: reticleAligned ? "scope" : "arrow.up.left.and.arrow.down.right")
                    .font(.system(size: 12, weight: .bold))
                Text(reticleGuidance)
                    .font(Theme.rounded(13, weight: .bold))
            }
            .foregroundStyle(reticleAligned ? Theme.yellow : Color.white)
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .glassCapsule()

            Text(analysisNote ?? "Drag the + crosshair into the target box. Hold still for a moment to lock and expand framing.")
                .font(Theme.sans(11, weight: .medium))
                .foregroundStyle(.white.opacity(0.72))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 26)

            Button {
                cancelAnalysis()
            } label: {
                Text("Cancel analysis")
                    .font(Theme.rounded(13, weight: .heavy))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 11)
                    .glassCapsule()
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Cancel analysis")
        }
        .padding(.bottom, 16)
    }

    private var expandedHUD: some View {
        VStack(spacing: 10) {
            HStack(spacing: 8) {
                chip(title: "Manual", active: framingMode == .manual) {
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                        framingMode = .manual
                    }
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                }
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    activeSheet = .coach
                } label: {
                    Text("Coach")
                        .font(Theme.rounded(11, weight: .heavy))
                        .foregroundStyle(Color.white.opacity(0.88))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background {
                            Capsule().fill(Color.white.opacity(0.16))
                        }
                        .overlay {
                            Capsule().stroke(Color.white.opacity(0.16), lineWidth: 1)
                        }
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Coach")
                chip(title: "AI", active: false) {
                    startAnalysis()
                }
                Spacer(minLength: 6)
                chip(title: "Lock", active: lockAspect && !squareLock) {
                    lockAspect.toggle()
                    if lockAspect { squareLock = false }
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                }
                chip(title: "1:1", active: squareLock) {
                    squareLock.toggle()
                    if squareLock { lockAspect = false }
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                }
            }
            .padding(.horizontal, 2)

            zoomSelector

            HStack(alignment: .center, spacing: 0) {
                galleryButton
                Spacer()
                shutterButton
                Spacer()
                coachButton
            }
            .padding(.horizontal, 12)
        }
        .padding(.bottom, 8)
    }

    private var modeToggle: some View {
        HStack(spacing: 2) {
            ForEach(FramingMode.allCases) { option in
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                        framingMode = option
                    }
                } label: {
                    HStack(spacing: 4) {
                        if option == .auto {
                            Image(systemName: "sparkles")
                                .font(.system(size: 9, weight: .bold))
                        }
                        Text(option.rawValue)
                            .font(Theme.rounded(11, weight: .heavy))
                    }
                    .foregroundStyle(framingMode == option ? Color.black : Color.white.opacity(0.85))
                    .padding(.horizontal, 11)
                    .padding(.vertical, 7)
                    .background {
                        if framingMode == option {
                            Capsule().fill(Theme.yellow)
                        }
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel(option.rawValue)
                .accessibilityAddTraits(framingMode == option ? .isSelected : [])
            }
        }
        .padding(3)
        .glassCapsule()
    }

    private func chip(title: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(Theme.rounded(11, weight: .heavy))
                .foregroundStyle(active ? Color.black : Color.white.opacity(0.88))
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background {
                    Capsule().fill(active ? Theme.yellow : Color.white.opacity(0.16))
                }
                .overlay {
                    Capsule().stroke(Color.white.opacity(0.16), lineWidth: 1)
                }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityAddTraits(active ? .isSelected : [])
    }

    private var hint: (text: String, symbol: String) {
        if !camera.horizonLevel {
            return ("Level horizon", "arrow.left.and.right")
        }
        if let tip = sceneAnalysis?.primaryTip,
           !tip.isEmpty,
           tip != "Framing looks balanced",
           tip != "Level horizon" {
            return (tip, "sparkles")
        }
        let dx = framingRect.midX - 0.5
        let dy = framingRect.midY - 0.42
        if abs(dx) > abs(dy), abs(dx) > 0.04 {
            return dx < 0 ? ("Step slightly left", "arrow.left") : ("Step slightly right", "arrow.right")
        }
        if abs(dy) > 0.04 {
            return dy < 0 ? ("Move your phone up", "arrow.up") : ("Move your phone down", "arrow.down")
        }
        return ("Framing looks balanced", "checkmark")
    }

    private var hintPill: some View {
        HStack(spacing: 6) {
            Image(systemName: hint.symbol)
                .font(.system(size: 11, weight: .black))
            Text(hint.text)
                .font(Theme.rounded(13, weight: .bold))
        }
        .foregroundStyle(hint.text == "Framing looks balanced" ? Theme.emerald : Theme.yellow)
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .glassCapsule()
        .animation(.spring(response: 0.3, dampingFraction: 0.82), value: hint.text)
        .accessibilityLabel(hint.text)
    }

    private var zoomSelector: some View {
        HStack(spacing: 2) {
            ForEach([0.5, 1.0, 2.0, 5.0], id: \.self) { level in
                let isActive = abs(camera.zoomLevel - level) < 0.05
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    camera.setZoom(level)
                } label: {
                    Text(level == 0.5 ? ".5x" : "\(Int(level))x")
                        .font(Theme.rounded(12, weight: .heavy))
                        .foregroundStyle(isActive ? Theme.yellow : Color.white.opacity(0.9))
                        .frame(width: 44, height: 32)
                        .background {
                            if isActive {
                                Capsule().fill(Color.white.opacity(0.14))
                            }
                        }
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Zoom \(level)x")
                .accessibilityAddTraits(isActive ? .isSelected : [])
            }
        }
        .padding(3)
        .glassCapsule()
    }

    private var galleryButton: some View {
        PhotosPicker(selection: $pickerItem, matching: .images) {
            ZStack {
                if let thumb = lastThumbnail ?? miniPreview {
                    Image(uiImage: thumb)
                        .resizable()
                        .scaledToFill()
                } else {
                    LinearGradient(
                        colors: [Theme.cream.opacity(0.35), Theme.studioElevated],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                    Image(systemName: "photo.on.rectangle.angled")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.85))
                }
            }
            .frame(width: 46, height: 46)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(Color.white.opacity(0.5), lineWidth: 1.5)
            }
            .shadow(color: .black.opacity(0.3), radius: 6, y: 2)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Pick a photo from your library")
    }

    private var shutterButton: some View {
        Button {
            takePhoto()
        } label: {
            ZStack {
                Circle()
                    .fill(Color.white.opacity(0.16))
                    .frame(width: 82, height: 82)
                    .overlay {
                        Circle().stroke(Color.white.opacity(0.9), lineWidth: 3)
                    }
                Circle()
                    .fill(Color.white)
                    .frame(width: 64, height: 64)
                    .scaleEffect(camera.isCapturing ? 0.86 : 1)
            }
            .shadow(color: .black.opacity(0.35), radius: 12, y: 4)
        }
        .buttonStyle(.plain)
        .disabled(camera.isCapturing || camera.permissionDenied)
        .opacity(camera.permissionDenied ? 0.4 : 1)
        .animation(.spring(response: 0.25, dampingFraction: 0.7), value: camera.isCapturing)
        .accessibilityLabel("Take photo")
    }

    private var coachButton: some View {
        Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            activeSheet = .coach
        } label: {
            VStack(spacing: 4) {
                Image(systemName: "sparkles")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(Theme.yellow)
                    .frame(width: 46, height: 46)
                    .glass(Circle())
                Text("Coach")
                    .font(Theme.rounded(10, weight: .bold))
                    .foregroundStyle(.white.opacity(0.85))
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Ask Gemini Shot Coach")
    }

    // MARK: - Permission card

    private var permissionCard: some View {
        VStack(spacing: 14) {
            Image(systemName: "camera.fill")
                .font(.system(size: 30, weight: .semibold))
                .foregroundStyle(Theme.yellow)
            Text("Camera access is off")
                .font(Theme.serif(20, weight: .bold))
                .foregroundStyle(Theme.creamInk)
            Text("Enable the camera in Settings to frame your shot.")
                .font(Theme.sans(14, weight: .medium))
                .foregroundStyle(Theme.creamInk.opacity(0.72))
                .multilineTextAlignment(.center)
            Button {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(url)
                }
            } label: {
                Text("Open Settings")
                    .font(Theme.rounded(15, weight: .bold))
                    .foregroundStyle(.black)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 10)
                    .background(Capsule().fill(Theme.yellow))
            }
            .buttonStyle(.plain)
        }
        .padding(24)
        .frame(maxWidth: 300)
        .background(RoundedRectangle(cornerRadius: 28, style: .continuous).fill(Theme.cream))
        .shadow(color: .black.opacity(0.4), radius: 18, y: 8)
        .padding(.horizontal, 30)
    }

    // MARK: - Quick close cover

    private var closedCover: some View {
        ZStack {
            Theme.studio.ignoresSafeArea()
            RadialGradient(
                colors: [Theme.amber.opacity(0.20), .clear],
                center: .top,
                startRadius: 10,
                endRadius: 520
            )
            .ignoresSafeArea()

            VStack(spacing: 18) {
                Spacer()
                VStack(alignment: .leading, spacing: 14) {
                    Text("Framed")
                        .font(Theme.serif(40, weight: .bold))
                        .foregroundStyle(Theme.creamInk)
                    Text("What you see.\nWhat Framed sees.")
                        .font(Theme.serif(24, weight: .semibold))
                        .foregroundStyle(Theme.creamInk.opacity(0.8))
                    Text("The camera is paused. Open it again to frame your next shot.")
                        .font(Theme.sans(14, weight: .medium))
                        .foregroundStyle(Theme.creamInk.opacity(0.65))
                        .fixedSize(horizontal: false, vertical: true)

                    HStack(spacing: 10) {
                        Button {
                            withAnimation(.spring(response: 0.34, dampingFraction: 0.85)) {
                                cameraClosed = false
                            }
                            camera.prepareForCamera()
                        } label: {
                            HStack(spacing: 7) {
                                Image(systemName: "camera.fill")
                                    .font(.system(size: 13, weight: .bold))
                                Text("Open camera")
                                    .font(Theme.rounded(15, weight: .heavy))
                            }
                            .foregroundStyle(.black)
                            .padding(.horizontal, 22)
                            .padding(.vertical, 13)
                            .background(Capsule().fill(Theme.yellow))
                        }
                        .buttonStyle(.plain)

                        Button {
                            activeSheet = .settings
                        } label: {
                            Text("Settings")
                                .font(Theme.rounded(14, weight: .bold))
                                .foregroundStyle(Theme.creamInk)
                                .padding(.horizontal, 18)
                                .padding(.vertical, 13)
                                .background(Capsule().stroke(Theme.creamInk.opacity(0.3), lineWidth: 1.2))
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.top, 4)
                }
                .padding(24)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 32, style: .continuous).fill(Theme.cream))
                .shadow(color: .black.opacity(0.45), radius: 24, y: 12)
                .padding(.horizontal, 22)
                Spacer()
                Text("Free forever · No subscriptions · No limits")
                    .font(Theme.sans(12, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.5))
                    .padding(.bottom, 20)
            }
        }
        .transition(.opacity)
    }

    // MARK: - Analysis flow (reticle -> dwell lock -> expand)

    private func startAnalysis() {
        guard camera.isAuthorized, !camera.permissionDenied else {
            showToast("Camera access is needed for Analysis")
            return
        }
        analysisTask?.cancel()
        analysisTask = nil
        analysisRequestTask?.cancel()
        analysisRequestTask = nil
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()

        withAnimation(.spring(response: 0.32, dampingFraction: 0.82)) {
            phase = .reticle
            resetReticleInteraction()
            sceneAnalysis = nil
            analysisNote = nil
            analysisUsedOffline = false
            analysisStage = "Finding your subject…"
            reticleCenter = CGPoint(x: 0.5, y: 0.41)
        }

        let config = AIConfig(settings: settings)
        let aspectSnapshot = viewAspect
        let horizonSnapshot = camera.horizonLevel
        let initialFrame = camera.liveFrame

        if let frame = initialFrame {
            updateReticleTarget(from: frame)
            let seed = "reticle-\(camera.frameID)"
            analysisRequestTask = Task {
                let outcome = await AIService.analyzeScene(
                    image: frame,
                    config: config,
                    horizonLevel: horizonSnapshot,
                    imageAspect: aspectSnapshot,
                    cacheKey: seed
                )
                await MainActor.run {
                    guard phase == .reticle || phase == .expanded else { return }
                    sceneAnalysis = outcome.value
                    analysisUsedOffline = outcome.usedOffline
                    analysisNote = outcome.note
                    previewLook = outcome.value.recipe.filmLook
                    analysisStage = outcome.value.primaryTip
                    let center = outcome.value.smartCrop.cgRect
                    withAnimation(.spring(response: 0.45, dampingFraction: 0.84)) {
                        reticleCenter = clampedReticleCenter(CGPoint(x: center.midX, y: center.midY))
                    }
                }
            }
        } else {
            analysisStage = "Look for your subject"
        }

        let immediateSnap = settings.immediateAnalysisSnap
        analysisTask = Task { @MainActor in
            var dwellStart: Date?
            var lastVisionUpdate = Date.distantPast
            while !Task.isCancelled {
                guard phase == .reticle else { break }
                let now = Date()
                if sceneAnalysis == nil, now.timeIntervalSince(lastVisionUpdate) > 0.55 {
                    lastVisionUpdate = now
                    if let frame = camera.liveFrame {
                        updateReticleTarget(from: frame)
                    }
                }
                let hasViewSize = viewSize.width > 1 && viewSize.height > 1
                let inside = hasViewSize && analysisDistance <= reticleLockDistance
                if inside != reticleAligned {
                    reticleAligned = inside
                    if inside {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    }
                }
                if inside {
                    if dwellStart == nil {
                        dwellStart = now
                    }
                    let elapsed = now.timeIntervalSince(dwellStart ?? now)
                    let requiredDwell = immediateSnap ? 0 : reticleDwellDuration
                    dwellProgress = requiredDwell <= 0 ? 1 : min(1, elapsed / requiredDwell)
                    if requiredDwell <= 0 || elapsed >= requiredDwell {
                        lockAnalysis()
                        return
                    }
                } else {
                    dwellStart = nil
                    if dwellProgress != 0 {
                        dwellProgress = 0
                    }
                }
                try? await Task.sleep(for: .milliseconds(60))
            }
        }
    }

    private func updateReticleTarget(from frame: UIImage) {
        var target: CGPoint?
        if let subject = VisionFraming.suggestedRect(for: frame, aspectLock: false) {
            target = CGPoint(x: subject.midX, y: subject.midY)
        } else {
            let signals = LocalVision.signals(for: frame)
            if let salient = signals.saliency.first {
                target = CGPoint(x: salient.midX, y: salient.midY)
            } else if let face = signals.faces.first {
                target = CGPoint(x: face.midX, y: face.midY)
            }
        }
        guard let target else { return }
        let clamped = clampedReticleCenter(target)
        withAnimation(.spring(response: 0.5, dampingFraction: 0.85)) {
            reticleCenter = clamped
        }
    }

    private func clampedReticleCenter(_ point: CGPoint) -> CGPoint {
        CGPoint(
            x: min(max(point.x, 0.2), 0.8),
            y: min(max(point.y, 0.26), 0.66)
        )
    }

    private func updateReticleDrag(_ translation: CGSize) {
        if !isDraggingPlus {
            isDraggingPlus = true
            dragStartOffset = reticleOffset
        }
        let proposed = CGSize(
            width: dragStartOffset.width + translation.width,
            height: dragStartOffset.height + translation.height
        )
        reticleOffset = clampedReticleOffset(proposed)
    }

    private func endReticleDrag(_ translation: CGSize) {
        let proposed = CGSize(
            width: dragStartOffset.width + translation.width,
            height: dragStartOffset.height + translation.height
        )
        reticleOffset = clampedReticleOffset(proposed)
        dragStartOffset = reticleOffset
        isDraggingPlus = false
    }

    private func clampedReticleOffset(_ offset: CGSize) -> CGSize {
        let w = max(1, viewSize.width)
        let h = max(1, viewSize.height)
        let maxX = max(0, w * 0.42)
        let maxY = max(0, h * 0.34)
        return CGSize(
            width: min(max(offset.width, -maxX), maxX),
            height: min(max(offset.height, -maxY), maxY)
        )
    }

    private func resetReticleInteraction() {
        reticleOffset = .zero
        dragStartOffset = .zero
        isDraggingPlus = false
        analysisDistance = .greatestFiniteMagnitude
        dwellProgress = 0
        reticleAligned = false
    }

    private func lockAnalysis() {
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        analysisTask?.cancel()
        analysisTask = nil
        analysisRequestTask?.cancel()
        analysisRequestTask = nil

        if let analysis = sceneAnalysis {
            aspect = analysis.cameraAspect
            previewLook = analysis.recipe.filmLook
        }
        let target = expandedFramingRect()
        withAnimation(.spring(response: 0.55, dampingFraction: 0.82)) {
            framingRect = target
            phase = .expanded
            dwellProgress = 1
            reticleOffset = .zero
        }
        if let analysis = sceneAnalysis {
            let zoom = OfflineAI.snapZoom(analysis.zoom)
            if abs(zoom - Double(camera.zoomLevel)) > 0.05 {
                camera.setZoom(CGFloat(zoom))
            }
        }
        showToast(analysisUsedOffline ? "Locked · on-device analysis" : "Locked · Gemini analysis")
    }

    private func expandedFramingRect() -> CGRect {
        if let crop = sceneAnalysis?.smartCrop.cgRect, crop.width > 0.12, crop.height > 0.12 {
            let w = min(max(0.24, crop.width), safeBounds.width)
            let h = min(max(0.22, crop.height), safeBounds.height)
            let x = min(max(safeBounds.minX, crop.midX - w / 2), safeBounds.maxX - w)
            let y = min(max(safeBounds.minY, crop.midY - h / 2), safeBounds.maxY - h)
            return CGRect(x: x, y: y, width: w, height: h)
        }
        let w: CGFloat = 0.66
        let h: CGFloat = 0.46
        return CGRect(x: 0.5 - w / 2, y: 0.5 - h / 2, width: w, height: h)
    }

    private func cancelAnalysis() {
        analysisTask?.cancel()
        analysisTask = nil
        analysisRequestTask?.cancel()
        analysisRequestTask = nil
        withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
            resetReticleInteraction()
            reticleCenter = CGPoint(x: 0.5, y: 0.41)
            if phase == .reticle {
                phase = .idle
            }
        }
    }

    // MARK: - Actions

    private func closeCamera() {
        cancelAnalysis()
        withAnimation(.easeInOut(duration: 0.25)) {
            cameraClosed = true
        }
        camera.stop()
    }

    private func toggleRAW() {
        guard camera.rawAvailable else {
            showToast("RAW is not available on this camera")
            return
        }
        camera.setRaw(!camera.rawEnabled)
    }

    private func takePhoto() {
        guard !camera.isCapturing else { return }
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        withAnimation(.easeOut(duration: 0.10)) {
            shutterFlash = true
        }
        camera.capturePhoto(framingRect: framingRect, viewAspect: viewAspect, aspect: aspect) { captured in
            withAnimation(.easeOut(duration: 0.26)) {
                shutterFlash = false
            }
            guard let captured else {
                showToast("Capture failed. Try again.")
                return
            }
            lastThumbnail = captured.fullImage
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            shot = captured
        }
    }

    private func loadPickedPhoto(_ item: PhotosPickerItem?) {
        guard let item else { return }
        Task {
            guard let data = try? await item.loadTransferable(type: Data.self),
                  let image = UIImage(data: data) else {
                await MainActor.run {
                    showToast("Could not open that photo.")
                    pickerItem = nil
                }
                return
            }
            await MainActor.run {
                let fixed = image.normalizedUp()
                lastThumbnail = fixed
                shot = CapturedShot(
                    fullImage: fixed,
                    framedImage: fixed,
                    framingRect: CGRect(x: 0, y: 0, width: 1, height: 1),
                    viewAspect: fixed.size.width / max(1, fixed.size.height),
                    aspect: .portrait34,
                    captureDate: Date()
                )
                pickerItem = nil
            }
        }
    }

    private func renderMiniPreview() {
        guard let frame = camera.liveFrame else { return }
        guard let cropped = frame.cropFramed(rect: framingRect, viewAspect: viewAspect) else { return }
        miniPreview = FilmRenderer.shared.thumbnail(image: cropped, look: previewLook, maxDimension: 220)
    }

    private func runAutoFraming() async {
        guard framingMode == .auto, phase == .expanded else { return }
        while !Task.isCancelled {
            if phase != .expanded || framingMode != .auto || camera.permissionDenied || cameraClosed { return }
            if let frame = camera.liveFrame,
               let suggested = VisionFraming.suggestedRect(for: frame, aspectLock: squareLock) {
                let width = min(safeBounds.width, max(0.2, suggested.width))
                let height = min(safeBounds.height, max(0.2, suggested.height))
                let x = min(max(safeBounds.minX, suggested.midX - width / 2), safeBounds.maxX - width)
                let y = min(max(safeBounds.minY, suggested.midY - height / 2), safeBounds.maxY - height)
                withAnimation(.spring(response: 0.45, dampingFraction: 0.82)) {
                    framingRect = CGRect(x: x, y: y, width: width, height: height)
                }
            }
            try? await Task.sleep(for: .seconds(1.1))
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
