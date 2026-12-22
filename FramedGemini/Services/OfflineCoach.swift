import UIKit
import CoreImage

/// Local, offline shot coach. Works with no network and no API key.
enum OfflineCoach {
    static func advice(
        for image: UIImage?,
        framingRect: CGRect? = nil,
        horizonLevel: Bool = true
    ) -> ShotCoachAdvice {
        let brightness = image.flatMap { averageLuminance(of: $0) } ?? 0.5

        var tip = "Center your subject"
        if let rect = framingRect {
            let dx = rect.midX - 0.5
            let dy = rect.midY - 0.47
            if abs(dx) > abs(dy), abs(dx) > 0.05 {
                tip = dx < 0 ? "Step slightly left" : "Step slightly right"
            } else if abs(dy) > 0.05 {
                tip = dy < 0 ? "Move your phone up" : "Move your phone down"
            } else if !horizonLevel {
                tip = "Level horizon"
            } else {
                tip = "Framing looks balanced"
            }
        } else if !horizonLevel {
            tip = "Level horizon"
        }

        let look: FilmLook
        var exposure = 0.0
        var contrast = 0.0
        var warmth = 0.0
        var vibrance = 0.0
        var grain = 0.2
        var summary: String
        var frame: FrameStyle

        if brightness < 0.32 {
            look = .portra400
            exposure = 0.22
            warmth = 0.14
            grain = 0.35
            frame = .cream
            summary = "Low light. A soft warm film look lifts the shadows."
        } else if brightness > 0.72 {
            look = .clear
            exposure = -0.14
            contrast = 0.12
            vibrance = -0.08
            grain = 0.16
            frame = .white
            summary = "Bright scene. Clear keeps highlights clean and natural."
        } else {
            look = .honey
            warmth = 0.10
            contrast = 0.08
            vibrance = 0.08
            grain = 0.22
            frame = .cream
            summary = "Balanced light. Honey adds a gentle golden finish."
        }

        var score = 7.4
        if framingRect != nil && horizonLevel { score = 8.2 }
        if brightness < 0.2 || brightness > 0.9 { score = 6.4 }

        return ShotCoachAdvice(
            framingTip: tip,
            compositionScore: score,
            summary: summary,
            look: look,
            frameStyle: frame,
            dateStamp: false,
            exposure: exposure,
            contrast: contrast,
            warmth: warmth,
            vibrance: vibrance,
            grain: grain
        )
    }

    private static func averageLuminance(of image: UIImage) -> CGFloat? {
        let small = image.scaledDown(maxDimension: 160)
        guard let ciImage = CIImage(image: small) else { return nil }
        guard let filter = CIFilter(name: "CIAreaAverage") else { return nil }
        filter.setValue(ciImage, forKey: kCIInputImageKey)
        filter.setValue(CIVector(cgRect: ciImage.extent), forKey: kCIInputExtentKey)
        guard let output = filter.outputImage else { return nil }
        var bitmap = [UInt8](repeating: 0, count: 4)
        let context = CIContext()
        context.render(
            output,
            toBitmap: &bitmap,
            rowBytes: 4,
            bounds: CGRect(x: 0, y: 0, width: 1, height: 1),
            format: .RGBA8,
            colorSpace: CGColorSpaceCreateDeviceRGB()
        )
        let luminance = (0.2126 * Double(bitmap[0]) + 0.7152 * Double(bitmap[1]) + 0.0722 * Double(bitmap[2])) / 255.0
        return CGFloat(luminance)
    }
}
