import SwiftUI
import AVFoundation

/// Main camera screen with HUD, zoom strip, dock, and scan/editor flow.
struct CameraScreen: View {
    @EnvironmentObject private var settings: SettingsStore
    @State private var controller = CameraController()
    @State private var aspect: CameraAspectRatio = .portrait34
    @State private var flashMode: AVCaptureDevice.FlashMode = .off
    @State private var timerSeconds: Int = 0
    @State private var showGrid = true
    @State private var zoomLevel: CGFloat = 1
    @State private var isScanning = false
    @State private var capturedShot: CapturedShot?
    @State private var showEditor = false

    var body: some View {
        ZStack {
            // Preview
            CameraPreview(session: controller.captureSession)
                .ignoresSafeArea()

            if showGrid {
                GridOverlay()
            }

            VStack {
                // Top HUD
                HStack {
                    aspectSelector
                    Spacer()
                    flashButton
                    timerButton
                    overflowButton
                }
                .padding(.top, 8)
                .padding(.horizontal, 16)

                Spacer()

                // Zoom strip
                HStack(spacing: 12) {
                    ForEach([0.5, 1.0, 2.0, 4.0, 8.0], id: \.self) { z in
                        Button {
                            zoomLevel = CGFloat(z)
                            controller.setZoom(CGFloat(z))
                        } label: {
                            Text("\(z, specifier: "%.1f")x")
                                .font(Theme.rounded(11, weight: .heavy))
                                .foregroundStyle(zoomLevel == CGFloat(z) ? .black : .white)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(zoomLevel == CGFloat(z) ? Theme.yellow : Color.white.opacity(0.2))
                                .clipShape(Capsule())
                        }
                    }
                    Spacer()
                    Button {
                        controller.switchCamera()
                    } label: {
                        Image(systemName: "arrow.triangle.2.circlepath.camera")
                            .foregroundStyle(.white)
                            .padding(8)
                            .background(Color.white.opacity(0.2))
                            .clipShape(Circle())
                    }
                }
                .padding(.horizontal, 16)

                Spacer()

                // Bottom dock
                HStack {
                    galleryButton
                    Spacer()
                    shutterButton
                    Spacer()
                    coachButton
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 20)
            }

            if isScanning {
                CenterAimReticle()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .onAppear { controller.configure(); controller.start() }
        .fullScreenCover(item: $capturedShot) { shot in
            EditorScreen(shot: shot)
        }
    }

    private var aspectSelector: some View {
        Menu {
            ForEach(CameraAspectRatio.allCases) { a in
                Button(a.rawValue) { aspect = a }
            }
        } label: {
            Text(aspect.rawValue)
                .font(Theme.rounded(12, weight: .heavy))
                .foregroundStyle(.white)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(Color.white.opacity(0.2))
                .clipShape(Capsule())
        }
    }

    private var flashButton: some View {
        Button {
            // toggle flash
        } label: {
            Image(systemName: "bolt.fill")
                .foregroundStyle(.white)
                .padding(8)
                .background(Color.white.opacity(0.2))
                .clipShape(Circle())
        }
    }

    private var timerButton: some View {
        Button {
            timerSeconds = (timerSeconds + 3) % 10
        } label: {
            Text(timerSeconds > 0 ? "\(timerSeconds)s" : "Off")
                .font(Theme.rounded(11, weight: .heavy))
                .foregroundStyle(.white)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(Color.white.opacity(0.2))
                .clipShape(Capsule())
        }
    }

    private var overflowButton: some View {
        Button {
            showGrid.toggle()
        } label: {
            Image(systemName: "ellipsis")
                .foregroundStyle(.white)
                .padding(8)
                .background(Color.white.opacity(0.2))
                .clipShape(Circle())
        }
    }

    private var galleryButton: some View {
        Button { } label: {
            Image(systemName: "photo.on.rectangle")
                .foregroundStyle(.white)
                .padding(12)
                .background(Color.white.opacity(0.2))
                .clipShape(Circle())
        }
    }

    private var shutterButton: some View {
        Button {
            isScanning = true
            controller.capturePhoto(targetRect: .zero, aspect: aspect) { shot in
                capturedShot = shot
                isScanning = false
            }
        } label: {
            Circle()
                .fill(Theme.yellow)
                .frame(width: 72, height: 72)
                .overlay(Circle().stroke(.white, lineWidth: 4))
        }
    }

    private var coachButton: some View {
        Button { } label: {
            Image(systemName: "sparkles")
                .foregroundStyle(Theme.yellow)
                .padding(12)
                .background(Color.white.opacity(0.2))
                .clipShape(Circle())
        }
    }
}

struct GridOverlay: View {
    var body: some View {
        GeometryReader { geo in
            Path { path in
                let w = geo.size.width
                let h = geo.size.height
                path.move(to: CGPoint(x: w/3, y: 0))
                path.addLine(to: CGPoint(x: w/3, y: h))
                path.move(to: CGPoint(x: 2*w/3, y: 0))
                path.addLine(to: CGPoint(x: 2*w/3, y: h))
                path.move(to: CGPoint(x: 0, y: h/3))
                path.addLine(to: CGPoint(x: w, y: h/3))
                path.move(to: CGPoint(x: 0, y: 2*h/3))
                path.addLine(to: CGPoint(x: w, y: 2*h/3))
            }
            .stroke(Color.white.opacity(0.3), lineWidth: 1)
        }
        .ignoresSafeArea()
    }
}
