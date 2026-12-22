import SwiftUI

/// Framed studio palette: dark-mode-first studio, warm cream cards, bright yellow accent.
enum Theme {
    static let studio = Color(red: 0.043, green: 0.043, blue: 0.051)
    static let studioElevated = Color(red: 0.094, green: 0.094, blue: 0.110)
    static let cream = Color(red: 0.957, green: 0.933, blue: 0.875)
    static let creamInk = Color(red: 0.090, green: 0.082, blue: 0.071)
    static let yellow = Color(red: 1.00, green: 0.84, blue: 0.04)
    static let amber = Color(red: 1.00, green: 0.62, blue: 0.12)
    static let emerald = Color(red: 0.22, green: 0.88, blue: 0.55)
    static let ink = Color.black.opacity(0.28)

    static func serif(_ size: CGFloat, weight: Font.Weight = .bold) -> Font {
        .system(size: size, weight: weight, design: .serif)
    }

    static func sans(_ size: CGFloat, weight: Font.Weight = .semibold) -> Font {
        .system(size: size, weight: weight, design: .default)
    }

    static func rounded(_ size: CGFloat, weight: Font.Weight = .bold) -> Font {
        .system(size: size, weight: weight, design: .rounded)
    }
}
