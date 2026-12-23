import UIKit
import Vision

/// Local, offline framing suggestion using the Vision framework.
/// Uses face detection first, then attention/objectness saliency as fallback.
enum VisionFraming {
    /// Returns a normalized (top-left origin) framing rect around faces or the main salient subject.
    static func suggestedRect(for image: UIImage, aspectLock: Bool) -> CGRect? {
        if let faceRect = faceRect(for: image, aspectLock: aspectLock) {
            return faceRect
        }
        guard let subject = LocalVision.primarySubjectRect(for: image, aspectLock: aspectLock) else {
            return nil
        }
        return clamp(subject)
    }

    private static func faceRect(for image: UIImage, aspectLock: Bool) -> CGRect? {
        guard let cgImage = image.normalizedUp().cgImage else { return nil }
        let request = VNDetectFaceRectanglesRequest()
        let handler = VNImageRequestHandler(cgImage: cgImage, orientation: .up, options: [:])
        do {
            try handler.perform([request])
        } catch {
            return nil
        }
        guard let results = request.results, !results.isEmpty else { return nil }

        var union = results[0].boundingBox
        for observation in results.dropFirst() {
            union = union.union(observation.boundingBox)
        }

        let centerX = union.midX
        let centerY = 1 - union.midY
        var width = min(0.92, max(0.42, union.width * 2.2))
        var height = min(0.92, max(0.32, union.height * 2.4))
        if aspectLock {
            let imageAspect = image.size.width / max(1, image.size.height)
            let side = max(width * imageAspect, height)
            width = min(1, side / max(0.05, imageAspect))
            height = min(1, side)
        }
        let x = min(max(0.02, centerX - width / 2), max(0.02, 0.98 - width))
        let y = min(max(0.02, centerY - height / 2), max(0.02, 0.98 - height))
        return CGRect(x: x, y: y, width: width, height: height)
    }

    private static func clamp(_ rect: CGRect) -> CGRect {
        let width = min(max(rect.width, 0.14), 0.96)
        let height = min(max(rect.height, 0.14), 0.96)
        let x = min(max(0.02, rect.midX - width / 2), max(0.02, 0.98 - width))
        let y = min(max(0.02, rect.midY - height / 2), max(0.02, 0.98 - height))
        return CGRect(x: x, y: y, width: width, height: height)
    }
}
