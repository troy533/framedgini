import SwiftUI
import UIKit

/// Main screen: full-bleed rear camera, glass HUD, live composition coach, capture and settings.
struct CameraScreen: View {
    @EnvironmentObject private var settings: SettingsStore
    @StateObject private var camera = CameraController()
    @Environment(\.scenePhase) private var scenePhase

    @State private var showSettings = false
    @State private var feedback: CoachFeedback?
    @State private var errorNote: String?
    @State private var isAnalyzing = false
    @State private var shutterFlash = false
    @State private var toast: String?
    @State private var toastTask: Task<Void, Never>?

    // Demo Preview Mode: simulated guidance (never presented as live AI).
    private static let demoSequence: [CoachFeedback] = [
        CoachFeedback(arrow: .left, tip: "קצת שמאלה", score: 6.8),
        CoachFeedback(arrow: .zoomIn, tip: "התקרב קצת", score: 7.9),
        CoachFeedback(arrow: .perfect, tip: "מסגור מצוין", score: 9.2),
        CoachFeedback(arrow: .right, tip: "קצת ימינה", score: 7.4),
        CoachFeedback(arrow: .perfect, tip: "מראה נהדר", score: 9.2)
    ]

    private struct CoachRunKey: Hashable {
        let enabled: Bool
        let demo: Bool
        let hasKey: Bool
    }

    private var coachRunKey: CoachRunKey {
        CoachRunKey(
            enabled: settings.coachEnabled,
            demo: settings.demoMode,
            hasKey: settings.hasKey
        )
    }

