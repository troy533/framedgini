import SwiftUI

/// Color states from SKILL.md:
/// - Neutral / Adjusting: warm amber + white
/// - Ready / Aligned (score >= 8): emerald green glow
enum CoachTheme {
    static let amber = Color(red: 1.00, green: 0.74, blue: 0.28)
    static let emerald = Color(red: 0.20, green: 0.90, blue: 0.55)
    static let ink = Color.black.opacity(0.28)

    static func accent(ready: Bool) -> Color {
        ready ? emerald : amber
    }
}
