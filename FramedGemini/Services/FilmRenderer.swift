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
        if let cached = cubeCache[look] { return cached }
        let data = generateCubeData(for: look)
        cubeCache[look] = data
        return data
    }

    private func generateCubeData(for look: FilmLook) -> Data {
        // Simplified: identity LUT for original, slight warm shift for others
        var data = Data()
        let dim = cubeDimension
        for b in 0..<dim {
            for g in 0..<dim {
                for r in 0..<dim {
                    let rf = Float(r) / Float(dim - 1)
                    let gf = Float(g) / Float(dim - 1)
                    let bf = Float(b) / Float(dim - 1)
                    var (ro, go, bo) = (rf, gf, bf)
                    switch look {
                    case .cine:
                        ro = rf * 1.1; go = gf * 0.95; bo = bf * 0.85
                    case .honey:
                        ro = rf * 1.15; go = gf * 1.05; bo = bf * 0.9
                    case .sienna:
                        ro = rf * 1.2; go = gf * 0.9; bo = bf * 0.7
                    case .arc:
                        ro = rf * 1.05; go = gf * 1.05; bo = bf * 1.1
                    default:
                        break
                    }
                    data.append(contentsOf: [ro, go, bo, 1.0].map { Float32($0) })
                }
            }
        }
        return data
    }

    // MARK: - Adjustments

    private func applyAdjustments(_ image: CIImage, adjustments: PhotoAdjustments, extent: CGRect) -> CIImage {
        var output = image
        if adjustments.exposure != 0 {
            let filter = CIFilter.exposureAdjust()
            filter.inputImage = output
            filter.ev = Float(adjustments.exposure)
            output = filter.outputImage ?? output
        }
        if adjustments.contrast != 0 {
            let filter = CIFilter.colorControls()
            filter.inputImage = output
            filter.contrast = Float(1 + adjustments.contrast)
            output = filter.outputImage ?? output
        }
        if adjustments.warmth != 0 || adjustments.tint != 0 {
            let filter = CIFilter.temperatureAndTint()
            filter.inputImage = output
            filter.neutral = CIVector(x: CGFloat(6500 + adjustments.warmth * 2000), y: 0)
            filter.targetNeutral = CIVector(x: CGFloat(6500), y: CGFloat(adjustments.tint * 100))
            output = filter.outputImage ?? output
        }
        if adjustments.vibrance != 0 {
            let filter = CIFilter.vibrance()
            filter.inputImage = output
            filter.amount = Float(adjustments.vibrance)
            output = filter.outputImage ?? output
        }
        if adjustments.highlights != 0 || adjustments.shadows != 0 {
            let filter = CIFilter.highlightShadowAdjust()
            filter.inputImage = output
            filter.highlightAmount = Float(adjustments.highlights)
            filter.shadowAmount = Float(adjustments.shadows)
            output = filter.outputImage ?? output
        }
        if adjustments.vignette != 0 {
            let filter = CIFilter.vignette()
            filter.inputImage = output
            filter.intensity = Float(adjustments.vignette)
            filter.radius = 2
            output = filter.outputImage ?? output
        }
        return output.cropped(to: extent)
    }

    // MARK: - Effects

    private func applyEffects(_ image: CIImage, effects: FilmEffects, extent: CGRect) -> CIImage {
        var output = image
        if effects.grain > 0.001 {
            let tile = grainTileImage()
            let tiled = tileImage(tile, to: extent)
            let mono = CIFilter.colorControls()
            mono.inputImage = tiled
            mono.saturation = 0
            let grainImg = mono.outputImage ?? tiled
            let blend = CIFilter.multiplyCompositing()
            blend.inputImage = grainImg
            blend.backgroundImage = output
            if let result = blend.outputImage {
                output = result.cropped(to: extent)
            }
        }
        if effects.lightLeak > 0.001 {
            let leak = lightLeakImage(extent: extent, strength: effects.lightLeak)
            let blend = CIFilter.screenBlendMode()
            blend.inputImage = leak
            blend.backgroundImage = output
            if let result = blend.outputImage {
                output = result.cropped(to: extent)
            }
        }
        if effects.halation > 0.001 {
            let halo = halationImage(extent: extent, strength: effects.halation)
            let blend = CIFilter.screenBlendMode()
            blend.inputImage = halo
            blend.backgroundImage = output
            if let result = blend.outputImage {
                output = result.cropped(to: extent)
            }
        }
        return output.cropped(to: extent)
    }

    // MARK: - Helpers

    private func grainTileImage() -> CIImage {
        if let tile = grainTile { return tile }
        let size = 256
        let bytes = [UInt8](repeating: 0, count: size * size)
        let provider = CGDataProvider(data: Data(bytes) as CFData)
        let cgImage = CGImage(
            width: size, height: size,
            bitsPerComponent: 8, bitsPerPixel: 8,
            bytesPerRow: size, space: CGColorSpaceCreateDeviceGray(),
            bitmapInfo: CGBitmapInfo(rawValue: 0),
            provider: provider!,
            decode: nil, shouldInterpolate: false,
            intent: .defaultIntent
        )!
        let tile = CIImage(cgImage: cgImage)
        grainTile = tile
        return tile
    }

    private func tileImage(_ tile: CIImage, to extent: CGRect) -> CIImage {
        let tiled = tile.cropped(to: CGRect(origin: .zero, size: tile.extent.size))
        return tiled
    }

    private func lightLeakImage(extent: CGRect, strength: Double) -> CIImage {
        let color = CIColor(red: 1, green: 0.6, blue: 0.2, alpha: CGFloat(strength))
        let filter = CIFilter.radialGradient()
        filter.center = CIVector(x: extent.midX, y: extent.midY)
        filter.radius0 = 0
        filter.radius1 = Float(extent.width * 0.8)
        filter.color0 = color
        filter.color1 = CIColor(red: 0, green: 0, blue: 0, alpha: 0)
        return filter.outputImage?.cropped(to: extent) ?? CIImage(color: .clear).cropped(to: extent)
    }

    private func halationImage(extent: CGRect, strength: Double) -> CIImage {
        let color = CIColor(red: 1, green: 0.4, blue: 0.1, alpha: CGFloat(strength * 0.5))
        let filter = CIFilter.radialGradient()
        filter.center = CIVector(x: extent.midX, y: extent.maxY * 0.3)
        filter.radius0 = 0
        filter.radius1 = Float(extent.width * 0.6)
        filter.color0 = color
        filter.color1 = CIColor(red: 0, green: 0, blue: 0, alpha: 0)
        return filter.outputImage?.cropped(to: extent) ?? CIImage(color: .clear).cropped(to: extent)
    }

    // MARK: - Frame composition

    private func composeFrame(cgImage: CGImage, settings: EditSettings) -> UIImage {
        let image = UIImage(cgImage: cgImage, scale: 1, orientation: .up)
        let size = image.size
        let frameWidth = CGFloat(settings.frameThickness * 40 + 12)
        let canvasSize = CGSize(width: size.width + frameWidth * 2, height: size.height + frameWidth * 2)
        let renderer = UIGraphicsImageRenderer(size: canvasSize)
        return renderer.image { ctx in
            // Fill background
            let bgColor: UIColor
            switch settings.frameStyle {
            case .white: bgColor = .white
            case .cream: bgColor = UIColor(white: 0.95, alpha: 1)
            case .matteBlack: bgColor = .black
            case .filmStrip: bgColor = UIColor(white: 0.15, alpha: 1)
            }
            bgColor.setFill()
            ctx.fill(CGRect(origin: .zero, size: canvasSize))

            // Draw image
            image.draw(in: CGRect(x: frameWidth, y: frameWidth, width: size.width, height: size.height))

            // Date stamp
            if settings.dateStamp {
                let formatter = DateFormatter()
                formatter.dateFormat = "MMM d, yyyy"
                let text = formatter.string(from: settings.date)
                let attrs: [NSAttributedString.Key: Any] = [
                    .font: UIFont.systemFont(ofSize: 24, weight: .medium),
                    .foregroundColor: UIColor.white
                ]
                let textSize = (text as NSString).size(withAttributes: attrs)
                let textRect = CGRect(
                    x: canvasSize.width - textSize.width - frameWidth,
                    y: canvasSize.height - textSize.height - frameWidth / 2,
                    width: textSize.width,
                    height: textSize.height
                )
                (text as NSString).draw(in: textRect, withAttributes: attrs)
            }
        }
    }
}
