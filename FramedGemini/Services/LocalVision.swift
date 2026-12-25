import UIKit
import Vision
import CoreGraphics

/// Lightweight on-device image metrics used by the offline fallback and live coaching.
struct LocalSceneSignals {
    var brightness: Double
    var contrast: Double
    var sharpness: Double
    var saturation: Double
    var warmth: Double
    /// Face rects in normalized top-left coordinates.
    var faces: [CGRect]
    /// Saliency rects in normalized top-left coordinates.
    var saliency: [CGRect]
}

/// Real Vision + pixel analysis: saliency, faces, tilt/exposure/blur metrics. No network needed.
enum LocalVision {
    // MARK: - Signals

    static func signals(for image: UIImage) -> LocalSceneSignals {
        let pixels = pixelStats(image)
        let faces = faceRects(in: image)
        let salient = saliencyRects(in: image)
        return LocalSceneSignals(
            brightness: pixels.brightness,
            contrast: pixels.contrast,
            sharpness: pixels.sharpness,
            saturation: pixels.saturation,
            warmth: pixels.warmth,
            faces: faces,
            saliency: salient
        )
    }

    private static func pixelStats(_ image: UIImage) -> (brightness: Double, contrast: Double, sharpness: Double, saturation: Double, warmth: Double) {
        let small = image.scaledDown(maxDimension: 64).normalizedUp()
        guard let cg = small.cgImage else {
            return (0.5, 0.2, 0.5, 0.35, 0.0)
        }
        let w = max(1, min(64, cg.width))
        let h = max(1, min(64, cg.height))
        var bytes = [UInt8](repeating: 0, count: w * h * 4)
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let drawn: Bool = bytes.withUnsafeMutableBytes { buffer -> Bool in
            guard let ctx = CGContext(
                data: buffer.baseAddress,
                width: w,
                height: h,
                bitsPerComponent: 8,
                bytesPerRow: w * 4,
                space: colorSpace,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { return false }
            ctx.interpolationQuality = .low
            ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        guard drawn else {
            return (0.5, 0.2, 0.5, 0.35, 0.0)
        }

        var luma = [Double](repeating: 0, count: w * h)
        var sumLuma = 0.0
        var sumSat = 0.0
        var sumWarmth = 0.0
        for i in 0..<(w * h) {
            let r = Double(bytes[i * 4]) / 255.0
            let g = Double(bytes[i * 4 + 1]) / 255.0
            let b = Double(bytes[i * 4 + 2]) / 255.0
            let l = 0.2126 * r + 0.7152 * g + 0.0722 * b
            luma[i] = l
            sumLuma += l
            let mx = max(r, max(g, b))
            let mn = min(r, min(g, b))
            if mx > 0.001 {
                sumSat += (mx - mn) / mx
            }
            sumWarmth += (r - b)
        }
        let count = Double(w * h)
        let mean = sumLuma / max(1, count)
        var variance = 0.0
        for value in luma {
            variance += (value - mean) * (value - mean)
        }
        variance /= max(1, count)
        let std = variance.squareRoot()

        var lapSum = 0.0
        var lapCount = 0.0
        if w > 2 && h > 2 {
            for y in 1..<(h - 1) {
                for x in 1..<(w - 1) {
                    let center = luma[y * w + x]
                    let neighbors = luma[(y - 1) * w + x] + luma[(y + 1) * w + x] + luma[y * w + (x - 1)] + luma[y * w + (x + 1)]
                    lapSum += abs(4 * center - neighbors)
                    lapCount += 1
                }
            }
        }
        let lap = lapSum / max(1, lapCount)
        let sharpness = min(1.0, lap * 16.0)
        return (
            brightness: min(1, max(0, mean)),
            contrast: min(1, max(0, std * 2.6)),
            sharpness: sharpness,
            saturation: min(1, max(0, sumSat / max(1, count))),
            warmth: max(-1, min(1, sumWarmth / max(1, count)))
        )
    }

    // MARK: - Faces

    static func faceRects(in image: UIImage) -> [CGRect] {
        let upright = image.normalizedUp()
        guard let cg = upright.cgImage else { return [] }
        let request = VNDetectFaceRectanglesRequest()
        let handler = VNImageRequestHandler(cgImage: cg, orientation: .up, options: [:])
        do {
            try handler.perform([request])
        } catch {
            return []
        }
        let results = request.results ?? []
        return results
            .map { topLeft(fromVision: $0.boundingBox) }
            .sorted { ($0.width * $0.height) > ($1.width * $1.height) }
    }

    // MARK: - Saliency

    static func saliencyRects(in image: UIImage) -> [CGRect] {
        let upright = image.normalizedUp()
        guard let cg = upright.cgImage else { return [] }

        var salientRects: [CGRect] = []
        let attention = VNGenerateAttentionBasedSaliencyImageRequest()
        let handler = VNImageRequestHandler(cgImage: cg, orientation: .up, options: [:])
        if (try? handler.perform([attention])) != nil {
            if let observation = attention.results?.first,
               let objects = observation.salientObjects {
                salientRects.append(contentsOf: objects.map { topLeft(fromVision: $0.boundingBox) })
            }
        }
        var validSalientRects = salientRects.filter(isUsableSubjectRect)
        if validSalientRects.isEmpty {
            let objectness = VNGenerateObjectnessBasedSaliencyImageRequest()
            if (try? handler.perform([objectness])) != nil {
                if let observation = objectness.results?.first,
                   let objects = observation.salientObjects {
                    salientRects.append(contentsOf: objects.map { topLeft(fromVision: $0.boundingBox) })
                }
            }
            validSalientRects = salientRects.filter(isUsableSubjectRect)
        }

        if !validSalientRects.isEmpty {
            return validSalientRects.sorted { ($0.width * $0.height) > ($1.width * $1.height) }
        }

        let rectangles = VNDetectRectanglesRequest()
        rectangles.minimumAspectRatio = 0.2
        rectangles.maximumAspectRatio = 5.0
        rectangles.minimumSize = 0.05
        var rectangleRects: [CGRect] = []
        if (try? handler.perform([rectangles])) != nil {
            rectangleRects = (rectangles.results ?? []).map { topLeft(fromVision: $0.boundingBox) }
        }
        return rectangleRects
            .filter(isUsableSubjectRect)
            .sorted { ($0.width * $0.height) > ($1.width * $1.height) }
    }

    private static func isUsableSubjectRect(_ rect: CGRect) -> Bool {
        let area = rect.width * rect.height
        return rect.minX.isFinite && rect.minY.isFinite
            && rect.width.isFinite && rect.height.isFinite
            && area > 0.004 && area < 0.98
    }

    /// Converts a Vision bottom-left normalized rect into a top-left normalized rect.
    private static func topLeft(fromVision box: CGRect) -> CGRect {
        CGRect(
            x: min(max(box.minX, 0), 1),
            y: min(max(1 - box.maxY, 0), 1),
            width: min(max(box.width, 0.01), 1),
            height: min(max(box.height, 0.01), 1)
        )
    }

    // MARK: - Subject helpers

    /// Original (unexpanded) subject rect used for zoom calculation.
    static func primarySubjectOriginalRect(for image: UIImage) -> CGRect? {
        primarySubjectOriginalRect(from: signals(for: image))
    }

    static func primarySubjectOriginalRect(from signals: LocalSceneSignals) -> CGRect? {
        if !signals.faces.isEmpty {
            var union = signals.faces[0]
            for face in signals.faces.dropFirst() { union = union.union(face) }
            return union
        }
        return signals.saliency.first
    }

    /// Union of the detected faces, or the largest salient object expanded into a useful frame.
    static func primarySubjectRect(for image: UIImage, aspectLock: Bool = false) -> CGRect? {
        let signals = signals(for: image)
        return primarySubjectRect(from: signals, aspectLock: aspectLock, imageAspect: image.size.width / max(1, image.size.height))
    }

    static func primarySubjectRect(from signals: LocalSceneSignals, aspectLock: Bool = false, imageAspect: CGFloat = 0.75) -> CGRect? {
        var subject: CGRect?
        if !signals.faces.isEmpty {
            var union = signals.faces[0]
            for face in signals.faces.dropFirst() {
                union = union.union(face)
            }
            subject = union
        } else if let first = signals.saliency.first {
            subject = first
        }
        guard var rect = subject else { return nil }

        // Expand around the center so the subject has breathing room.
        let targetW = min(0.92, max(0.42, rect.width * 2.1))
        let targetH = min(0.92, max(0.32, rect.height * 2.3))
        rect = CGRect(
            x: rect.midX - targetW / 2,
            y: rect.midY - targetH / 2,
            width: targetW,
            height: targetH
        )
        if aspectLock {
            // Convert to a square in pixel space.
            let pixelW = max(0.2, rect.width) * imageAspect
            let pixelH = max(0.2, rect.height)
            let side = max(pixelW, pixelH)
            let normW = min(1, side / max(0.05, imageAspect))
            let normH = min(1, side)
            rect = CGRect(x: rect.midX - normW / 2, y: rect.midY - normH / 2, width: normW, height: normH)
        }
        let width = min(rect.width, 1)
        let height = min(rect.height, 1)
        let x = min(max(0.01, rect.midX - width / 2), 0.99 - width)
        let y = min(max(0.01, rect.midY - height / 2), 0.99 - height)
        return CGRect(x: x, y: y, width: width, height: height)
    }

    /// Short direction cue like "upper left" from the frame center to the rect.
    static func directionCue(for rect: CGRect) -> String {
        let dx = Double(rect.midX - 0.5)
        let dy = Double(rect.midY - 0.5)
        if abs(dx) < 0.12 && abs(dy) < 0.12 { return "center" }
        var vertical = ""
        var horizontal = ""
        if dy < -0.12 { vertical = "upper" } else if dy > 0.12 { vertical = "lower" }
        if dx < -0.12 { horizontal = "left" } else if dx > 0.12 { horizontal = "right" }
        let pieces = [vertical, horizontal].filter { !$0.isEmpty }
        let joined = pieces.isEmpty ? "" : pieces[0] + (pieces.count > 1 ? " " + pieces[1] : "")
        return joined.isEmpty ? "center" : joined
    }
}
