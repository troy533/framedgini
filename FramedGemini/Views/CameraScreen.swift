import SwiftUI
import PhotosPicker
import UIKit

/// Main camera screen.
struct CameraScreen: View {
    @EnvironmentObject private var settings: SettingsStore
    @EnvironmentObject private var camera: CameraController
    @Environment(\.scenePhase) private var scenePhase

    enum CameraPhase {
        case idle
        case target
        case ready
    }

    @State private var phase: CameraPhase = .idle
    @State private var viewAspect: CGFloat = 9.0 / 19.5
    @State private var targetRect = CGRect(x: 0.40, y: 0.43, width: 0.20, height: 0.12)
    @State private var targetReady = false
    @State private var sceneAnalysis: AISceneAnalysis?
    @State private var analysisStage = "Scanning scene…"
    @State private var analysisRequestTask: Task<Void, Never>?
    @State private var analysisSessionID = UUID()
    @State private var framingRect = CGRect(x: 0.16, y: 0.24, width: 0.68, height: 0.46)
    @State private var lockedTargetCenter = CGPoint(x: 0.5, y: 0.48)
    @State private var lockedTargetRect = CGRect(x: 0.40, y: 0.43, width: 0.20, height: 0.12)
    @State private var pendingCapture: Task<Void, Never>?
    @State private var zoomSettled = false
    @State private var stripZoom: CGFloat = 1
    @State private var aspect: CameraAspectRatio = .portrait34
    @State private var shot: CapturedShot?
    @State private var toast: String?
    @State private var toastTask: Task<Void, Never>?
    @State private var showSettings = false
    @State private var showCoach = false
    @State private var pickerItem: PhotosPickerItem?
    @State private var importedShot: CapturedShot?

    private let zoomPresets: [CGFloat] = [0.5, 1.0, 2.0, 4.0, 8.0]

    var body: some View {
        GeometryReader { geo in
            let size = geo.size
            let topInset = geo.safeAreaInsets.top
            cameraContent(size: size, topInset: topInset)
                .ignoresSafeArea()
                .onAppear {
                    viewAspect = size.width / max(1, size.height)
                }
                .onChange(of: size) { _, newSize in
                    viewAspect = newSize.width / max(1, newSize.height)
                }
        }
        .fullScreenCover(item: $shot, onDismiss: {
            resetToIdle()
        }) { captured in
            EditorScreen(shot: captured)
                .environmentObject(settings)
        }
        .fullScreenCover(item: $importedShot) { captured in
            EditorScreen(shot: captured)
                .environmentObject(settings)
        }
        .sheet(isPresented: $showSettings) {
            SettingsSheet()
                .environmentObject(settings)
        }
        .sheet(isPresented: $showCoach) {
            CoachPanel(
                image: camera.liveFrame ?? UIImage(),
                framingRect: framingRect,
                viewAspect: viewAspect,
                horizonLevel: camera.horizonLevel,
                onApply: { _ in showCoach = false }
            )
            .environmentObject(settings)
            .presentationDetents([.medium])
        }
        .onChange(of: pickerItem) { _, newItem in
            guard let newItem else { return }
            Task {
                if let data = try? await newItem.loadTransferable(type: Data.self),
                   let image = UIImage(data: data) {
                    await MainActor.run {
                        let fixed = image.normalizedUp()
                        importedShot = CapturedShot(
                            fullImage: fixed,
                            framedImage: fixed,
                            framingRect: CGRect(x: 0, y: 0, width: 1, height: 1),
                            viewAspect: fixed.size.width / max(1, fixed.size.height),
                            aspect: .portrait34,
                            captureDate: Date()
                        )
                    }
                }
            }
        }
        .onAppear {
            camera.prepareForCamera()
        }
        .onDisappear {
            cancelScan()
            camera.stop()
        }
        .onChange(of: scenePhase) { _, newPhase in
            switch newPhase {
            case .active:
                if camera.isAuthorized {
                    camera.prepareForCamera()
                }
            case .background:
                cancelScan()
                camera.stop()
            default:
                break
            }
        }
        .onChange(of: aimIsAligned) { _, aligned in
            if aligned {
                UIImpactFeedbackGenerator(style: .rigid).impactOccurred()
            }
        }
    }

