import UIKit
import CoreImage

extension UIImage {
    /// Bakes the orientation into pixels so the image is upright with orientation .up.
    func normalizedUp() -> UIImage {
        guard imageOrientation != .up else { return self }
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: size, format: format)
        return renderer.image { _ in
            draw(in: CGRect(origin: .zero, size: size))
        }
    }

    /// Crops the image to a centered aspect ratio (width / height).
    func croppedToAspect(_ ratio: CGFloat) -> UIImage {
        guard let cg = cgImage, ratio > 0 else { return self }
        let w = CGFloat(cg.width)
        let h = CGFloat(cg.height)
        guard w > 0, h > 0 else { return self }
        let current = w / h
        var crop = CGRect(x: 0, y: 0, width: w, height: h)
        if current > ratio {
            let newWidth = h * ratio
            crop = CGRect(x: (w - newWidth) / 2, y: 0, width: newWidth, height: h)
        } else if current < ratio {
            let newHeight = w / ratio
            crop = CGRect(x: 0, y: (h - newHeight) / 2, width: w, height: newHeight)
        }
        guard let out = cg.cropping(to: crop.integral) else { return self }
        return UIImage(cgImage: out, scale: 1, orientation: .up)
    }

    /// Crops the image to the normalized rect as seen through an aspect-fill viewfinder.
    /// The rect uses top-left origin normalized coordinates (0...1).
    func cropFramed(rect: CGRect, viewAspect: CGFloat) -> UIImage? {
        guard let cg = cgImage else { return nil }
        let w = CGFloat(cg.width)
        let h = CGFloat(cg.height)
        guard w > 0, h > 0, viewAspect > 0 else { return nil }
        let imageAspect = w / h
        var visible = CGRect(x: 0, y: 0, width: w, height: h)
        if imageAspect > viewAspect {
            let vw = h * viewAspect
            visible = CGRect(x: (w - vw) / 2, y: 0, width: vw, height: h)
        } else {
            let vh = w / viewAspect
            visible = CGRect(x: 0, y: (h - vh) / 2, width: w, height: vh)
        }
        let clamped = rect.intersection(CGRect(x: 0, y: 0, width: 1, height: 1))
        guard !clamped.isNull, clamped.width > 0.02, clamped.height > 0.02 else { return nil }
        let crop = CGRect(
            x: visible.minX + clamped.minX * visible.width,
            y: visible.minY + clamped.minY * visible.height,
            width: clamped.width * visible.width,
            height: clamped.height * visible.height
        ).integral
        guard let cropped = cg.cropping(to: crop) else { return nil }
        return UIImage(cgImage: cropped, scale: 1, orientation: .up)
    }

    /// Crops to a normalized top-left rect (0...1) in the upright image's pixel space.
    func croppedToNormalizedRect(_ rect: CGRect) -> UIImage? {
        guard let cg = cgImage else { return nil }
        let w = CGFloat(cg.width)
        let h = CGFloat(cg.height)
        guard w > 0, h > 0 else { return nil }
        let clamped = rect.intersection(CGRect(x: 0, y: 0, width: 1, height: 1))
        guard !clamped.isNull, clamped.width > 0.02, clamped.height > 0.02 else { return nil }
        let pixel = CGRect(
            x: clamped.minX * w,
            y: clamped.minY * h,
            width: clamped.width * w,
            height: clamped.height * h
        ).integral
        guard let out = cg.cropping(to: pixel) else { return nil }
        return UIImage(cgImage: out, scale: 1, orientation: .up)
    }

    /// Downscaled copy that fits inside maxDimension.
    func scaledDown(maxDimension: CGFloat) -> UIImage {
        let longest = max(size.width, size.height)
        guard longest > maxDimension, longest > 0, maxDimension > 0 else { return self }
        let scale = maxDimension / longest
        let newSize = CGSize(
            width: max(1, (size.width * scale).rounded()),
            height: max(1, (size.height * scale).rounded())
        )
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: newSize, format: format)
        return renderer.image { _ in
            draw(in: CGRect(origin: .zero, size: newSize))
        }
    }
}
