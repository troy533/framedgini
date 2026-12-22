import Foundation
import Photos
import UIKit

/// Saves captured photos straight to the iPhone Photo Library (add-only access).
enum PhotoSaver {
    enum SaveError: Error {
        case denied
        case failed
    }

    static func save(_ image: UIImage) async throws {
        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard status == .authorized || status == .limited else {
            throw SaveError.denied
        }

        do {
            try await PHPhotoLibrary.shared().performChanges {
                PHAssetChangeRequest.creationRequestForAsset(from: image)
            }
        } catch {
            throw SaveError.failed
        }
    }
}
