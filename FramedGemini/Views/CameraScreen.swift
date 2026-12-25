import SwiftUI
import PhotosUI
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
    @State private var targetRect = CGRect(x: 0.22, y: 0.26, width: 0.56, height: 0.44)
    @State private var targetReady = false
    @State private var sceneAnalysis: AISceneAnalysis?
    @State private var analysisStage = "Scanning scene…"
    @State private var analysisRequestTask: Task<Void, Never>?
    @State private var analysisSessionID = UUID()
    @State private var framingRect = CGRect(x: 0.16, y: 0.24, width: 0.68, height: 0.46)
    @State private var pendingCapture: Task<Void, Never>?
    @State private var aspect: CameraAspectRatio = .portrait34
    @State private var shutterFlash = false
    @State private var shot: CapturedShot?
    @State private var toast: String?
    @State private var toastTask: Task<Void, Never>?
    @State private var showSettings = false
    @State private var pickerItem: PhotosPickerItem?
    @State private var importedShot: CapturedShot?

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
    }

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

    private func topHUDClearance(for safeTop: CGFloat) -> CGFloat {
        let resolvedTop = safeTop > 0 ? safeTop : 44
        return resolvedTop + 18
    }

    @ViewBuilder
    private func phaseLayers(size: CGSize, topInset: CGFloat) -> some View {
        switch phase {
        case .idle:
            idleLayer
        case .target:
            targetLayer(topInset: topInset)
        case .ready:
            readyLayer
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
            TargetBoxOverlay(
                rect: $targetRect,
                aligned: isCenterAligned,
                accent: Theme.yellow,
                onRelease: handleTargetRelease
            )
            .ignoresSafeArea()

            VStack(spacing: 0) {
                HStack {
                    Button {
                        cancelScan()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 40, height: 40)
                            .glass(Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Cancel scan")
                    Spacer()
                }
                .padding(.horizontal, 16)
                .padding(.top, max(16, topInset + 8))

                Spacer()

                VStack(spacing: 8) {
                    if targetReady && isCenterAligned {
                        Button {
                            lockOnSubject()
                        } label: {
                            Text("Release to lock")
                                .font(Theme.rounded(11, weight: .heavy))
                                .foregroundStyle(.black)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 8)
                                .background(Capsule().fill(Theme.yellow))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Lock frame")
                    }
                    Text(targetReady ? "Size the frame. It locks when you let go." : "Scanning scene…")
                        .font(Theme.rounded(13, weight: .bold))
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .glassCapsule()
                        .allowsHitTesting(false)
                }
                .padding(.bottom, 190)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var readyLayer: some View {
        ZStack {
            CenterAimReticle(inside: true, accent: Theme.emerald)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                .ignoresSafeArea()
                .allowsHitTesting(false)

            VStack(spacing: 16) {
                Spacer()
                Text("Ready to shoot")
                    .font(Theme.rounded(13, weight: .heavy))
                    .foregroundStyle(Theme.emerald)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .glassCapsule()
            }
            .padding(.bottom, 90)
        }
    }

    private func cameraHUD(topInset: CGFloat) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                if phase != .idle {
                    Button {
                        cancelScan()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 40, height: 40)
                            .glass(Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Cancel framing")
                }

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

                if phase != .ready {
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
                }

                if phase != .ready {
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

            if phase == .ready {
                Text("\(camera.zoomLevel, specifier: "%.1f")x")
                    .font(Theme.rounded(12, weight: .heavy))
                    .foregroundStyle(.black)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Capsule().fill(Theme.yellow))
                    .padding(.bottom, 8)
            }

            HStack(spacing: 8) {
                ForEach([0.5, 1.0, 2.0, 4.0, 8.0], id: \.self) { value in
                    Button {
                        camera.setZoom(CGFloat(value))
                    } label: {
                        Text(value == 0.5 ? ".5x" : "\(Int(value))x")
                            .font(Theme.rounded(12, weight: .heavy))
                            .foregroundStyle(abs(camera.zoomLevel - CGFloat(value)) < 0.01 ? Color.black : Color.white)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 7)
                            .background {
                                if abs(camera.zoomLevel - CGFloat(value)) < 0.01 {
                                    Capsule().fill(Theme.yellow)
                                } else {
                                    Capsule().fill(Color.white.opacity(0.12))
                                }
                            }
                    }
                    .buttonStyle(.plain)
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

            if phase == .idle {
                Text("Tap + to scan a new scene")
                    .font(Theme.rounded(13, weight: .bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .glassCapsule()
                    .padding(.bottom, 8)
                    .allowsHitTesting(false)
            }

            if phase == .ready {
                HStack {
                    Spacer()
                    Button {
                        cancelScan()
                    } label: {
                        Image(systemName: "arrow.counterclockwise")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 44, height: 44)
                            .glass(Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Retry scan")
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 4)
            }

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
                    if phase == .idle {
                        startScan()
                    } else if phase == .target {
                        captureFramed()
                    } else if phase == .ready {
                        takePhoto()
                    }
                } label: {
                    ZStack {
                        Circle()
                            .fill(Color.white.opacity(0.16))
                            .frame(width: 82, height: 82)
                            .overlay(Circle().stroke(phase == .ready ? Theme.emerald : Theme.yellow, lineWidth: 3))
                        if phase == .ready {
                            Circle()
                                .fill(Color.white)
                                .frame(width: 64, height: 64)
                                .scaleEffect(camera.isCapturing ? 0.86 : 1)
                        } else if phase == .target && targetReady {
                            Image(systemName: "checkmark")
                                .font(.system(size: 30, weight: .bold))
                                .foregroundStyle(Theme.yellow)
                        } else {
                            Image(systemName: "plus")
                                .font(.system(size: 30, weight: .bold))
                                .foregroundStyle(Theme.yellow)
                        }
                    }
                    .shadow(color: .black.opacity(0.35), radius: 12, y: 4)
                }
                .buttonStyle(.plain)
                .disabled(phase == .target && !targetReady)
                .accessibilityLabel(phase == .ready ? "Take photo" : (phase == .target ? "Lock frame" : "Scan scene"))

                Spacer()

                Button {
                    if phase == .idle {
                        startScan()
                    } else if phase == .ready {
                        startScan()
                    } else {
                        showToast("Finish framing first")
                    }
                } label: {
                    Image(systemName: "sparkles")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(Theme.yellow)
                        .frame(width: 52, height: 52)
                        .glass(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("AI scan")
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 22)
        }
        .allowsHitTesting(true)
    }

    private var isCenterAligned: Bool {
        targetRect.insetBy(dx: -0.02, dy: -0.02).contains(CGPoint(x: 0.5, y: 0.5))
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
            targetRect = CGRect(x: 0.22, y: 0.26, width: 0.56, height: 0.44)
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
        let bounds = CGRect(x: 0.04, y: 0.14, width: 0.92, height: 0.72)
        let clamped = crop.intersection(bounds)
        let isNull = clamped.isNull
        var w = isNull ? 0.5 : clamped.width
        var h = isNull ? 0.42 : clamped.height
        w = min(max(w, 0.3), 0.86)
        h = min(max(h, 0.26), 0.7)
        let cx = isNull ? 0.5 : clamped.midX
        let cy = isNull ? 0.48 : clamped.midY
        let x = min(max(cx - w / 2, 0.03), 0.97 - w)
        let y = min(max(cy - h / 2, 0.14), 0.86 - h)
        return CGRect(x: x, y: y, width: w, height: h)
    }

    private func handleTargetRelease() {
        guard phase == .target, targetReady else {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            return
        }
        lockOnSubject()
    }

    private func lockOnSubject() {
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        analysisRequestTask?.cancel()
        analysisRequestTask = nil
        framingRect = targetRect
        if let analysis = sceneAnalysis {
            aspect = analysis.cameraAspect
        }
        let span = max(targetRect.width, targetRect.height)
        let zoom = min(CGFloat(10), max(CGFloat(1), CGFloat(0.92) / max(CGFloat(0.2), span)))
        withAnimation(.spring(response: 0.45, dampingFraction: 0.84)) {
            phase = .ready
        }
        camera.setZoom(zoom)
    }

    /// Shutter pressed while the yellow frame is on screen: lock the frame, punch in on the
    /// framed area, then take the photo in the same press.
    private func captureFramed() {
        guard phase == .target else { return }
        guard targetReady else {
            showToast("Scanning scene…")
            return
        }
        guard pendingCapture == nil, !camera.isCapturing else { return }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        analysisRequestTask?.cancel()
        analysisRequestTask = nil
        framingRect = targetRect
        if let analysis = sceneAnalysis {
            aspect = analysis.cameraAspect
        }
        let span = max(targetRect.width, targetRect.height)
        let zoom = min(CGFloat(10), max(CGFloat(1), CGFloat(0.92) / max(CGFloat(0.2), span)))
        camera.setZoom(zoom)
        pendingCapture = Task {
            try? await Task.sleep(for: .seconds(0.55))
            guard !Task.isCancelled else { return }
            await MainActor.run {
                pendingCapture = nil
                guard phase == .target else { return }
                takePhoto()
            }
        }
    }

    private func resetToIdle() {
        pendingCapture?.cancel()
        pendingCapture = nil
        analysisSessionID = UUID()
        analysisRequestTask?.cancel()
        analysisRequestTask = nil
        camera.setZoom(1)
        framingRect = CGRect(x: 0.16, y: 0.24, width: 0.68, height: 0.46)
        withAnimation(.spring(response: 0.3, dampingFraction: 0.84)) {
            phase = .idle
            targetReady = false
            sceneAnalysis = nil
        }
    }

    private func cancelScan() {
        resetToIdle()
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
