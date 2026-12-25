import AVFoundation
import Combine
import CoreImage
import CoreMotion
import ImageIO
import UIKit

/// Owns the camera session: full-screen preview, zoom, flash, timer, RAW/ProRAW,
/// live shutter/ISO readout, high-res capture, horizon level, and live frame publishing.
final class CameraController: NSObject, ObservableObject {
    let session = AVCaptureSession()

    private let sessionQueue = DispatchQueue(label: "com.framedgemini.camera.session")
    private let videoQueue = DispatchQueue(label: "com.framedgemini.camera.video", qos: .userInitiated)
    private let photoOutput = AVCapturePhotoOutput()
    private let videoOutput = AVCaptureVideoDataOutput()
    private let ciContext = CIContext(options: [.useSoftwareRenderer: false])
    private let motionManager = CMMotionManager()

    private var device: AVCaptureDevice?
    private weak var previewLayer: AVCaptureVideoPreviewLayer?
    private var isConfigured = false
    private var desiredPosition: AVCaptureDevice.Position = .back
    private var latestFrame: CIImage?
    private var lastPublishTime: CFTimeInterval = 0
    private var photoCompletion: ((CapturedShot?) -> Void)?
    private var pendingShot = PendingShot()
    private var pendingTimerWorkItem: DispatchWorkItem?
    private var readoutTimer: Timer?

    private struct PendingShot {
        var framingRect: CGRect = .zero
        var viewAspect: CGFloat = 1
        var aspect: CameraAspectRatio = .portrait34
    }

