import UIKit
import Vision

/// Local, offline framing suggestion using the Vision framework.
enum VisionFraming {
    /// Finds faces in the image and returns a normalized (top-left origin) framing rect around them.
    static func suggestedRect(for image: UIImage, aspectLock: Bool) -> CGRect? {
        guard let cgImage = image.cgImage else { return nil }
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
            let side = max(width, height)
            width = side
            height = side
        }
        let x = min(max(0.02, centerX - width / 2), 0.98 - width)
        let y = min(max(0.02, centerY - height / 2), 0.98 - height)
        return CGRect(x: x, y: y, width: width, height: height)
    }
}