    private var coachActive: Bool {
        settings.coachEnabled && (settings.demoMode || settings.hasKey)
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            // 1. Full-bleed camera preview
            if camera.isAuthorized {
                CameraPreview(session: camera.session)
                    .ignoresSafeArea()
            } else {
                LinearGradient(
                    colors: [Color(red: 0.09, green: 0.10, blue: 0.13), .black],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .ignoresSafeArea()
            }

            // Soft scrims keep glass HUD readable over bright sunsets
            VStack(spacing: 0) {
                LinearGradient(colors: [Color.black.opacity(0.45), .clear], startPoint: .top, endPoint: .bottom)
                    .frame(height: 120)
                    .ignoresSafeArea(edges: .top)
                Spacer()
                LinearGradient(colors: [.clear, Color.black.opacity(0.55)], startPoint: .top, endPoint: .bottom)
                    .frame(height: 230)
                    .ignoresSafeArea(edges: .bottom)
            }
            .allowsHitTesting(false)

            // 2. Center guidance: reticle + animated arrow
            if camera.isAuthorized && !camera.permissionDenied {
                ZStack {
                    if settings.showReticle {
                        ReticleView()
                            .transition(.opacity)
                    }
                    if coachActive, let current = feedback {
                        CoachArrowView(arrow: current.arrow, ready: current.isReady)
                            .id(current.arrow)
                            .transition(
                                .asymmetric(
                                    insertion: .scale(scale: 0.6).combined(with: .opacity),
                                    removal: .scale(scale: 0.85).combined(with: .opacity)
                                )
                            )
                    }
                }
                .offset(y: -26)
                .animation(.spring(response: 0.30, dampingFraction: 0.8), value: settings.showReticle)
                .allowsHitTesting(false)
            }

            // 3. HUD controls
            VStack(spacing: 0) {
                topBar
                Spacer()
                bottomHUD
            }
            .padding(.horizontal, 18)

            // 4. Permission denied card
            if camera.permissionDenied {
                permissionCard
            }
        }
        // Shutter flash
        .overlay {
            Color.white
                .opacity(shutterFlash ? 0.85 : 0)
                .ignoresSafeArea()
                .allowsHitTesting(false)
        }
        // Toast
        .overlay(alignment: .top) {
            if let toast {
                Text(toast)
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .glassCapsule()
                    .padding(.top, 62)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(.spring(response: 0.30, dampingFraction: 0.82), value: toast)
        .sheet(isPresented: $showSettings) {
            SettingsSheet()
                .environmentObject(settings)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
        .onAppear {
            camera.prepareForCamera()
        }
        .onDisappear {
            camera.stop()
        }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .active:
                if camera.isAuthorized {
                    camera.prepareForCamera()
                }
            case .background:
                camera.stop()
            default:
                break
            }
        }
        .task(id: coachRunKey) {
            guard coachActive else {
                withAnimation(.spring(response: 0.30, dampingFraction: 0.85)) {
                    feedback = nil
                    errorNote = nil
                }
                isAnalyzing = false
                return
            }
            await runCoachLoop()
        }
    }

    // MARK: - Top bar

    private var topBar: some View {
        HStack(alignment: .center) {
            if settings.coachEnabled && coachActive {
                ScoreBadge(score: feedback?.score)
                    .transition(.scale(scale: 0.8).combined(with: .opacity))
            }
            Spacer()
            Button {
                showSettings = true
            } label: {
                Image(systemName: "gearshape.fill")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 44, height: 44)
                    .glass(Circle())
                    .shadow(color: .black.opacity(0.3), radius: 8, y: 2)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Open settings")
        }
        .padding(.top, 4)
        .animation(.spring(response: 0.30, dampingFraction: 0.82), value: coachActive)
    }

    // MARK: - Bottom HUD

    private var bottomHUD: some View {
        VStack(spacing: 14) {
            // Compact coaching pill (Hebrew, RTL)
            if coachActive, let current = feedback, !current.tip.isEmpty {
                TipPill(tip: current.tip, ready: current.isReady, isLoading: isAnalyzing)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            } else if coachActive, let errorNote {
                StatusPill(text: errorNote)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }

            // Chips row: flash + coach on the left, smooth zoom chips on the right
            HStack(spacing: 10) {
                GlassChipButton(active: camera.flashOn, accent: CoachTheme.amber, action: camera.toggleFlash) {
                    HStack(spacing: 6) {
                        Image(systemName: camera.flashOn ? "bolt.fill" : "bolt.slash.fill")
                            .font(.system(size: 13, weight: .bold))
                        Text("Flash")
                            .font(.system(size: 13, weight: .bold, design: .rounded))
                    }
                }
                .accessibilityLabel(camera.flashOn ? "Flash on" : "Flash off")

                GlassChipButton(active: coachActive, accent: CoachTheme.emerald, action: toggleCoach) {
                    HStack(spacing: 6) {
                        Image(systemName: "wand.and.stars")
                            .font(.system(size: 13, weight: .bold))
                        Text("Coach")
                            .font(.system(size: 13, weight: .bold, design: .rounded))
                    }
                }
                .accessibilityLabel("Live coach")

                Spacer(minLength: 0)

                zoomControl
            }
            .animation(.spring(response: 0.28, dampingFraction: 0.8), value: camera.flashOn)
            .animation(.spring(response: 0.28, dampingFraction: 0.8), value: coachActive)

            shutterButton
        }
        .padding(.bottom, 8)
        .animation(.spring(response: 0.30, dampingFraction: 0.82), value: feedback)
        .animation(.spring(response: 0.30, dampingFraction: 0.82), value: errorNote)
    }

    private var zoomControl: some View {
        HStack(spacing: 4) {
            zoomChip(1, label: "1x")
            zoomChip(2, label: "2x")
        }
        .padding(4)
        .glassCapsule()
    }

    private func zoomChip(_ level: CGFloat, label: String) -> some View {
        let isActive = abs(camera.zoomLevel - level) < 0.01
        return Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            camera.setZoom(level)
        } label: {
            Text(label)
                .font(.system(size: 13, weight: .heavy, design: .rounded))
                .foregroundStyle(isActive ? Color.black : Color.white)
                .frame(width: 40, height: 32)
                .background {
                    if isActive {
                        Capsule().fill(Color.white.opacity(0.95))
                    }
                }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Zoom \(label)")
        .accessibilityAddTraits(isActive ? .isSelected : [])
    }

    private var shutterButton: some View {
        Button(action: takePhoto) {
            ZStack {
                Circle()
                    .fill(Color.white.opacity(0.16))
                    .frame(width: 86, height: 86)
                    .overlay {
                        Circle().stroke(Color.white.opacity(0.85), lineWidth: 3)
                    }
                Circle()
                    .fill(Color.white)
                    .frame(width: 68, height: 68)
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

    // MARK: - Permission card

    private var permissionCard: some View {
        VStack(spacing: 14) {
            Image(systemName: "camera.fill")
                .font(.system(size: 30, weight: .semibold))
                .foregroundStyle(CoachTheme.amber)
            Text("Camera access is off")
                .font(.system(size: 18, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
            Text("Enable the camera in Settings to frame your shot.")
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(.white.opacity(0.75))
                .multilineTextAlignment(.center)
            Button {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(url)
                }
            } label: {
                Text("Open Settings")
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundStyle(.black)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 10)
                    .background(Capsule().fill(CoachTheme.amber))
            }
            .buttonStyle(.plain)
        }
        .padding(26)
        .frame(maxWidth: 300)
        .glassRounded(28)
        .padding(.horizontal, 30)
    }

    // MARK: - Actions

    private func toggleCoach() {
        let willEnable = !settings.coachEnabled
        settings.coachEnabled = willEnable
        UIImpactFeedbackGenerator(style: .light).impactOccurred()

        if !willEnable {
            withAnimation(.spring(response: 0.30, dampingFraction: 0.85)) {
                feedback = nil
                errorNote = nil
            }
        } else if !settings.demoMode && !settings.hasKey {
            showToast("Add a Gemini API key in Settings")
        }
    }

    private func takePhoto() {
        guard !camera.isCapturing else { return }

        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        withAnimation(.easeOut(duration: 0.10)) {
            shutterFlash = true
        }

        camera.capturePhoto { image in
            withAnimation(.easeOut(duration: 0.28)) {
                shutterFlash = false
            }
            guard let image else {
                showToast("Capture failed. Try again.")
                return
            }
            Task {
                do {
                    try await PhotoSaver.save(image)
                    UINotificationFeedbackGenerator().notificationOccurred(.success)
                    showToast("Saved to Photos")
                } catch {
                    showToast("Could not save. Check Photo Library access.")
                }
            }
        }
    }

    private func showToast(_ message: String) {
        toastTask?.cancel()
        withAnimation(.spring(response: 0.30, dampingFraction: 0.82)) {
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

    // MARK: - Live coach loop

    @MainActor
    private func runCoachLoop() async {
        var demoIndex = 0

        while !Task.isCancelled {
            if settings.demoMode {
                // Simulated guidance for UI testing only (clearly labeled in Settings).
                let sample = Self.demoSequence[demoIndex % Self.demoSequence.count]
                demoIndex += 1
                isAnalyzing = false
                apply(sample)
            } else {
                isAnalyzing = true
                if let jpeg = await camera.snapshotJPEG() {
                    do {
                        let result = try await GeminiCoachService().analyze(
                            jpeg: jpeg,
                            apiKey: settings.trimmedKey
                        )
                        guard !Task.isCancelled else { break }
                        apply(result)
                    } catch is CancellationError {
                        break
                    } catch {
                        guard !Task.isCancelled else { break }
                        errorNote = note(for: error)
                    }
                } else {
                    errorNote = "Starting camera…"
                }
                isAnalyzing = false
            }

            do {
                try await Task.sleep(for: .seconds(3))
            } catch {
                break
            }
        }

        isAnalyzing = false
    }

    @MainActor
    private func apply(_ new: CoachFeedback) {
        let old = feedback
        let wasReady = (old?.score ?? 0) >= 8
        let isReady = new.score >= 8

        withAnimation(.spring(response: 0.32, dampingFraction: 0.82)) {
            feedback = new
            errorNote = nil
        }

        if isReady && !wasReady {
            // Emerald "Ready" state: subtle haptic feedback.
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
                UINotificationFeedbackGenerator().notificationOccurred(.success)
            }
        } else if old?.arrow != new.arrow {
            UIImpactFeedbackGenerator(style: .soft).impactOccurred(intensity: 0.55)
        }
    }

    private func note(for error: Error) -> String {
        if let coachError = error as? GeminiCoachService.CoachError {
            switch coachError {
            case .missingKey:
                return "Add a Gemini API key in Settings"
            case .server(let code) where code == 400 || code == 401 || code == 403:
                return "API key was rejected. Check it in Settings."
            default:
                return "Coach is offline. Retrying…"
            }
        }
        return "Coach is offline. Retrying…"
    }
}
