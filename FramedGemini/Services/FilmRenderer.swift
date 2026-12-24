import UIKit
import CoreImage
import CoreImage.CIFilterBuiltins

/// Full Core Image film pipeline: 3D color LUT per film look, manual adjustments,
/// grain, light leaks, halation, dust and scratches, then frame + date stamp composition.
final class FilmRenderer {
    static let shared = FilmRenderer()

    private let context: CIContext
    private let lock = NSLock()
    private var cubeCache: [FilmLook: Data] = [:]
    private var grainTile: CIImage?
    private let cubeDimension = 24

    private init() {
        context = CIContext(options: [.useSoftwareRenderer: false])
    }

    // MARK: - Public rendering

    /// Renders the full edit at the image's native resolution (used for Save and Share).
    func render(image: UIImage, settings: EditSettings) -> UIImage {
        let base = image.normalizedUp()
        let extent = CGRect(origin: .zero, size: base.size)
        guard let input = CIImage(image: base) else { return base }

        var output = applyLook(input, look: settings.look, extent: extent)
        output = applyAdjustments(output, adjustments: settings.adjustments, extent: extent)
        output = applyEffects(output, effects: settings.effects, extent: extent)

        guard let cgImage = context.createCGImage(output, from: extent) else { return base }
        return composeFrame(cgImage: cgImage, settings: settings)
    }

    /// Renders a downscaled copy for fast live preview.
    func preview(image: UIImage, settings: EditSettings, maxDimension: CGFloat = 820) -> UIImage {
        render(image: image.scaledDown(maxDimension: maxDimension), settings: settings)
    }

    /// Renders a small graded thumbnail for the filmstrip (no frame).
    func thumbnail(image: UIImage, look: FilmLook, maxDimension: CGFloat = 180) -> UIImage {
        let base = image.scaledDown(maxDimension: maxDimension * 1.7)
        let extent = CGRect(origin: .zero, size: base.size)
        guard let input = CIImage(image: base) else { return base }
        let output = applyLook(input, look: look, extent: extent)
        guard let cgImage = context.createCGImage(output, from: extent) else { return base }
        return UIImage(cgImage: cgImage, scale: 1, orientation: .up)
    }

    // MARK: - Look (3D LUT)

    private func applyLook(_ image: CIImage, look: FilmLook, extent: CGRect) -> CIImage {
        let cube = CIFilter.colorCube()
        cube.inputImage = image
        cube.cubeDimension = Float(cubeDimension)
        cube.cubeData = cubeData(for: look)
        return cube.outputImage?.cropped(to: extent) ?? image
    }

    private func cubeData(for look: FilmLook) -> Data {
        lock.lock()
        defer { lock.unlock() }
        if let cached = cubeCache[look] { return cached }

        let dimension = cubeDimension
        let maxIndex = Float(dimension - 1)
        var values = [Float]()
        values.reserveCapacity(dimension * dimension * dimension * 4)
        for z in 0..<dimension {
            let blue = Float(z) / maxIndex
            for y in 0..<dimension {
                let green = Float(y) / maxIndex
                for x in 0..<dimension {
                    let red = Float(x) / maxIndex
                    let graded = FilmRenderer.grade(look, r: red, g: green, b: blue)
                    values.append(graded.0)
                    values.append(graded.1)
                    values.append(graded.2)
                    values.append(1)
                }
            }
        }
        let data = values.withUnsafeBytes { Data($0) }
        cubeCache[look] = data
        return data
    }

