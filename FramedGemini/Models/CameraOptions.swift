import Foundation
import UIKit

// MARK: - Aspect ratio

enum CameraAspectRatio: String, CaseIterable, Identifiable, Hashable {
    case portrait34 = "3:4"
    case landscape43 = "4:3"
    case wide169 = "16:9"
    case square = "1:1"

    var id: String { rawValue }

    /// Width divided by height for the final crop.
    var ratio: CGFloat {
        switch self {
        case .portrait34: return 3.0 / 4.0
        case .landscape43: return 4.0 / 3.0
        case .wide169: return 16.0 / 9.0
        case .square: return 1.0
        }
    }
}

// MARK: - Framing mode

enum FramingMode: String, CaseIterable, Identifiable, Hashable {
    case manual = "Manual"
    case auto = "Auto AI"

    var id: String { rawValue }
}

// MARK: - Captured photo

struct CapturedShot: Identifiable {
    let id = UUID()
    /// Full frame cropped to the selected aspect ratio.
    let fullImage: UIImage
    /// Crop from inside the framing box, matching the live "What Framed sees" preview.
    let framedImage: UIImage
    let framingRect: CGRect
    let viewAspect: CGFloat
    let aspect: CameraAspectRatio
    let captureDate: Date
}
