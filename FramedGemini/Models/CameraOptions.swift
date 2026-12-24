import Foundation
import UIKit

/// Camera aspect ratios and captured shot model.
enum CameraAspectRatio: String, CaseIterable, Identifiable, Codable {
    case portrait34 = "3:4"
    case landscape43 = "4:3"
    case square = "1:1"
    case wide = "16:9"

    var id: String { rawValue }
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