    private static func grade(_ look: FilmLook, r: Float, g: Float, b: Float) -> (Float, Float, Float) {
        func saturate(_ v: (Float, Float, Float), _ amount: Float) -> (Float, Float, Float) {
            let luma = 0.2126 * v.0 + 0.7152 * v.1 + 0.0722 * v.2
            return (
                luma + (v.0 - luma) * amount,
                luma + (v.1 - luma) * amount,
                luma + (v.2 - luma) * amount
            )
        }
        func sCurve(_ v: (Float, Float, Float), _ amount: Float) -> (Float, Float, Float) {
            func curve(_ x: Float) -> Float {
                let c = min(1, max(0, x))
                let s = c * c * (3 - 2 * c)
                return c + (s - c) * amount
            }
            return (curve(v.0), curve(v.1), curve(v.2))
        }
        func lift(_ v: (Float, Float, Float), _ lr: Float, _ lg: Float, _ lb: Float) -> (Float, Float, Float) {
            (v.0 + lr, v.1 + lg, v.2 + lb)
        }
        func gain(_ v: (Float, Float, Float), _ gr: Float, _ gg: Float, _ gb: Float) -> (Float, Float, Float) {
            (v.0 * gr, v.1 * gg, v.2 * gb)
        }
        func clamp(_ v: (Float, Float, Float)) -> (Float, Float, Float) {
            (min(1, max(0, v.0)), min(1, max(0, v.1)), min(1, max(0, v.2)))
        }

        var c: (Float, Float, Float) = (r, g, b)
        switch look {
        case .original:
            break
        case .honey:
            c = saturate(c, 1.06)
            c = gain(c, 1.07, 1.015, 0.90)
            c = lift(c, 0.018, 0.010, 0.0)
            c = sCurve(c, 0.28)
        case .sienna:
            c = saturate(c, 0.98)
            c = gain(c, 1.10, 0.98, 0.84)
            c = lift(c, 0.022, 0.012, 0.004)
            c = sCurve(c, 0.34)
        case .archive:
            c = saturate(c, 0.78)
            c = gain(c, 0.96, 0.93, 0.85)
            c = lift(c, 0.065, 0.055, 0.045)
            c = sCurve(c, 0.16)
        case .clear:
            c = saturate(c, 1.03)
            c = gain(c, 1.005, 1.005, 1.0)
            c = sCurve(c, 0.20)
        case .neo:
            c = saturate(c, 1.14)
            c = gain(c, 0.97, 0.99, 1.05)
            c = lift(c, 0.0, 0.004, 0.020)
            c = sCurve(c, 0.38)
        case .portra400:
            c = saturate(c, 0.94)
            c = gain(c, 1.045, 1.0, 0.94)
            c = lift(c, 0.022, 0.016, 0.012)
            c = sCurve(c, 0.18)
        case .cinestill800t:
            c = saturate(c, 1.08)
            c = gain(c, 1.04, 0.98, 1.03)
            c = lift(c, 0.012, 0.014, 0.036)
            c = sCurve(c, 0.40)
        case .ilfordHP5:
            let luma = 0.2126 * c.0 + 0.7152 * c.1 + 0.0722 * c.2
            c = (luma, luma, luma)
            c = sCurve(c, 0.45)
            c = lift(c, 0.012, 0.008, 0.0)
            c = gain(c, 1.02, 1.0, 0.97)
        }
        return clamp(c)
    }

    // MARK: - Adjustments

