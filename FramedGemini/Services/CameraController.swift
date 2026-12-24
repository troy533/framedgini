import AVFoundation
import UIKit
import Combine

/// AVCaptureSession wrapper: preview, photo capture, target framing, zoom.
final class CameraController: NSObject, ObservableObject {
    @Published var isRunning = false
    @Published var currentZoom: CGFloat = 1
    @Published var minZoom: CGFloat = 1
    @Published var maxZoom: CGFloat = 10
    @Published var isFrontCamera = false
    @Published var captureSession = AVCaptureSession()
    @Published var previewLayer: AVCaptureVideoPreviewLayer?

    private let sessionQueue = DispatchQueue(label: "camera.session")
    private let photoOutput = AVCapturePhotoOutput()
    private var videoDevice: AVCaptureDevice?
    private var videoInput: AVCaptureDeviceInput?
    private var targetFraming: CGRect = .zero
    private var onCapture: ((CapturedShot) -> Void)?

    // MARK: - Setup

    func configure() {
        sessionQueue.async { [weak self] in
            self?.setupSession()
        }
    }

    private func setupSession() {
        captureSession.beginConfiguration()
        captureSession.sessionPreset = .photo

        // Remove existing inputs
        for input in captureSession.inputs {
            captureSession.removeInput(input)
        }
        for output in captureSession.outputs {
            captureSession.removeOutput(output)
        }

        // Add video input
        guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: isFrontCamera ? .front : .back) else {
            captureSession.commitConfiguration()
            return
        }
        videoDevice = device

        do {
            let input = try AVCaptureDeviceInput(device: device)
            if captureSession.canAddInput(input) {
                captureSession.addInput(input)
                videoInput = input
            }
        } catch {
            print("Camera input error: \(error)")
        }

        // Add photo output
        if captureSession.canAddOutput(photoOutput) {
            captureSession.addOutput(photoOutput)
        }

        captureSession.commitConfiguration()

        // Configure zoom range
        minZoom = device.minAvailableVideoZoomFactor
        maxZoom = min(device.maxAvailableVideoZoomFactor, 10)
        currentZoom = 1
    }

    func start() {
        sessionQueue.async { [weak self] in
            guard let self, !self.captureSession.isRunning else { return }
            self.captureSession.startRunning()
            DispatchQueue.main.async { self.isRunning = true }
        }
    }

    func stop() {
        sessionQueue.async { [weak self] in
            guard let self, self.captureSession.isRunning else { return }
            self.captureSession.stopRunning()
            DispatchQueue.main.async { self.isRunning = false }
        }
    }

    // MARK: - Zoom

    func setZoom(_ factor: CGFloat) {
        guard let device = videoDevice else { return }
        let clamped = min(max(factor, minZoom), maxZoom)
        do {
            try device.lockForConfiguration()
            device.videoZoomFactor = clamped
            device.unlockForConfiguration()
            DispatchQueue.main.async { self.currentZoom = clamped }
        } catch {
            print("Zoom error: \(error)")
        }
    }

    // MARK: - Camera switch

    func switchCamera() {
        isFrontCamera.toggle()
        sessionQueue.async { [weak self] in
            self?.setupSession()
        }
    }

    // MARK: - Capture

    func capturePhoto(targetRect: CGRect, aspect: CameraAspectRatio, completion: @escaping (CapturedShot) -> Void) {
        onCapture = completion
        let settings = AVCapturePhotoSettings()
        photoOutput.capturePhoto(with: settings, delegate: self)
    }

    // MARK: - Target framing

    func setTargetFraming(_ rect: CGRect) {
        targetFraming = rect
    }
}

extension CameraController: AVCapturePhotoCaptureDelegate {
    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        guard error == nil, let data = photo.fileDataRepresentation(),
              let image = UIImage(data: data) else {
            print("Photo capture error: \(error?.localizedDescription ?? "unknown")")
            return
        }
        let normalized = image.normalizedUp()
        let shot = CapturedShot(
            fullImage: normalized,
            framedImage: normalized,
            framingRect: targetFraming,
            viewAspect: normalized.size.width / max(1, normalized.size.height),
            aspect: .portrait34,
            captureDate: Date()
        )
        DispatchQueue.main.async {
            self.onCapture?(shot)
        }
    }
}
