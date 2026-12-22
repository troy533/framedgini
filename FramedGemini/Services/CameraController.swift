import AVFoundation
import Combine
import CoreImage
import ImageIO
import UIKit

/// Owns the rear camera session: full-screen preview, smooth zoom, flash, high-res capture,
/// and lightweight JPEG frame snapshots for the live coach.
final class CameraController: NSObject, ObservableObject {
    let session = AVCaptureSession()

    private let sessionQueue = DispatchQueue(label: "com.framedgemini.camera.session")
    private let videoQueue = DispatchQueue(label: "com.framedgemini.camera.video")
    private let photoOutput = AVCapturePhotoOutput()
    private let videoOutput = AVCaptureVideoDataOutput()
    private let ciContext = CIContext()

    private var device: AVCaptureDevice?
    private var isConfigured = false
    private var latestFrame: CIImage?
    private var photoCompletion: ((UIImage?) -> Void)?

    @Published var isAuthorized = false
    @Published var permissionDenied = false
    @Published var flashOn = false
    @Published var zoomLevel: CGFloat = 1
    @Published var isCapturing = false
    @Published var lastError: String?

    // MARK: - Permission

    func prepareForCamera() {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            isAuthorized = true
            permissionDenied = false
            start()
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
                DispatchQueue.main.async {
                    self?.isAuthorized = granted
                    self?.permissionDenied = !granted
                    if granted { self?.start() }
                }
            }
        default:
            isAuthorized = false
            permissionDenied = true
        }
    }

    // MARK: - Session lifecycle

    func start() {
        sessionQueue.async { [weak self] in
            guard let self else { return }
            if !self.isConfigured {
                self.configure()
            }
            guard self.isConfigured else { return }
            if !self.session.isRunning {
                self.session.startRunning()
            }
        }
    }

    func stop() {
        sessionQueue.async { [weak self] in
            guard let self else { return }
            if self.session.isRunning {
                self.session.stopRunning()
            }
        }
    }

    private func configure() {
        guard !isConfigured else { return }

        session.beginConfiguration()
        defer { session.commitConfiguration() }

        if session.canSetSessionPreset(.photo) {
            session.sessionPreset = .photo
        }

        guard let backCamera = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back)
            ?? AVCaptureDevice.default(for: .video) else {
            report("No camera is available on this device.")
            return
        }

        do {
            let input = try AVCaptureDeviceInput(device: backCamera)
            guard session.canAddInput(input) else {
                report("Could not add the camera input.")
                return
            }
            session.addInput(input)
            device = backCamera

            if session.canAddOutput(photoOutput) {
                session.addOutput(photoOutput)
                photoOutput.maxPhotoQualityPrioritization = .quality
            }

            videoOutput.alwaysDiscardsLateVideoFrames = true
            videoOutput.videoSettings = [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
            ]
            videoOutput.setSampleBufferDelegate(self, queue: videoQueue)
            if session.canAddOutput(videoOutput) {
                session.addOutput(videoOutput)
            }

            isConfigured = true
        } catch {
            report(error.localizedDescription)
        }
    }

    private func report(_ message: String) {
        DispatchQueue.main.async { [weak self] in
            self?.lastError = message
        }
    }

    // MARK: - Controls

    func setZoom(_ level: CGFloat) {
        DispatchQueue.main.async { [weak self] in
            self?.zoomLevel = level
        }
        sessionQueue.async { [weak self] in
            guard let self, let device = self.device else { return }
            do {
                try device.lockForConfiguration()
                defer { device.unlockForConfiguration() }
                let maxZoom = min(device.maxAvailableVideoZoomFactor, 10)
                let target = max(device.minAvailableVideoZoomFactor, min(level, maxZoom))
                device.ramp(toVideoZoomFactor: target, withRate: 14)
            } catch {
                self.report(error.localizedDescription)
            }
        }
    }

    func toggleFlash() {
        DispatchQueue.main.async { [weak self] in
            self?.flashOn.toggle()
        }
    }

    // MARK: - Photo capture

    func capturePhoto(completion: @escaping (UIImage?) -> Void) {
        guard !isCapturing else { return }
        isCapturing = true
        photoCompletion = completion

        let useFlash = flashOn
        sessionQueue.async { [weak self] in
            guard let self, self.isConfigured, self.session.isRunning else {
                DispatchQueue.main.async {
                    self?.isCapturing = false
                    self?.photoCompletion = nil
                    completion(nil)
                }
                return
            }

            let settings = AVCapturePhotoSettings()
            if let device = self.device, device.hasFlash {
                settings.flashMode = useFlash ? .on : .off
            }
            settings.photoQualityPrioritization = .quality
            self.photoOutput.capturePhoto(with: settings, delegate: self)
        }
    }

    // MARK: - Coach frame snapshot

    /// Returns a compressed portrait JPEG of the latest preview frame, sized for the API.
    func snapshotJPEG(maxDimension: CGFloat = 720, quality: CGFloat = 0.45) async -> Data? {
        let frame: CIImage? = await withCheckedContinuation { continuation in
            videoQueue.async { [weak self] in
                continuation.resume(returning: self?.latestFrame)
            }
        }
        guard let frame else { return nil }

        // Rear camera buffers are landscape; rotate to portrait for the displayed frame.
        let oriented = frame.oriented(.right)
        let extent = oriented.extent
        let longest = max(extent.width, extent.height)
        guard longest > 0 else { return nil }

        let scale = min(1, maxDimension / longest)
        let scaled = oriented.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        let shifted = scaled.transformed(by: CGAffineTransform(
            translationX: -scaled.extent.origin.x,
            y: -scaled.extent.origin.y
        ))

        guard let cgImage = ciContext.createCGImage(shifted, from: shifted.extent) else {
            return nil
        }
        return UIImage(cgImage: cgImage).jpegData(compressionQuality: quality)
    }
}

// MARK: - AVCapturePhotoCaptureDelegate

extension CameraController: AVCapturePhotoCaptureDelegate {
    func photoOutput(
        _ output: AVCapturePhotoOutput,
        didFinishProcessingPhoto photo: AVCapturePhoto,
        error: Error?
    ) {
        let image: UIImage? = {
            guard error == nil, let data = photo.fileDataRepresentation() else { return nil }
            return UIImage(data: data)
        }()

        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.isCapturing = false
            let completion = self.photoCompletion
            self.photoCompletion = nil
            completion?(image)
        }
    }
}

// MARK: - AVCaptureVideoDataOutputSampleBufferDelegate

extension CameraController: AVCaptureVideoDataOutputSampleBufferDelegate {
    func captureOutput(
        _ output: AVCaptureOutput,
        didOutput sampleBuffer: CMSampleBuffer,
        from connection: AVCaptureConnection
    ) {
        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        latestFrame = CIImage(cvPixelBuffer: pixelBuffer)
    }
}
