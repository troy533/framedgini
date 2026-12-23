import Foundation
import Photos
import UIKit
import ImageIO
import UniformTypeIdentifiers

/// Saves captured photos straight to the iPhone Photo Library (add-only access).
/// Optionally embeds the film log (caption, tags, mood, note) into the JPEG metadata.
enum PhotoSaver {
    enum SaveError: Error {
        case denied
        case failed
        case encoding
    }

    static func save(_ image: UIImage) async throws {
        try await save(image: image, log: nil)
    }

    static func save(image: UIImage, log: FilmLogEntry?) async throws {
        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard status == .authorized || status == .limited else {
            throw SaveError.denied
        }
        guard let data = jpegData(image: image, log: log) else {
            throw SaveError.encoding
        }
        let filename = "Framed-\(Int(Date().timeIntervalSince1970)).jpg"
        do {
            try await PHPhotoLibrary.shared().performChanges {
                let request = PHAssetCreationRequest.forAsset()
                let options = PHAssetResourceCreationOptions()
                options.uniformTypeIdentifier = UTType.jpeg.identifier
                options.originalFilename = filename
                request.addResource(with: .photo, data: data, options: options)
            }
        } catch {
            throw SaveError.failed
        }
    }

    /// JPEG data with film log fields written into TIFF/EXIF metadata.
    static func jpegData(image: UIImage, log: FilmLogEntry?) -> Data? {
        let upright = image.normalizedUp()
        guard let cg = upright.cgImage else {
            return image.jpegData(compressionQuality: 0.95)
        }
        let output = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(
            output,
            UTType.jpeg.identifier as CFString,
            1,
            nil
        ) else {
            return image.jpegData(compressionQuality: 0.95)
        }

        var properties: [CFString: Any] = [
            kCGImageDestinationLossyCompressionQuality: 0.95
        ]
        if let log {
            let text = log.metadataText
            properties[kCGImagePropertyTIFFDictionary] = [
                kCGImagePropertyTIFFImageDescription: text,
                kCGImagePropertyTIFFSoftware: "FramedGemini"
            ] as [CFString: Any]
            properties[kCGImagePropertyExifDictionary] = [
                kCGImagePropertyExifUserComment: text
            ] as [CFString: Any]
        }

        CGImageDestinationAddImage(destination, cg, properties as CFDictionary)
        guard CGImageDestinationFinalize(destination) else {
            return image.jpegData(compressionQuality: 0.95)
        }
        return output as Data
    }
}
