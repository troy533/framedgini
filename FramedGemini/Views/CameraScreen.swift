import SwiftUI
import PhotosUI
import UIKit

/// Main camera screen.
/// Launch state is a clean live viewfinder with a fixed center "+" reticle and a small
/// prompt. Tapping "+" scans the scene and shows a resizable yellow target box. When the
/// user lets go while the center "+" is inside the box, the camera locks, punches in and
/// shows a green ready-to-shoot reticle. Capture opens the editor.
struct CameraScreen: View {
    @EnvironmentObject private var settings: SettingsStore
    @StateObject private var camera = CameraController()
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
    @State private var aspect: CameraAspectRatio = .portrait34
    @State private var shutterFlash = false
    @State private var shot: CapturedShot?
    @State private var toast: String?
    @State private var toastTask: Task<Void, Never>?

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
                RuleOfThirdsGrid()
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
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

            VStack {
                Spacer()
                Text("Tap + to scan a new scene")
                    .font(Theme.rounded(13, weight: .bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .glassCapsule()
                    .padding(.bottom, 34)
            }
            .allowsHitTesting(false)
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
                        Text("Release to lock")
                            .font(Theme.rounded(11, weight: .heavy))
                            .foregroundStyle(.black)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(Capsule().fill(Theme.yellow))
                    }
                    Text(targetReady ? "Size the frame. It locks when you let go." : "Scanning scene…")
                        .font(Theme.rounded(13, weight: .bold))
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .glassCapsule()
                }
                .padding(.bottom, 34)
                .allowsHitTesting(false)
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
                Text("\(camera.zoomLevel, specifier: "%.1f")x")
                    .font(Theme.rounded(12, weight: .heavy))
                    .foregroundStyle(.white.opacity(0.85))
                    .monospacedDigit()
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .glassCapsule()
                Text("Ready to shoot")
                    .font(Theme.rounded(13, weight: .heavy))
                    .foregroundStyle(Theme.emerald)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .glassCapsule()

                Button {
                    takePhoto()
                } label: {
                    ZStack {
                        Circle()
                            .fill(Color.white.opacity(0.16))
                            .frame(width: 82, height: 82)
                            .overlay {
                                Circle().stroke(Theme.emerald, lineWidth: 3)
                            }
                        Circle()
                            .fill(Color.white)
                            .frame(width: 64, height: 64)
                            .scaleEffect(camera.isCapturing ? 0.86 : 1)
                    }
                    .shadow(color: .black.opacity(0.35), radius: 12, y: 4)
                }
                .buttonStyle(.plain)
                .disabled(camera.isCapturing)
                .accessibilityLabel("Take photo")

                Button {
                    cancelScan()
                } label: {
                    Text("Scan again")
                        .font(Theme.rounded(12, weight: .bold))
                        .foregroundStyle(.white.opacity(0.9))
                        .padding(.horizontal, 16)
                        .padding(.vertical, 9)
                        .glassCapsule()
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Scan a new scene")
            }
            .padding(.bottom, 26)
        }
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
        guard phase == .target, targetReady, isCenterAligned else {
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
        let zoom = min(CGFloat(5), max(CGFloat(1), CGFloat(0.92) / max(CGFloat(0.2), span)))
        withAnimation(.spring(response: 0.45, dampingFraction: 0.84)) {
            phase = .ready
        }
        camera.setZoom(zoom)
    }

    private func resetToIdle() {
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

/// Subtle rule-of-thirds grid overlay for the live viewfinder.
struct RuleOfThirdsGrid: View {
    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            Path { path in
                for i in 1...2 {
                    let x = w * CGFloat(i) / 3.0
                    path.move(to: CGPoint(x: x, y: 0))
                    path.addLine(to: CGPoint(x: x, y: h))
                }
                for i in 1...2 {
                    let y = h * CGFloat(i) / 3.0
                    path.move(to: CGPoint(x: 0, y: y))
                    path.addLine(to: CGPoint(x: w, y: y))
                }
            }
            .stroke(Color.white.opacity(0.18), lineWidth: 0.6)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }
}