    @Published var isAuthorized = false
    @Published var permissionDenied = false
    @Published var flashOn = false
    @Published var timerOn = false
    @Published var zoomLevel: CGFloat = 1
    @Published var isCapturing = false
    @Published var lastError: String?
    @Published var rawEnabled = false
    @Published var rawAvailable = false
    @Published var shutterText = "1/125"
    @Published var isoText = "ISO 100"
    @Published var liveFrame: UIImage?
    @Published var frameID = 0
    @Published var horizonLevel = true
    @Published var timerCountdown = 0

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
        startMotion()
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
        startReadoutTimer()
    }

    func stop() {
        stopReadoutTimer()
        stopMotion()
        pendingTimerWorkItem?.cancel()
        pendingTimerWorkItem = nil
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

        let discovery = AVCaptureDevice.DiscoverySession(
            deviceTypes: [.builtInTripleCamera, .builtInDualWideCamera, .builtInWideAngleCamera],
            mediaType: .video,
            position: desiredPosition
        )
        let fallback = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: desiredPosition)
            ?? AVCaptureDevice.default(for: .video)
        guard let cameraDevice = discovery.devices.first ?? fallback else {
            report("No camera is available on this device.")
            return
        }

        do {
            let input = try AVCaptureDeviceInput(device: cameraDevice)
            guard session.canAddInput(input) else {
                report("Could not add the camera input.")
                return
            }
            session.addInput(input)
            device = cameraDevice

            var rawOK = false
            if session.canAddOutput(photoOutput) {
                session.addOutput(photoOutput)
                photoOutput.maxPhotoQualityPrioritization = .quality
                rawOK = photoOutput.isAppleProRAWSupported
                if rawOK {
                    photoOutput.isAppleProRAWEnabled = false
                }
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
            DispatchQueue.main.async { [weak self] in
                self?.rawAvailable = rawOK
            }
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

    /// App-configured upper bound for camera zoom.
    var configuredMaxZoom: CGFloat = 10

    /// Device zoom limits, clamped to the configured maximum.
    var minZoomFactor: CGFloat {
        device?.minAvailableVideoZoomFactor ?? 1
    }

    var maxZoomFactor: CGFloat {
        guard let device else { return configuredMaxZoom }
        return min(configuredMaxZoom, device.activeFormat.videoMaxZoomFactor)
    }

    func setZoom(_ level: CGFloat) {
        sessionQueue.async { [weak self] in
            guard let self, let device = self.device else { return }
            do {
                try device.lockForConfiguration()
                defer { device.unlockForConfiguration() }
                let maxZoom = self.maxZoomFactor
                let minZoom = self.minZoomFactor
                let target = max(minZoom, min(level, maxZoom))
                device.ramp(toVideoZoomFactor: target, withRate: 12)
                DispatchQueue.main.async { [weak self] in
                    self?.zoomLevel = target
                }
            } catch {
                self.report(error.localizedDescription)
            }
        }
    }

    /// Registers the live preview layer so focus taps can convert view points to
    /// device points with the layer's rotation, mirroring, and video gravity.
    func attachPreviewLayer(_ layer: AVCaptureVideoPreviewLayer) {
        DispatchQueue.main.async { [weak self] in
            self?.previewLayer = layer
        }
    }

    /// Anchors focus and exposure to the user's target so bright or busy background
    /// objects cannot pull the camera away from the framed subject.
    /// `normalized` is the yellow box center in top-left normalized view coordinates.
    func focusAndExpose(at normalized: CGPoint) {
        let clamped = CGPoint(
            x: min(max(normalized.x, 0), 1),
            y: min(max(normalized.y, 0), 1)
        )
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            var converted: CGPoint?
            if let layer = self.previewLayer,
               layer.connection != nil,
               layer.bounds.width > 1,
               layer.bounds.height > 1 {
                let layerPoint = CGPoint(
                    x: clamped.x * layer.bounds.width,
                    y: clamped.y * layer.bounds.height
                )
                // Handles portrait rotation, front-camera mirroring, and aspect fill.
                converted = layer.captureDevicePointConverted(fromLayerPoint: layerPoint)
            }
            self.sessionQueue.async { [weak self] in
                guard let self, let device = self.device else { return }
                let point = converted ?? Self.manualDevicePoint(portrait: clamped, position: device.position)
                self.applyFocusAndExposure(
                    on: device,
                    at: point,
                    focusMode: .autoFocus,
                    exposureMode: .autoExpose,
                    subjectAreaMonitoring: false
                )
            }
        }
    }

    /// Restores continuous focus and exposure and re-enables subject area monitoring
    /// after the target lock ends.
    func resetFocus() {
        sessionQueue.async { [weak self] in
            guard let self, let device = self.device else { return }
            self.applyFocusAndExposure(
                on: device,
                at: CGPoint(x: 0.5, y: 0.5),
                focusMode: .continuousAutoFocus,
                exposureMode: .continuousAutoExposure,
                subjectAreaMonitoring: true
            )
        }
    }

    /// Applies a focus and exposure point on the session queue. The device point space is
    /// always landscape with the home button on the right, even in portrait.
    private func applyFocusAndExposure(
        on device: AVCaptureDevice,
        at point: CGPoint,
        focusMode: AVCaptureDevice.FocusMode,
        exposureMode: AVCaptureDevice.ExposureMode,
        subjectAreaMonitoring: Bool
    ) {
        let target = Self.clampDevicePoint(point)
        do {
            try device.lockForConfiguration()
            defer { device.unlockForConfiguration() }
            if device.isFocusPointOfInterestSupported {
                device.focusPointOfInterest = target
            }
            if device.isFocusModeSupported(focusMode) {
                device.focusMode = focusMode
            }
            if device.isExposurePointOfInterestSupported {
                device.exposurePointOfInterest = target
            }
            if device.isExposureModeSupported(exposureMode) {
                device.exposureMode = exposureMode
            }
            device.isSubjectAreaChangeMonitoringEnabled = subjectAreaMonitoring
        } catch {
            self.report(error.localizedDescription)
        }
    }

    private static func clampDevicePoint(_ point: CGPoint) -> CGPoint {
        CGPoint(
            x: min(max(point.x, 0.05), 0.95),
            y: min(max(point.y, 0.05), 0.95)
        )
    }

    /// Fallback used only until the preview layer has a connection and bounds.
    /// Portrait view (x right, y down) to landscape-home-right device space:
    /// back preview is rotated 90° and not mirrored, front preview is rotated 90° and mirrored.
    static func manualDevicePoint(portrait normalized: CGPoint, position: AVCaptureDevice.Position) -> CGPoint {
        let x = min(max(normalized.x, 0), 1)
        let y = min(max(normalized.y, 0), 1)
        let raw: CGPoint
        switch position {
        case .front:
            raw = CGPoint(x: y, y: x)
        default:
            raw = CGPoint(x: y, y: 1 - x)
        }
        return clampDevicePoint(raw)
    }

    func toggleFlash() {
        DispatchQueue.main.async { [weak self] in
            self?.flashOn.toggle()
        }
    }

    func toggleTimer() {
        DispatchQueue.main.async { [weak self] in
            self?.timerOn.toggle()
        }
    }

    func switchCamera() {
        sessionQueue.async { [weak self] in
            guard let self else { return }
            let wasRunning = self.session.isRunning
            if wasRunning {
                self.session.stopRunning()
            }
            self.session.beginConfiguration()
            for input in self.session.inputs {
                self.session.removeInput(input)
            }
            self.device = nil
            self.isConfigured = false
            self.desiredPosition = (self.desiredPosition == .back) ? .front : .back
            self.session.commitConfiguration()
            self.configure()
            if wasRunning, self.isConfigured {
                self.session.startRunning()
            }
        }
    }

    func setRaw(_ enabled: Bool) {
        DispatchQueue.main.async { [weak self] in
            self?.rawEnabled = enabled
        }
        sessionQueue.async { [weak self] in
            guard let self, self.photoOutput.isAppleProRAWSupported else { return }
            self.photoOutput.isAppleProRAWEnabled = enabled
        }
    }

    // MARK: - Live readout

    private func startReadoutTimer() {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.readoutTimer?.invalidate()
            self.readoutTimer = Timer.scheduledTimer(withTimeInterval: 0.4, repeats: true) { [weak self] _ in
                self?.updateReadout()
            }
        }
    }

    private func stopReadoutTimer() {
        DispatchQueue.main.async { [weak self] in
            self?.readoutTimer?.invalidate()
            self?.readoutTimer = nil
        }
    }

    private func updateReadout() {
        guard let device else { return }
        let duration = CMTimeGetSeconds(device.exposureDuration)
        if duration.isFinite, duration > 0 {
            if duration < 1 {
                let denominator = Int((1.0 / duration).rounded())
                shutterText = "1/\(max(1, denominator))"
            } else {
                shutterText = String(format: "%.1fs", duration)
            }
        }
        isoText = "ISO \(Int(device.iso.rounded()))"
    }

    // MARK: - Horizon level

    private func startMotion() {
        guard motionManager.isDeviceMotionAvailable, !motionManager.isDeviceMotionActive else { return }
        motionManager.deviceMotionUpdateInterval = 0.15
        motionManager.startDeviceMotionUpdates(to: .main) { [weak self] motion, _ in
            guard let motion else { return }
            self?.horizonLevel = abs(motion.attitude.roll) < 0.055
        }
    }

    private func stopMotion() {
        if motionManager.isDeviceMotionActive {
            motionManager.stopDeviceMotionUpdates()
        }
    }

    // MARK: - Photo capture

    func capturePhoto(
        framingRect: CGRect,
        viewAspect: CGFloat,
        aspect: CameraAspectRatio,
        completion: @escaping (CapturedShot?) -> Void
    ) {
        guard !isCapturing else { return }
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.isCapturing = true
            self.photoCompletion = completion
            self.pendingShot = PendingShot(framingRect: framingRect, viewAspect: viewAspect, aspect: aspect)
        }

        let useTimer = timerOn
        if useTimer {
            runTimerTick(remaining: 3)
        } else {
            triggerCapture()
        }
    }

    private func runTimerTick(remaining: Int) {
        DispatchQueue.main.async { [weak self] in
            self?.timerCountdown = remaining
        }
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            if remaining > 1 {
                self.runTimerTick(remaining: remaining - 1)
            } else {
                DispatchQueue.main.async { self.timerCountdown = 0 }
                self.triggerCapture()
            }
        }
        pendingTimerWorkItem?.cancel()
        pendingTimerWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0, execute: work)
    }

    private func triggerCapture() {
        sessionQueue.async { [weak self] in
            guard let self else { return }
            guard self.isConfigured, self.session.isRunning else {
                self.finishCapture(nil)
                return
            }
            let useFlash = self.flashOn
            let useRaw = self.rawEnabled && self.photoOutput.isAppleProRAWSupported
            let settings: AVCapturePhotoSettings
            if useRaw, let rawType = self.photoOutput.availableRawPhotoPixelFormatTypes.first {
                settings = AVCapturePhotoSettings(
                    rawPixelFormatType: rawType,
                    processedFormat: [AVVideoCodecKey: AVVideoCodecType.jpeg]
                )
            } else if self.photoOutput.availablePhotoCodecTypes.contains(.jpeg) {
                let format: [String: Any] = [AVVideoCodecKey: AVVideoCodecType.jpeg]
                settings = AVCapturePhotoSettings(format: format)
            } else {
                settings = AVCapturePhotoSettings()
            }
            if self.device?.hasFlash == true {
                settings.flashMode = useFlash ? .on : .off
            }
            settings.photoQualityPrioritization = .quality
            self.photoOutput.capturePhoto(with: settings, delegate: self)
        }
    }

    private func finishCapture(_ fullImage: UIImage?, date: Date = Date()) {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.isCapturing = false
            let completion = self.photoCompletion
            self.photoCompletion = nil
            guard let fullImage else {
                completion?(nil)
                return
            }
            let pending = self.pendingShot
            let normalizedFull = fullImage.normalizedUp()
            let framed = normalizedFull.cropFramed(rect: pending.framingRect, viewAspect: pending.viewAspect) ?? normalizedFull
            let aspectFull: UIImage
            if pending.aspect == .portrait34 {
                aspectFull = normalizedFull
            } else {
                aspectFull = normalizedFull.croppedToAspect(pending.aspect.ratio)
            }
            let shot = CapturedShot(
                fullImage: aspectFull,
                framedImage: framed,
                framingRect: pending.framingRect,
                viewAspect: pending.viewAspect,
                aspect: pending.aspect,
                captureDate: date
            )
            completion?(shot)
        }
    }

    private static let exifDateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy:MM:dd HH:mm:ss"
        return formatter
    }()

    // MARK: - Coach snapshot

    /// Returns a compressed portrait JPEG of the latest preview frame, sized for the API.
    func snapshotJPEG(maxDimension: CGFloat = 900, quality: CGFloat = 0.6) async -> Data? {
        let frame: CIImage? = await withCheckedContinuation { continuation in
            videoQueue.async { [weak self] in
                continuation.resume(returning: self?.latestFrame)
            }
        }
        guard let frame else { return nil }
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
        return UIImage(cgImage: cgImage, scale: 1, orientation: .up).jpegData(compressionQuality: quality)
    }
}