    private func applyAdjustments(_ image: CIImage, adjustments: PhotoAdjustments, extent: CGRect) -> CIImage {
        var current = image

        if abs(adjustments.exposure) > 0.001 {
            let filter = CIFilter.exposureAdjust()
            filter.inputImage = current
            filter.ev = Float(adjustments.exposure * 1.6)
            if let out = filter.outputImage { current = out }
        }

        if abs(adjustments.highlights) > 0.001 || abs(adjustments.shadows) > 0.001 {
            let filter = CIFilter.toneCurve()
            filter.inputImage = current
            let s = Float(adjustments.shadows)
            let h = Float(adjustments.highlights)
            func point(_ x: Float, _ y: Float) -> CGPoint {
                CGPoint(x: CGFloat(x), y: CGFloat(min(1, max(0, y))))
            }
            filter.point0 = point(0.0, s * 0.07)
            filter.point1 = point(0.25, 0.25 + s * 0.10 + h * 0.015)
            filter.point2 = point(0.5, 0.5)
            filter.point3 = point(0.75, 0.75 + h * 0.10 + s * 0.02)
            filter.point4 = point(1.0, 1.0 + h * 0.05)
            if let out = filter.outputImage?.cropped(to: extent) { current = out }
        }

        if abs(adjustments.contrast) > 0.001 {
            let filter = CIFilter.colorControls()
            filter.inputImage = current
            filter.contrast = Float(1.0 + adjustments.contrast * 0.45)
            filter.brightness = 0
            filter.saturation = 1
            if let out = filter.outputImage { current = out }
        }

        if abs(adjustments.warmth) > 0.001 || abs(adjustments.tint) > 0.001 {
            let filter = CIFilter.temperatureAndTint()
            filter.inputImage = current
            filter.neutral = CIVector(x: 6500, y: 0)
            filter.targetNeutral = CIVector(
                x: CGFloat(6500 + adjustments.warmth * 2200),
                y: CGFloat(adjustments.tint * 55)
            )
            if let out = filter.outputImage { current = out }
        }

        if abs(adjustments.vibrance) > 0.001 {
            let filter = CIFilter.vibrance()
            filter.inputImage = current
            filter.amount = Float(adjustments.vibrance * 1.1)
            if let out = filter.outputImage { current = out }
        }

        if abs(adjustments.clarity) > 0.001 {
            if adjustments.clarity > 0 {
                let filter = CIFilter.unsharpMask()
                filter.inputImage = current
                filter.radius = Float(max(extent.width, extent.height) * 0.006)
                filter.intensity = Float(adjustments.clarity * 0.9)
                if let out = filter.outputImage?.cropped(to: extent) { current = out }
            } else {
                let blur = CIFilter.gaussianBlur()
                blur.inputImage = current
                blur.radius = Float(max(extent.width, extent.height) * 0.004 * -adjustments.clarity)
                if let blurred = blur.outputImage?.cropped(to: extent) {
                    current = dissolve(from: current, to: blurred, time: CGFloat(min(0.85, -adjustments.clarity)))
                }
            }
        }

        if abs(adjustments.vignette) > 0.001 {
            let filter = CIFilter.vignette()
            filter.inputImage = current
            filter.intensity = Float(adjustments.vignette * 0.9)
            filter.radius = 1.6
            if let out = filter.outputImage?.cropped(to: extent) { current = out }
        }

        return current.cropped(to: extent)
    }

    // MARK: - Effects

