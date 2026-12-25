import UIKit
import Vision

/// Local, offline framing suggestion using the Vision framework.
/// Uses face detection first, then attention/objectness saliency as fallback.
enum VisionFraming {
    /// Compact, subject-sized box used for the yellow sizing rectangle.
    /// Keeps the detected crop tight so punch-in zoom has a useful range.
    static func compactTargetRect(from crop: CGRect) -> CGRect {
        let bounds = CGRect(x: 0.06, y: 0.16, width: 0.88, height: 0.66)
        let clamped = crop.intersection(bounds)
        let hasIntersection = !clamped.isNull && !clamped.isEmpty
        var w: CGFloat
        var h: CGFloat
        var cx: CGFloat
        var cy: CGFloat
        if hasIntersection {
            w = clamped.width
            h = clamped.height
            cx = clamped.midX
            cy = clamped.midY
        } else {
            // No usable overlap: keep the crop's own position instead of snapping to center.
            w = crop.width.isFinite ? crop.width : 0.20
            h = crop.height.isFinite ? crop.height : 0.12
            cx = min(max(crop.midX.isFinite ? crop.midX : bounds.midX, bounds.minX), bounds.maxX)
            cy = min(max(crop.midY.isFinite ? crop.midY : bounds.minY, bounds.minY), bounds.maxY)
        }
        let maxW: CGFloat = 0.30
        let maxH: CGFloat = 0.12
        if w > maxW || h > maxH {
            let scale = min(maxW / max(w, 0.001), maxH / max(h, 0.001))
            w *= scale
            h *= scale
        }
        w = min(max(w, 0.16), maxW)
        h = min(max(h, 0.11), maxH)
        let x = min(max(cx - w / 2, bounds.minX), bounds.maxX - w)
        let y = min(max(cy - h / 2, bounds.minY), bounds.maxY - h)
        return CGRect(x: x, y: y, width: w, height: h)
    }

    /// Recommended punch-in zoom for a compact target rect.
    static func recommendedZoom(for rect: CGRect) -> CGFloat {
        let tightest = min(rect.width, rect.height)
        return max(CGFloat(1), CGFloat(0.94) / max(CGFloat(0.1), tightest))
    }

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
