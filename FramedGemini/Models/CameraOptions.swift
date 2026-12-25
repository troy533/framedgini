import Foundation
import UIKit

/// Camera aspect ratios and captured shot model.
enum CameraAspectRatio: String, CaseIterable, Identifiable, Codable, Hashable {
    case portrait34 = "3:4"
    case landscape43 = "4:3"
    case square = "1:1"
    case wide = "16:9"

    var id: String { rawValue }

    /// Width / height ratio for cropping captured photos.
    var ratio: CGFloat {
        switch self {
        case .portrait34: return 3.0 / 4.0
        case .landscape43: return 4.0 / 3.0
        case .square: return 1
        case .wide: return 16.0 / 9.0
        }
    }

    static func parse(_ text: String) -> CameraAspectRatio? {
        let normalized = text.lowercased().replacingOccurrences(of: " ", with: "")
        for aspect in CameraAspectRatio.allCases {
            if aspect.rawValue.lowercased() == normalized { return aspect }
        }
        if normalized.contains("3:4") || normalized.contains("3x4") { return .portrait34 }
        if normalized.contains("4:3") || normalized.contains("4x3") { return .landscape43 }
        if normalized.contains("1:1") || normalized.contains("square") { return .square }
        if normalized.contains("16:9") || normalized.contains("wide") { return .wide }
        return nil
    }
}

struct CapturedShot: Identifiable, Hashable {
    let id = UUID()
    var fullImage: UIImage
    var framedImage: UIImage
    var framingRect: CGRect
    var viewAspect: CGFloat
    var aspect: CameraAspectRatio
    var captureDate: Date

    static func == (lhs: CapturedShot, rhs: CapturedShot) -> Bool {
        lhs.id == rhs.id
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }
}