    private func applyEffects(_ image: CIImage, effects: FilmEffects, extent: CGRect) -> CIImage {
        var current = image

        // Halation: isolate highlights, tint orange-red, blur, then screen over the image.
        if effects.halation > 0.001 {
            let extract = CIFilter.colorMatrix()
            extract.inputImage = current
            extract.rVector = CIVector(x: 2.4, y: 0, z: 0, w: 0)
            extract.gVector = CIVector(x: 0, y: 2.4, z: 0, w: 0)
            extract.bVector = CIVector(x: 0, y: 0, z: 2.4, w: 0)
            extract.aVector = CIVector(x: 0, y: 0, z: 0, w: 1)
            extract.biasVector = CIVector(x: -1.05, y: -1.05, z: -1.05, w: 0)

            if let extracted = extract.outputImage?.cropped(to: extent) {
                let clamp = CIFilter.colorClamp()
                clamp.inputImage = extracted
                clamp.minComponents = CIVector(x: 0, y: 0, z: 0, w: 0)
                clamp.maxComponents = CIVector(x: 1, y: 1, z: 1, w: 1)

                var highlights = clamp.outputImage ?? extracted

                let tint = CIFilter.colorMatrix()
                tint.inputImage = highlights
                tint.rVector = CIVector(x: 1.0, y: 0, z: 0, w: 0)
                tint.gVector = CIVector(x: 0, y: 0.55, z: 0, w: 0)
                tint.bVector = CIVector(x: 0, y: 0, z: 0.30, w: 0)
                tint.aVector = CIVector(x: 0, y: 0, z: 0, w: 1)
                tint.biasVector = CIVector(x: 0, y: 0, z: 0, w: 0)
                if let tinted = tint.outputImage?.cropped(to: extent) { highlights = tinted }

                let blur = CIFilter.gaussianBlur()
                blur.inputImage = highlights
                blur.radius = Float(max(extent.width, extent.height) * 0.018)

                if let blurred = blur.outputImage?.cropped(to: extent) {
                    let screen = CIFilter.screenBlendMode()
                    screen.inputImage = blurred
                    screen.backgroundImage = current
                    if let out = screen.outputImage?.cropped(to: extent) {
                        current = dissolve(from: current, to: out, time: CGFloat(min(0.9, effects.halation)))
                    }
                }
            }
        }

        // Light leaks: warm radial gradients screened over the image.
        if effects.lightLeak > 0.001 {
            let strength = Float(min(1, max(0, effects.lightLeak)))
            let longest = Float(max(extent.width, extent.height))

            func leak(center: CGPoint, radius: Float, color: CIColor, time: CGFloat) -> CIImage {
                let gradient = CIFilter.radialGradient()
                gradient.center = center
                gradient.radius0 = 0
                gradient.radius1 = radius
                gradient.color0 = color
                gradient.color1 = CIColor(red: color.red, green: color.green, blue: color.blue, alpha: 0)
                guard let leakImage = gradient.outputImage?.cropped(to: extent) else { return current }
                let screen = CIFilter.screenBlendMode()
                screen.inputImage = leakImage
                screen.backgroundImage = current
                guard let out = screen.outputImage?.cropped(to: extent) else { return current }
                return dissolve(from: current, to: out, time: time)
            }

            let warm = CIColor(
                red: 1.0,
                green: 0.42,
                blue: 0.12,
                alpha: CGFloat(strength * 0.75)
            )
            current = leak(
                center: CGPoint(x: extent.maxX - extent.width * 0.08, y: extent.maxY - extent.height * 0.12),
                radius: longest * 0.72,
                color: warm,
                time: CGFloat(strength)
            )

            let soft = CIColor(
                red: 1.0,
                green: 0.55,
                blue: 0.35,
                alpha: CGFloat(strength * 0.45)
            )
            current = leak(
                center: CGPoint(x: extent.minX + extent.width * 0.05, y: extent.minY + extent.height * 0.10),
                radius: longest * 0.5,
                color: soft,
                time: CGFloat(strength * 0.7)
            )
        }

        // Organic film grain.
        if effects.grain > 0.001 {
            let tile = grainTileImage()
            let tiled = tileImage(tile, to: extent)
            let mono = CIFilter.colorControls()
            mono.inputImage = tiled
            mono.saturation = 0
            mono.contrast = 1.5
            mono.brightness = 0
            if let noise = mono.outputImage?.cropped(to: extent) {
                let blend = CIFilter.softLightBlendMode()
                blend.inputImage = noise
                blend.backgroundImage = current
                if let grainBlend = blend.outputImage?.cropped(to: extent) {
                    current = dissolve(from: current, to: grainBlend, time: CGFloat(min(0.85, effects.grain * 0.9)))
                }
            }
        }

        // Dust and scratches.
        if effects.dust > 0.001, let overlay = dustOverlay(extent: extent) {
            let blend = CIFilter.softLightBlendMode()
            blend.inputImage = overlay
            blend.backgroundImage = current
            if let out = blend.outputImage?.cropped(to: extent) {
                current = dissolve(from: current, to: out, time: CGFloat(min(0.9, effects.dust * 0.85)))
            }
        }

        return current.cropped(to: extent)
    }

    private func dissolve(from base: CIImage, to target: CIImage, time: CGFloat) -> CIImage {
        let filter = CIFilter.dissolveTransition()
        filter.inputImage = base
        filter.targetImage = target
        filter.time = Float(min(1, max(0, time)))
        return filter.outputImage ?? base
    }

    private func grainTileImage() -> CIImage {
        lock.lock()
        defer { lock.unlock() }
        if let existing = grainTile { return existing }

        let side = 384
        var pixels = [UInt8](repeating: 0, count: side * side * 4)
        var state: UInt64 = 0x9E3779B97F4A7C15
        func nextValue() -> UInt8 {
            state ^= state << 13
            state ^= state >> 7
            state ^= state << 17
            return UInt8((state >> 24) & 0xFF)
        }
        for index in 0..<(side * side) {
            let value = nextValue()
            let gray = UInt8(64 + (Int(value) * 128) / 255)
            pixels[index * 4] = gray
            pixels[index * 4 + 1] = gray
            pixels[index * 4 + 2] = gray
            pixels[index * 4 + 3] = 255
        }

        let fallback = CIImage(color: CIColor(red: 0.5, green: 0.5, blue: 0.5))
            .cropped(to: CGRect(x: 0, y: 0, width: side, height: side))
        let data = Data(pixels)
        guard let provider = CGDataProvider(data: data as CFData) else {
            grainTile = fallback
            return fallback
        }
        let cgImage = CGImage(
            width: side,
            height: side,
            bitsPerComponent: 8,
            bitsPerPixel: 32,
            bytesPerRow: side * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
            provider: provider,
            decode: nil,
            shouldInterpolate: false,
            intent: .defaultIntent
        )
        let image = cgImage.map { CIImage(cgImage: $0) } ?? fallback
        grainTile = image
        return image
    }

