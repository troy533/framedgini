import UIKit

/// Convenience overload used by the editor's "Save Original (Plain Photo)" flow.
extension PhotoSaver {
    static func save(image: UIImage) async throws {
        try await save(image: image, log: nil)
    }
}