    @ViewBuilder
    private func cameraContent(size: CGSize, topInset: CGFloat) -> some View {
        ZStack {
            Color.black.ignoresSafeArea()

            if camera.isAuthorized && !camera.permissionDenied && shot == nil {
                CameraPreview(session: camera.session, onLayerReady: { layer in
                    camera.attachPreviewLayer(layer)
                })
                    .ignoresSafeArea()
            } else {
                LinearGradient(
                    colors: [Color(red: 0.12, green: 0.10, blue: 0.08), .black],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .ignoresSafeArea()
            }

            if camera.isAuthorized && !camera.permissionDenied {
                cameraHUD(topInset: topInset)
                phaseLayers(size: size, topInset: topInset)
            }

            if camera.permissionDenied {
                permissionCard
            }

            if camera.timerCountdown > 0 {
                Text("\(camera.timerCountdown)")
                    .font(.system(size: 96, weight: .black, design: .rounded))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color.black.opacity(0.28))
                    .allowsHitTesting(false)
            }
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

    private func topHUDClearance(for safeTop: CGFloat) -> CGFloat {
        let resolvedTop = safeTop > 0 ? safeTop : 44
        return resolvedTop + 18
    }

    @ViewBuilder
    private func phaseLayers(size: CGSize, topInset: CGFloat) -> some View {
        if shot != nil {
            EmptyView()
        } else {
            switch phase {
            case .idle:
                idleLayer
            case .target:
                targetLayer(topInset: topInset)
            case .ready:
                readyLayer
            }
        }
    }

    private var idleLayer: some View {
        ZStack {
            GridLines()
                .stroke(Color.white.opacity(0.16), lineWidth: 0.8)
                .ignoresSafeArea()
                .allowsHitTesting(false)

            CenterAimReticle(inside: false, accent: Theme.yellow)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                .ignoresSafeArea()
                .allowsHitTesting(false)

            Button {
                startScan()
            } label: {
                Color.clear
                    .frame(width: 104, height: 104)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Scan scene")
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
            .ignoresSafeArea()
        }
    }

    private func targetLayer(topInset: CGFloat) -> some View {
        ZStack {
            GridLines()
                .stroke(Color.white.opacity(0.16), lineWidth: 0.8)
                .ignoresSafeArea()
                .allowsHitTesting(false)

            CenterAimReticle(inside: false, accent: Theme.yellow)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                .ignoresSafeArea()
                .allowsHitTesting(false)

            TargetBoxOverlay(
                rect: $targetRect,
                aligned: isCenterAligned,
                accent: Theme.yellow,
                onRelease: handleTargetRelease
            )
            .ignoresSafeArea()
        }
    }

    private var readyLayer: some View {
        ZStack {
            // Zoom/alignment state: show only the "+" reticle and alignment ring.
            // The yellow sizing rectangle is cleared here so it cannot stay stuck
            // as a giant center-screen box covering the reticle.
            ZStack {
                AlignmentRing(progress: aimProgress, aligned: aimIsAligned, accent: Theme.emerald)
                if aimIsAligned {
                    Circle()
                        .stroke(Theme.emerald.opacity(0.85), lineWidth: 2.5)
                        .frame(width: 94, height: 94)
                        .transition(.scale(scale: 1.3).combined(with: .opacity))
                }
                CenterAimReticle(inside: aimIsAligned, accent: aimIsAligned ? Theme.emerald : Theme.yellow)
            }
            .animation(.spring(response: 0.3, dampingFraction: 0.78), value: aimIsAligned)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
            .ignoresSafeArea()
            .allowsHitTesting(false)
        }
    }

    private func cameraHUD(topInset: CGFloat) -> some View {
        let effectiveZoom: CGFloat = phase == .ready ? stripZoom : camera.zoomLevel
        let nearPreset = zoomPresets.contains { abs(effectiveZoom - $0) < 0.25 }

        return VStack(spacing: 0) {
            HStack(spacing: 10) {
                if phase == .ready {
                    Button {
                        camera.toggleTimer()
                    } label: {
                        Image(systemName: "timer")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(camera.timerOn ? Theme.yellow : .white)
                            .frame(width: 40, height: 40)
                            .glass(Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Timer")

                    Button {
                        showCoach = true
                    } label: {
                        Image(systemName: "person.crop.circle")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 40, height: 40)
                            .glass(Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Coach")
                } else {
                    Menu {
                        ForEach(CameraAspectRatio.allCases) { ratio in
                            Button {
                                aspect = ratio
                            } label: {
                                Text(ratio.rawValue)
                            }
                        }
                    } label: {
                        Text(aspect.rawValue)
                            .font(Theme.rounded(13, weight: .heavy))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 9)
                            .glassCapsule()
                    }

                    Button {
                        camera.toggleFlash()
                    } label: {
                        Image(systemName: camera.flashOn ? "bolt.fill" : "bolt.slash")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(camera.flashOn ? Theme.yellow : .white)
                            .frame(width: 40, height: 40)
                            .glass(Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Flash")

                    Button {
                        camera.toggleTimer()
                    } label: {
                        Image(systemName: "timer")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(camera.timerOn ? Theme.yellow : .white)
                            .frame(width: 40, height: 40)
                            .glass(Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Timer")

                    Spacer(minLength: 4)

                    Menu {
                        Button("Settings") { showSettings = true }
                    } label: {
                        Image(systemName: "ellipsis")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 40, height: 40)
                            .glass(Circle())
                    }
                    .accessibilityLabel("More")
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, topInset + 8)

            Spacer()

            HStack(spacing: 8) {
                ForEach(zoomPresets, id: \.self) { value in
                    Button {
                        guard phase != .ready else { return }
                        camera.setZoom(value)
                    } label: {
                        Text(zoomLabel(value))
                            .font(Theme.rounded(12, weight: .heavy))
                            .foregroundStyle(abs(effectiveZoom - value) < 0.25 ? Color.black : Color.white)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 7)
                            .background {
                                if abs(effectiveZoom - value) < 0.25 {
                                    Capsule().fill(Theme.yellow)
                                } else {
                                    Capsule().fill(Color.white.opacity(0.12))
                                }
                            }
                    }
                    .buttonStyle(.plain)
                    .disabled(phase == .ready)
                }

                if !nearPreset {
                    Text(zoomLabel(effectiveZoom))
                        .font(Theme.rounded(12, weight: .heavy))
                        .foregroundStyle(.black)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .background(Capsule().fill(Theme.yellow))
                        .contentTransition(.numericText())
                        .accessibilityLabel("Zoom \(zoomLabel(effectiveZoom))")
                }

                Spacer(minLength: 8)

                Button {
                    camera.switchCamera()
                } label: {
                    Image(systemName: "camera.rotate")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 40, height: 40)
                        .glass(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Switch camera")
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 8)

            Text(hintText)
                .font(Theme.rounded(13, weight: .bold))
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .glassCapsule()
                .padding(.bottom, 8)
                .allowsHitTesting(false)
                .contentTransition(.opacity)
                .animation(.easeOut(duration: 0.2), value: hintText)

            HStack(spacing: 18) {
                PhotosPicker(selection: $pickerItem, matching: .images) {
                    Image(systemName: "photo.on.rectangle")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 52, height: 52)
                        .glass(Circle())
                }
                .accessibilityLabel("Open gallery")

                Spacer()

                Button {
                    handleShutter()
                } label: {
                    ZStack {
                        Circle()
                            .fill(Color.white.opacity(0.16))
                            .frame(width: 82, height: 82)
                            .overlay(Circle().stroke(phase == .ready ? Theme.emerald : Theme.yellow, lineWidth: 3))
                        Circle()
                            .fill(Color.white)
                            .frame(width: 64, height: 64)
                            .scaleEffect(camera.isCapturing ? 0.86 : 1)
                            .opacity(phase == .target && !targetReady ? 0.55 : 1)
                    }
                    .shadow(color: .black.opacity(0.35), radius: 12, y: 4)
                }
                .buttonStyle(.plain)
                .disabled(phase == .target && !targetReady)
                .accessibilityLabel(shutterLabel)

                Spacer()

                Button {
                    handleBottomRight()
                } label: {
                    bottomRightIcon
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(bottomRightTint)
                        .frame(width: 52, height: 52)
                        .glass(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(bottomRightLabel)
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 22)
        }
        .allowsHitTesting(true)
    }

    private var shutterLabel: String {
        switch phase {
        case .idle: return "Scan scene"
        case .target: return "Lock frame and take photo"
        case .ready: return "Take photo"
        }
    }

    private var bottomRightIcon: Image {
        switch phase {
        case .idle:
            return Image(systemName: "sparkles")
        case .target:
            return Image(systemName: "xmark")
        case .ready:
            return Image(systemName: zoomSettled ? "arrow.counterclockwise" : "xmark")
        }
    }

    private var bottomRightTint: Color {
        phase == .idle ? Theme.yellow : Color.white
    }

    private var bottomRightLabel: String {
        switch phase {
        case .idle: return "AI scan"
        case .target: return "Cancel framing"
        case .ready: return zoomSettled ? "Reset and retry" : "Cancel lock"
        }
    }

    private func handleBottomRight() {
        switch phase {
        case .idle:
            startScan()
        case .target:
            cancelScan()
        case .ready:
            if zoomSettled {
                retryLock()
            } else {
                cancelScan()
            }
        }
    }

    private func handleShutter() {
        switch phase {
        case .idle:
            startScan()
        case .target:
            lockOnSubject()
        case .ready:
            captureNow()
        }
    }

    private func zoomLabel(_ value: CGFloat) -> String {
        if value <= 0.55 { return ".5x" }
        let rounded = (value * 10).rounded() / 10
        if abs(rounded - rounded.rounded()) < 0.01 {
            return "\(Int(rounded.rounded()))x"
        }
        return String(format: "%.1fx", Double(rounded))
    }

    private var isCenterAligned: Bool {
        targetRect.insetBy(dx: -0.02, dy: -0.02).contains(CGPoint(x: 0.5, y: 0.5))
    }

    /// Anchor used for the aiming guidance: the live yellow box while sizing,
    /// and the user-sized box center captured at lock time while locked.
    private var aimTargetCenter: CGPoint {
        phase == .ready ? lockedTargetCenter : CGPoint(x: targetRect.midX, y: targetRect.midY)
    }

    private var aimZoom: CGFloat {
        phase == .ready ? max(1, stripZoom) : 1
    }

    private var aimIsAligned: Bool {
        guard phase != .idle else { return false }
        if phase == .target && !targetReady { return false }
        return AimGuidanceState.isAligned(target: aimTargetCenter, zoom: aimZoom, viewAspect: viewAspect)
    }

    /// Alignment progress for the reticle ring while locked.
    private var aimProgress: CGFloat {
        guard phase == .ready else { return 0 }
        return AimGuidanceState.closeness(target: aimTargetCenter, zoom: aimZoom, viewAspect: viewAspect)
    }

    private var aimDirection: AimDirection? {
        guard phase != .idle else { return nil }
        if phase == .target && !targetReady { return nil }
        return AimGuidanceState.direction(target: aimTargetCenter, zoom: aimZoom, viewAspect: viewAspect)
    }

    /// Bottom dock hint. It shows the aiming cue and the ready state, but a shot
    /// only happens when the user taps the shutter.
    private var hintText: String {
        switch phase {
        case .idle:
            return "Tap + to scan a new scene"
        case .target:
            return "Size the frame. It locks when you let go."
        case .ready:
            if aimIsAligned { return "Aligned. Hold steady." }
            return "Align the + with the frame."
        }
    }

    private func startScan() {
        guard camera.isAuthorized, !camera.permissionDenied else {
            showToast("Camera access is needed to scan")
            return
        }
        analysisRequestTask?.cancel()
        analysisRequestTask = nil
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        let sessionID = UUID()
        analysisSessionID = sessionID

        withAnimation(.spring(response: 0.3, dampingFraction: 0.84)) {
            phase = .target
            targetReady = false
            sceneAnalysis = nil
            analysisStage = "Scanning scene…"
            targetRect = CGRect(x: 0.40, y: 0.43, width: 0.20, height: 0.12)
        }

        let config = AIConfig(settings: settings)
        let aspectSnapshot = viewAspect
        let horizonSnapshot = camera.horizonLevel
        let initialFrame = camera.liveFrame

        analysisRequestTask = Task {
            var frame = initialFrame
            var waits = 0
            while frame == nil, waits < 80, !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(100))
                frame = await MainActor.run { camera.liveFrame }
                waits += 1
            }
            guard let frame, !Task.isCancelled else { return }
            let seed = await MainActor.run { "scan-\(camera.frameID)" }
            let outcome = await AIService.analyzeScene(
                image: frame,
                config: config,
                horizonLevel: horizonSnapshot,
                imageAspect: aspectSnapshot,
                cacheKey: seed
            )
            guard !Task.isCancelled else { return }
            await MainActor.run {
                guard analysisSessionID == sessionID, phase == .target else { return }
                sceneAnalysis = outcome.value
                analysisStage = outcome.value.primaryTip
                let box = detectedTargetRect(from: outcome.value.smartCrop.cgRect)
                withAnimation(.spring(response: 0.42, dampingFraction: 0.84)) {
                    targetRect = box
                    targetReady = true
                }
            }
        }
    }

    private func detectedTargetRect(from crop: CGRect) -> CGRect {
        // Compact, subject-sized box: keep the detected crop tight and never
        // let it grow into a tall near-full-screen frame. A tight box also gives
        // the punch-in zoom the right range (for example 7.8x, not 2.3x).
        let bounds = CGRect(x: 0.06, y: 0.16, width: 0.88, height: 0.66)
        let clamped = crop.intersection(bounds)
        let isNull = clamped.isNull
        var w = isNull ? 0.20 : clamped.width
        var h = isNull ? 0.12 : clamped.height
        let maxW: CGFloat = 0.30
        let maxH: CGFloat = 0.12
        if w > maxW || h > maxH {
            let scale = min(maxW / max(w, 0.001), maxH / max(h, 0.001))
            w *= scale
            h *= scale
        }
        w = min(max(w, 0.16), maxW)
        h = min(max(h, 0.11), maxH)
        let cx = isNull ? 0.5 : clamped.midX
        let cy = isNull ? 0.48 : clamped.midY
        let x = min(max(cx - w / 2, 0.03), 0.97 - w)
        let y = min(max(cy - h / 2, 0.16), 0.84 - h)
        return CGRect(x: x, y: y, width: w, height: h)
    }

    private func handleTargetRelease() {
        guard phase == .target, targetReady else {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            return
        }
        lockOnSubject()
    }

    private func punchInZoom(for rect: CGRect) -> CGFloat {
        let tightest = min(rect.width, rect.height)
        return min(CGFloat(10), max(CGFloat(1), CGFloat(0.94) / max(CGFloat(0.1), tightest)))
    }

    /// Releases the yellow frame: the HUD collapses, the camera punches in on the boxed
    /// subject, the zoom strip shifts to the locked zoom, and the bottom-right control
    /// becomes the reset/retry icon. It NEVER takes a photo or opens the editor by itself.
    /// The photo is taken only when the user taps the shutter in the locked view.
    private func lockOnSubject() {
        guard phase == .target, targetReady else { return }
        guard pendingCapture == nil, !camera.isCapturing else { return }
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        analysisRequestTask?.cancel()
        analysisRequestTask = nil

        // The camera itself zooms in, so the captured frame is the locked view.
        framingRect = CGRect(x: 0, y: 0, width: 1, height: 1)
        let lockedCenter = CGPoint(x: targetRect.midX, y: targetRect.midY)
        lockedTargetCenter = lockedCenter
        // Anchor the fixed target box coordinates at lock time; never re-project later.
        lockedTargetRect = targetRect
        // Anchor focus and exposure to the user-sized box, not to background contrast.
        camera.focusAndExpose(at: lockedCenter)
        let targetZoom = punchInZoom(for: targetRect)

        withAnimation(.spring(response: 0.4, dampingFraction: 0.84)) {
            phase = .ready
            zoomSettled = false
            stripZoom = 1
        }
        camera.setZoom(targetZoom)

        pendingCapture = Task {
            let steps = 14
            for step in 1...steps {
                if Task.isCancelled { return }
                let t = CGFloat(step) / CGFloat(steps)
                let eased = t * t * (3 - 2 * t)
                let value = 1 + (targetZoom - 1) * eased
                await MainActor.run {
                    stripZoom = value
                }
                try? await Task.sleep(for: .milliseconds(45))
            }
            guard !Task.isCancelled else { return }
            await MainActor.run {
                guard phase == .ready else { return }
                stripZoom = targetZoom
                withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                    zoomSettled = true
                }
            }

            // Wait for the punch-in zoom to finish locking.
            for _ in 0..<40 {
                if Task.isCancelled { return }
                let zs = await MainActor.run { zoomSettled }
                if zs { break }
                try? await Task.sleep(for: .milliseconds(50))
            }
            guard !Task.isCancelled else { return }

            // Brief settle: require continuous alignment for ~0.5s before auto-capture.
            // Auto-capture only after alignment + zoom lock + settle; never on lock/timeout alone.
            var settledStart: Date? = nil
            for _ in 0..<30 {
                if Task.isCancelled { return }
                let aligned = await MainActor.run { aimIsAligned }
                let zs = await MainActor.run { zoomSettled }
                if zs && aligned {
                    if settledStart == nil { settledStart = Date() }
                    if let start = settledStart, Date().timeIntervalSince(start) >= 0.5 {
                        break
                    }
                } else {
                    settledStart = nil
                }
                try? await Task.sleep(for: .milliseconds(100))
            }
            guard !Task.isCancelled else { return }
            let shouldCapture = await MainActor.run { aimIsAligned && zoomSettled && phase == .ready && shot == nil && !camera.isCapturing }
            guard shouldCapture else { return }
            await MainActor.run {
                pendingCapture = nil
                guard phase == .ready, !camera.isCapturing else { return }
                takePhoto()
            }
        }
    }

    /// Shutter tapped in the locked view: the only path that captures and opens the editor.
    private func captureNow() {
        guard phase == .ready, !camera.isCapturing, shot == nil else { return }
        pendingCapture?.cancel()
        pendingCapture = nil
        stripZoom = camera.zoomLevel
        zoomSettled = true
        takePhoto()
    }

    private func zoomLabel(_ value: CGFloat) -> String {
        if value <= 0.55 { return ".5x" }
        let rounded = (value * 10).rounded() / 10
        if abs(rounded - rounded.rounded()) < 0.01 {
            return "\(Int(rounded.rounded()))x"
        }
        return String(format: "%.1fx", Double(rounded))
    }

    private var isCenterAligned: Bool {
        targetRect.insetBy(dx: -0.02, dy: -0.02).contains(CGPoint(x: 0.5, y: 0.5))
    }

    /// Anchor used for the aiming guidance: the live yellow box while sizing,
    /// and the user-sized box center captured at lock time while locked.
    private var aimTargetCenter: CGPoint {
        phase == .ready ? lockedTargetCenter : CGPoint(x: targetRect.midX, y: targetRect.midY)
    }

    private var aimZoom: CGFloat {
        phase == .ready ? max(1, stripZoom) : 1
    }

    private var aimIsAligned: Bool {
        guard phase != .idle else { return false }
        if phase == .target && !targetReady { return false }
        return AimGuidanceState.isAligned(target: aimTargetCenter, zoom: aimZoom, viewAspect: viewAspect)
    }

    /// Alignment progress for the reticle ring while locked.
    private var aimProgress: CGFloat {
        guard phase == .ready else { return 0 }
        return AimGuidanceState.closeness(target: aimTargetCenter, zoom: aimZoom, viewAspect: viewAspect)
    }

    private var aimDirection: AimDirection? {
        guard phase != .idle else { return nil }
        if phase == .target && !targetReady { return nil }
        return AimGuidanceState.direction(target: aimTargetCenter, zoom: aimZoom, viewAspect: viewAspect)
    }

    /// Bottom dock hint. It shows the aiming cue and the ready state, but a shot
    /// only happens when the user taps the shutter.
    private var hintText: String {
        switch phase {
        case .idle:
            return "Tap + to scan a new scene"
        case .target:
            return "Size the frame. It locks when you let go."
        case .ready:
            if aimIsAligned { return "Aligned. Hold steady." }
            return "Align the + with the frame."
        }
    }

    private func startScan() {
        guard camera.isAuthorized, !camera.permissionDenied else {
            showToast("Camera access is needed to scan")
            return
        }
        analysisRequestTask?.cancel()
        analysisRequestTask = nil
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        let sessionID = UUID()
        analysisSessionID = sessionID

        withAnimation(.spring(response: 0.3, dampingFraction: 0.84)) {
            phase = .target
            targetReady = false
            sceneAnalysis = nil
            analysisStage = "Scanning scene…"
            targetRect = CGRect(x: 0.40, y: 0.43, width: 0.20, height: 0.12)
        }

        let config = AIConfig(settings: settings)
        let aspectSnapshot = viewAspect
        let horizonSnapshot = camera.horizonLevel
        let initialFrame = camera.liveFrame

        analysisRequestTask = Task {
            var frame = initialFrame
            var waits = 0
            while frame == nil, waits < 80, !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(100))
                frame = await MainActor.run { camera.liveFrame }
                waits += 1
            }
            guard let frame, !Task.isCancelled else { return }
            let seed = await MainActor.run { "scan-\(camera.frameID)" }
            let outcome = await AIService.analyzeScene(
                image: frame,
                config: config,
                horizonLevel: horizonSnapshot,
                imageAspect: aspectSnapshot,
                cacheKey: seed
            )
            guard !Task.isCancelled else { return }
            await MainActor.run {
                guard analysisSessionID == sessionID, phase == .target else { return }
                sceneAnalysis = outcome.value
                analysisStage = outcome.value.primaryTip
                let box = detectedTargetRect(from: outcome.value.smartCrop.cgRect)
                withAnimation(.spring(response: 0.42, dampingFraction: 0.84)) {
                    targetRect = box
                    targetReady = true
                }
            }
        }
    }

    private func detectedTargetRect(from crop: CGRect) -> CGRect {
        // Compact, subject-sized box: keep the detected crop tight and never
        // let it grow into a tall near-full-screen frame. A tight box also gives
        // the punch-in zoom the right range (for example 7.8x, not 2.3x).
        let bounds = CGRect(x: 0.06, y: 0.16, width: 0.88, height: 0.66)
        let clamped = crop.intersection(bounds)
        let isNull = clamped.isNull
        var w = isNull ? 0.20 : clamped.width
        var h = isNull ? 0.12 : clamped.height
        let maxW: CGFloat = 0.30
        let maxH: CGFloat = 0.12
        if w > maxW || h > maxH {
            let scale = min(maxW / max(w, 0.001), maxH / max(h, 0.001))
            w *= scale
            h *= scale
        }
        w = min(max(w, 0.16), maxW)
        h = min(max(h, 0.11), maxH)
        let cx = isNull ? 0.5 : clamped.midX
        let cy = isNull ? 0.48 : clamped.midY
        let x = min(max(cx - w / 2, 0.03), 0.97 - w)
        let y = min(max(cy - h / 2, 0.16), 0.84 - h)
        return CGRect(x: x, y: y, width: w, height: h)
    }

    private func handleTargetRelease() {
        guard phase == .target, targetReady else {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            return
        }
        lockOnSubject()
    }

    private func punchInZoom(for rect: CGRect) -> CGFloat {
        let tightest = min(rect.width, rect.height)
        return min(CGFloat(10), max(CGFloat(1), CGFloat(0.94) / max(CGFloat(0.1), tightest)))
    }

    /// Releases the yellow frame: the HUD collapses, the camera punches in on the boxed
    /// subject, the zoom strip shifts to the locked zoom, and the bottom-right control
    /// becomes the reset/retry icon. It NEVER takes a photo or opens the editor by itself.
    /// The photo is taken only when the user taps the shutter in the locked view.
    private func lockOnSubject() {
        guard phase == .target, targetReady else { return }
        guard pendingCapture == nil, !camera.isCapturing else { return }
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        analysisRequestTask?.cancel()
        analysisRequestTask = nil

        // The camera itself zooms in, so the captured frame is the locked view.
        framingRect = CGRect(x: 0, y: 0, width: 1, height: 1)
        let lockedCenter = CGPoint(x: targetRect.midX, y: targetRect.midY)
        lockedTargetCenter = lockedCenter
        // Anchor the fixed target box coordinates at lock time; never re-project later.
        lockedTargetRect = targetRect
        // Anchor focus and exposure to the user-sized box, not to background contrast.
        camera.focusAndExpose(at: lockedCenter)
        let targetZoom = punchInZoom(for: targetRect)

        withAnimation(.spring(response: 0.4, dampingFraction: 0.84)) {
            phase = .ready
            zoomSettled = false
            stripZoom = 1
        }
        camera.setZoom(targetZoom)

        pendingCapture = Task {
            let steps = 14
            for step in 1...steps {
                if Task.isCancelled { return }
                let t = CGFloat(step) / CGFloat(steps)
                let eased = t * t * (3 - 2 * t)
                let value = 1 + (targetZoom - 1) * eased
                await MainActor.run {
                    stripZoom = value
                }
                try? await Task.sleep(for: .milliseconds(45))
            }
            guard !Task.isCancelled else { return }
            await MainActor.run {
                guard phase == .ready else { return }
                stripZoom = targetZoom
                withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                    zoomSettled = true
                }
            }

            // Wait for the punch-in zoom to finish locking.
            for _ in 0..<40 {
                if Task.isCancelled { return }
                let zs = await MainActor.run { zoomSettled }
                if zs { break }
                try? await Task.sleep(for: .milliseconds(50))
            }
            guard !Task.isCancelled else { return }

            // Brief settle: require continuous alignment for ~0.5s before auto-capture.
            // Auto-capture only after alignment + zoom lock + settle; never on lock/timeout alone.
            var settledStart: Date? = nil
            for _ in 0..<30 {
                if Task.isCancelled { return }
                let aligned = await MainActor.run { aimIsAligned }
                let zs = await MainActor.run { zoomSettled }
                if zs && aligned {
                    if settledStart == nil { settledStart = Date() }
                    if let start = settledStart, Date().timeIntervalSince(start) >= 0.5 {
                        break
                    }
                } else {
                    settledStart = nil
                }
                try? await Task.sleep(for: .milliseconds(100))
            }
            guard !Task.isCancelled else { return }
            let shouldCapture = await MainActor.run { aimIsAligned && zoomSettled && phase == .ready && shot == nil && !camera.isCapturing }
            guard shouldCapture else { return }
            await MainActor.run {
                pendingCapture = nil
                guard phase == .ready, !camera.isCapturing else { return }
                takePhoto()
            }
        }
    }

    /// Shutter tapped in the locked view: the only path that captures and opens the editor.
    private func captureNow() {
        guard phase == .ready, !camera.isCapturing, shot == nil else { return }
        pendingCapture?.cancel()
        pendingCapture = nil
        stripZoom = camera.zoomLevel
        zoomSettled = true
        takePhoto()
    }

    private func zoomLabel(_ value: CGFloat) -> String {
        if value <= 0.55 { return ".5x" }
        let rounded = (value * 10).rounded() / 10
        if abs(rounded - rounded.rounded()) < 0.01 {
            return "\(Int(rounded.rounded()))x"
        }
        return String(format: "%.1fx", Double(rounded))
    }

    private var isCenterAligned: Bool {
        targetRect.insetBy(dx: -0.02, dy: -0.02).contains(CGPoint(x: 0.5, y: 0.5))
    }

    /// Anchor used for the aiming guidance: the live yellow box while sizing,
    /// and the user-sized box center captured at lock time while locked.
    private var aimTargetCenter: CGPoint {
        phase == .ready ? lockedTargetCenter : CGPoint(x: targetRect.midX, y: targetRect.midY)
    }

    private var aimZoom: CGFloat {
        phase == .ready ? max(1, stripZoom) : 1
    }

    private var aimIsAligned: Bool {
        guard phase != .idle else { return false }
        if phase == .target && !targetReady { return false }
        return AimGuidanceState.isAligned(target: aimTargetCenter, zoom: aimZoom, viewAspect: viewAspect)
    }

    /// Alignment progress for the reticle ring while locked.
    private var aimProgress: CGFloat {
        guard phase == .ready else { return 0 }
        return AimGuidanceState.closeness(target: aimTargetCenter, zoom: aimZoom, viewAspect: viewAspect)
    }

    private var aimDirection: AimDirection? {
        guard phase != .idle else { return nil }
        if phase == .target && !targetReady { return nil }
        return AimGuidanceState.direction(target: aimTargetCenter, zoom: aimZoom, viewAspect: viewAspect)
    }

    /// Bottom dock hint. It shows the aiming cue and the ready state, but a shot
    /// only happens when the user taps the shutter.
    private var hintText: String {
        switch phase {
        case .idle:
            return "Tap + to scan a new scene"
        case .target:
            return "Size the frame. It locks when you let go."
        case .ready:
            if aimIsAligned { return "Aligned. Hold steady." }
            return "Align the + with the frame."
        }
    }

    private func startScan() {
        guard camera.isAuthorized, !camera.permissionDenied else {
            showToast("Camera access is needed to scan")
            return
        }
        analysisRequestTask?.cancel()
        analysisRequestTask = nil
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        let sessionID = UUID()
        analysisSessionID = sessionID

        withAnimation(.spring(response: 0.3, dampingFraction: 0.84)) {
            phase = .target
            targetReady = false
            sceneAnalysis = nil
            analysisStage = "Scanning scene…"
            targetRect = CGRect(x: 0.40, y: 0.43, width: 0.20, height: 0.12)
        }

        let config = AIConfig(settings: settings)
        let aspectSnapshot = viewAspect
        let horizonSnapshot = camera.horizonLevel
        let initialFrame = camera.liveFrame

        analysisRequestTask = Task {
            var frame = initialFrame
            var waits = 0
            while frame == nil, waits < 80, !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(100))
                frame = await MainActor.run { camera.liveFrame }
                waits += 1
            }
            guard let frame, !Task.isCancelled else { return }
            let seed = await MainActor.run { "scan-\(camera.frameID)" }
            let outcome = await AIService.analyzeScene(
                image: frame,
                config: config,
                horizonLevel: horizonSnapshot,
                imageAspect: aspectSnapshot,
                cacheKey: seed
            )
            guard !Task.isCancelled else { return }
            await MainActor.run {
                guard analysisSessionID == sessionID, phase == .target else { return }
                sceneAnalysis = outcome.value
                analysisStage = outcome.value.primaryTip
                let box = detectedTargetRect(from: outcome.value.smartCrop.cgRect)
                withAnimation(.spring(response: 0.42, dampingFraction: 0.84)) {
                    targetRect = box
                    targetReady = true
                }
            }
        }
    }

    private func detectedTargetRect(from crop: CGRect) -> CGRect {
        // Compact, subject-sized box: keep the detected crop tight and never
        // let it grow into a tall near-full-screen frame. A tight box also gives
        // the punch-in zoom the right range (for example 7.8x, not 2.3x).
        let bounds = CGRect(x: 0.06, y: 0.16, width: 0.88, height: 0.66)
        let clamped = crop.intersection(bounds)
        let isNull = clamped.isNull
        var w = isNull ? 0.20 : clamped.width
        var h = isNull ? 0.12 : clamped.height
        let maxW: CGFloat = 0.30
        let maxH: CGFloat = 0.12
        if w > maxW || h > maxH {
            let scale = min(maxW / max(w, 0.001), maxH / max(h, 0.001))
            w *= scale
            h *= scale
        }
        w = min(max(w, 0.16), maxW)
        h = min(max(h, 0.11), maxH)
        let cx = isNull ? 0.5 : clamped.midX
        let cy = isNull ? 0.48 : clamped.midY
        let x = min(max(cx - w / 2, 0.03), 0.97 - w)
        let y = min(max(cy - h / 2, 0.16), 0.84 - h)
        return CGRect(x: x, y: y, width: w, height: h)
    }

    private func handleTargetRelease() {
        guard phase == .target, targetReady else {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            return
        }
        lockOnSubject()
    }

    private func punchInZoom(for rect: CGRect) -> CGFloat {
        let tightest = min(rect.width, rect.height)
        return min(CGFloat(10), max(CGFloat(1), CGFloat(0.94) / max(CGFloat(0.1), tightest)))
    }

    /// Releases the yellow frame: the HUD collapses, the camera punches in on the boxed
    /// subject, the zoom strip shifts to the locked zoom, and the bottom-right control
    /// becomes the reset/retry icon. It NEVER takes a photo or opens the editor by itself.
    /// The photo is taken only when the user taps the shutter in the locked view.
    private func lockOnSubject() {
        guard phase == .target, targetReady else { return }
        guard pendingCapture == nil, !camera.isCapturing else { return }
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        analysisRequestTask?.cancel()
        analysisRequestTask = nil

        // The camera itself zooms in, so the captured frame is the locked view.
        framingRect = CGRect(x: 0, y: 0, width: 1, height: 1)
        let lockedCenter = CGPoint(x: targetRect.midX, y: targetRect.midY)
        lockedTargetCenter = lockedCenter
        // Anchor the fixed target box coordinates at lock time; never re-project later.
        lockedTargetRect = targetRect
        // Anchor focus and exposure to the user-sized box, not to background contrast.
        camera.focusAndExpose(at: lockedCenter)
        let targetZoom = punchInZoom(for: targetRect)

        withAnimation(.spring(response: 0.4, dampingFraction: 0.84)) {
            phase = .ready
            zoomSettled = false
            stripZoom = 1
        }
        camera.setZoom(targetZoom)

        pendingCapture = Task {
            let steps = 14
            for step in 1...steps {
                if Task.isCancelled { return }
                let t = CGFloat(step) / CGFloat(steps)
                let eased = t * t * (3 - 2 * t)
                let value = 1 + (targetZoom - 1) * eased
                await MainActor.run {
                    stripZoom = value
                }
                try? await Task.sleep(for: .milliseconds(45))
            }
            guard !Task.isCancelled else { return }
            await MainActor.run {
                guard phase == .ready else { return }
                stripZoom = targetZoom
                withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                    zoomSettled = true
                }
            }

            // Wait for the punch-in zoom to finish locking.
            for _ in 0..<40 {
                if Task.isCancelled { return }
                let zs = await MainActor.run { zoomSettled }
                if zs { break }
                try? await Task.sleep(for: .milliseconds(50))
            }
            guard !Task.isCancelled else { return }

            // Brief settle: require continuous alignment for ~0.5s before auto-capture.
            // Auto-capture only after alignment + zoom lock + settle; never on lock/timeout alone.
            var settledStart: Date? = nil
            for _ in 0..<30 {
                if Task.isCancelled { return }
                let aligned = await MainActor.run { aimIsAligned }
                let zs = await MainActor.run { zoomSettled }
                if zs && aligned {
                    if settledStart == nil { settledStart = Date() }
                    if let start = settledStart, Date().timeIntervalSince(start) >= 0.5 {
                        break
                    }
                } else {
                    settledStart = nil
                }
                try? await Task.sleep(for: .milliseconds(100))
            }
            guard !Task.isCancelled else { return }
            let shouldCapture = await MainActor.run { aimIsAligned && zoomSettled && phase == .ready && shot == nil && !camera.isCapturing }
            guard shouldCapture else { return }
            await MainActor.run {
                pendingCapture = nil
                guard phase == .ready, !camera.isCapturing else { return }
                takePhoto()
            }
        }
    }

    /// Shutter tapped in the locked view: the only path that captures and opens the editor.
    private func captureNow() {
        guard phase == .ready, !camera.isCapturing, shot == nil else { return }
        pendingCapture?.cancel()
        pendingCapture = nil
        stripZoom = camera.zoomLevel
        zoomSettled = true
        takePhoto()
    }

    private func resetToIdle() {
        pendingCapture?.cancel()
        pendingCapture = nil
        shot = nil
        analysisSessionID = UUID()
        analysisRequestTask?.cancel()
        analysisRequestTask = nil
        camera.setZoom(1)
        camera.resetFocus()
        framingRect = CGRect(x: 0.16, y: 0.24, width: 0.68, height: 0.46)
        withAnimation(.spring(response: 0.3, dampingFraction: 0.84)) {
            phase = .idle
            targetReady = false
            sceneAnalysis = nil
            zoomSettled = false
            stripZoom = 1
        }
    }

    private func cancelScan() {
        resetToIdle()
    }

    private func takePhoto() {
        guard !camera.isCapturing, shot == nil else { return }
        // Stop any in-flight auto-capture/zoom task so capture cannot re-trigger.
        pendingCapture?.cancel()
        pendingCapture = nil
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        camera.capturePhoto(framingRect: framingRect, viewAspect: viewAspect, aspect: aspect) { captured in
            guard let captured else {
                showToast("Capture failed. Try again.")
                return
            }
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            shot = captured
        }
    }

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
