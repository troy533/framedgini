import SwiftUI

/// Glassmorphism HUD surface: ultraThinMaterial + dark tint + 1px white/15% hairline border.
struct GlassBackground: ViewModifier {
    let shape: AnyShape

    func body(content: Content) -> some View {
        content.background {
            ZStack {
                shape.fill(.ultraThinMaterial)
                shape.fill(CoachTheme.ink)
            }
            .overlay {
                shape.stroke(Color.white.opacity(0.15), lineWidth: 1)
            }
        }
    }
}

extension View {
    func glass<S: Shape>(_ shape: S) -> some View {
        modifier(GlassBackground(shape: AnyShape(shape)))
    }

    func glassCapsule() -> some View {
        glass(Capsule())
    }

    func glassRounded(_ radius: CGFloat = 22) -> some View {
        glass(RoundedRectangle(cornerRadius: radius, style: .continuous))
    }
}