// MARK: - AVCapturePhotoCaptureDelegate

extension CameraController: AVCapturePhotoCaptureDelegate {
    func photoOutput(
        _ output: AVCapturePhotoOutput,
        didFinishProcessingPhoto photo: AVCapturePhoto,
        error: Error?
    ) {
        guard error == nil else {
            finishCapture(nil)
            return
        }
        var capturedDate = Date()
        if let metadata = photo.metadata[kCGImagePropertyExifDictionary as String] as? [String: Any],
           let original = metadata[kCGImagePropertyExifDateTimeOriginal as String] as? String,
           let parsed = Self.exifDateFormatter.date(from: original) {
            capturedDate = parsed
        }
        let image = photo.fileDataRepresentation().flatMap { UIImage(data: $0) }
        finishCapture(image, date: capturedDate)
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
        let frame = CIImage(cvPixelBuffer: pixelBuffer)
        latestFrame = frame

        let now = CACurrentMediaTime()
        guard now - lastPublishTime > 0.1 else { return }
        lastPublishTime = now

        let oriented = frame.oriented(.right)
        let longest = max(oriented.extent.width, oriented.extent.height)
        guard longest > 0 else { return }
        let scale = min(1, 520.0 / longest)
        let scaled = oriented.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        let shifted = scaled.transformed(by: CGAffineTransform(
            translationX: -scaled.extent.origin.x,
            y: -scaled.extent.origin.y
        ))
        guard let cgImage = ciContext.createCGImage(shifted, from: shifted.extent) else { return }
        let image = UIImage(cgImage: cgImage, scale: 1, orientation: .up)
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.liveFrame = image
            self.frameID += 1
        }
    }
}
