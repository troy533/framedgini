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

    /// Parses loose text such as "3:4", "portrait", "wide" or "square".
    static func parse(_ text: String) -> CameraAspectRatio? {
        let cleaned = text
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: "x", with: ":")
            .replacingOccurrences(of: "X", with: ":")
            .replacingOccurrences(of: "/", with: ":")
        if let direct = CameraAspectRatio(rawValue: cleaned) { return direct }
        switch cleaned.lowercased() {
        case "portrait", "34": return .portrait34
        case "landscape", "43": return .landscape43
        case "wide", "cinematic", "169": return .wide169
        case "square", "11": return .square
        default: return nil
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