    private func tileImage(_ tile: CIImage, to extent: CGRect) -> CIImage {
        if let filter = CIFilter(name: "CIAffineTile") {
            filter.setValue(tile, forKey: kCIInputImageKey)
            filter.setValue(NSValue(cgAffineTransform: CGAffineTransform(translationX: extent.minX, y: extent.minY)), forKey: kCIInputTransformKey)
            if let out = filter.outputImage?.cropped(to: extent) {
                return out
            }
        }
        let scaleX = extent.width / max(1, tile.extent.width)
        let scaleY = extent.height / max(1, tile.extent.height)
        return tile
            .transformed(by: CGAffineTransform(scaleX: scaleX, y: scaleY).translatedBy(x: extent.minX, y: extent.minY))
            .cropped(to: extent)
    }

    private func dustOverlay(extent: CGRect) -> CIImage? {
        let width = Int(min(900, max(120, extent.width)))
        let height = Int(min(1200, max(120, extent.height)))
        let size = CGSize(width: width, height: height)
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        format.opaque = false

        var seed: UInt64 = 0xD1B54A32D192ED03
        func random() -> CGFloat {
            seed ^= seed << 13
            seed ^= seed >> 7
            seed ^= seed << 17
            return CGFloat((seed >> 33) & 0xFFFFFF) / CGFloat(0xFFFFFF)
        }

        let renderer = UIGraphicsImageRenderer(size: size, format: format)
        let image = renderer.image { ctx in
            let cg = ctx.cgContext
            for _ in 0..<90 {
                let x = random() * size.width
                let y = random() * size.height
                let radius = 0.6 + random() * 2.4
                let dark = random() > 0.4
                cg.setFillColor(dark ? UIColor(white: 0, alpha: 0.55).cgColor : UIColor(white: 1, alpha: 0.5).cgColor)
                cg.fillEllipse(in: CGRect(x: x, y: y, width: radius, height: radius))
            }
            for _ in 0..<6 {
                let x = random() * size.width
                let y0 = random() * size.height * 0.4
                let length = size.height * (0.15 + random() * 0.45)
                let bright = random() > 0.5
                cg.setStrokeColor(UIColor(white: bright ? 1 : 0, alpha: 0.35).cgColor)
                cg.setLineWidth(0.5 + random() * 1.2)
                cg.move(to: CGPoint(x: x, y: y0))
                cg.addLine(to: CGPoint(x: x + (random() - 0.5) * 14, y: y0 + length))
                cg.strokePath()
            }
        }
        guard let cgImage = image.cgImage else { return nil }
        let ciImage = CIImage(cgImage: cgImage)
        let scaleX = extent.width / CGFloat(max(1, width))
        let scaleY = extent.height / CGFloat(max(1, height))
        return ciImage
            .transformed(by: CGAffineTransform(scaleX: scaleX, y: scaleY))
            .transformed(by: CGAffineTransform(translationX: extent.minX, y: extent.minY))
            .cropped(to: extent)
    }

    // MARK: - Frame + date stamp

    private func composeFrame(cgImage: CGImage, settings: EditSettings) -> UIImage {
        // No border and no date stamp means a plain photo with no frame.
        if settings.frameThickness <= 0.001 && !settings.dateStamp {
            return UIImage(cgImage: cgImage, scale: 1, orientation: .up)
        }
        let imageWidth = CGFloat(cgImage.width)
        let imageHeight = CGFloat(cgImage.height)
        let shortSide = min(imageWidth, imageHeight)
        let style = settings.frameStyle
        let thickness = CGFloat(settings.frameThickness)
        let baseMargin = shortSide * (0.018 + thickness * 0.085)

        let topBottom: CGFloat
        let sides: CGFloat
        if style == .filmStrip {
            topBottom = shortSide * (0.055 + thickness * 0.10)
            sides = shortSide * (0.018 + thickness * 0.03)
        } else {
            topBottom = baseMargin
            sides = baseMargin
        }

        let outputSize = CGSize(width: imageWidth + sides * 2, height: imageHeight + topBottom * 2)
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: outputSize, format: format)
        let photo = UIImage(cgImage: cgImage, scale: 1, orientation: .up)
        let imageRect = CGRect(x: sides, y: topBottom, width: imageWidth, height: imageHeight)

        return renderer.image { ctx in
            let cg = ctx.cgContext
            switch style {
            case .white:
                UIColor(red: 0.985, green: 0.980, blue: 0.965, alpha: 1).setFill()
                cg.fill(CGRect(origin: .zero, size: outputSize))
            case .cream:
                UIColor(red: 0.957, green: 0.925, blue: 0.855, alpha: 1).setFill()
                cg.fill(CGRect(origin: .zero, size: outputSize))
            case .matteBlack:
                UIColor(red: 0.075, green: 0.075, blue: 0.080, alpha: 1).setFill()
                cg.fill(CGRect(origin: .zero, size: outputSize))
            case .filmStrip:
                UIColor(red: 0.055, green: 0.050, blue: 0.050, alpha: 1).setFill()
                cg.fill(CGRect(origin: .zero, size: outputSize))
                drawFilmStripDetails(size: outputSize, margin: topBottom, shortSide: shortSide)
            }
            photo.draw(in: imageRect)
            if settings.dateStamp {
                drawDateStamp(imageRect: imageRect, date: settings.date)
            }
        }
    }

    private func drawDateStamp(imageRect: CGRect, date: Date) {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "MMM dd yyyy"
        let text = formatter.string(from: date).uppercased() as NSString
        let fontSize = max(14, imageRect.width * 0.052)
        let font = UIFont.monospacedDigitSystemFont(ofSize: fontSize, weight: .semibold)
        let color = UIColor(red: 1.0, green: 0.62, blue: 0.16, alpha: 0.96)
        let shadow = NSShadow()
        shadow.shadowColor = UIColor(red: 1.0, green: 0.35, blue: 0.05, alpha: 0.85)
        shadow.shadowBlurRadius = fontSize * 0.45
        shadow.shadowOffset = .zero
        let attributes: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: color,
            .shadow: shadow,
            .kern: fontSize * 0.04
        ]
        let size = text.size(withAttributes: attributes)
        let point = CGPoint(
            x: imageRect.maxX - size.width - imageRect.width * 0.045,
            y: imageRect.maxY - size.height - imageRect.width * 0.045
        )
        text.draw(at: point, withAttributes: attributes)
    }

    private func drawFilmStripDetails(size: CGSize, margin: CGFloat, shortSide: CGFloat) {
        let holeWidth = shortSide * 0.035
        let holeHeight = max(6, margin * 0.32)
        let inset = margin * 0.22
        let spacing = holeWidth * 1.85

        let holeColor = UIColor(red: 0.90, green: 0.87, blue: 0.80, alpha: 0.92)
        holeColor.setFill()
        var x = inset
        while x + holeWidth < size.width - inset {
            let topRect = CGRect(x: x, y: inset, width: holeWidth, height: holeHeight)
            let bottomRect = CGRect(x: x, y: size.height - inset - holeHeight, width: holeWidth, height: holeHeight)
            UIBezierPath(roundedRect: topRect, cornerRadius: holeHeight * 0.22).fill()
            UIBezierPath(roundedRect: bottomRect, cornerRadius: holeHeight * 0.22).fill()
            x += spacing
        }

        let fontSize = max(8, margin * 0.24)
        let font = UIFont.monospacedSystemFont(ofSize: fontSize, weight: .bold)
        let attributes: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: UIColor(red: 1.0, green: 0.66, blue: 0.20, alpha: 0.9),
            .kern: 1.5
        ]
        ("FRAMED 400" as NSString).draw(
            at: CGPoint(x: inset, y: size.height - margin * 0.52),
            withAttributes: attributes
        )
        ("12A" as NSString).draw(
            at: CGPoint(x: size.width - inset - shortSide * 0.09, y: size.height - margin * 0.52),
            withAttributes: attributes
        )
    }
}
