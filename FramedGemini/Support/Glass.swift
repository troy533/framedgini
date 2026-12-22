import SwiftUI

/// Glassmorphism HUD surface: ultraThinMaterial + dark tint + 1px white hairline border.
struct GlassBackground: ViewModifier {
    let shape: AnyShape
    var tint: Color = Theme.ink
    var strokeOpacity: Double = 0.16

    func body(content: Content) -> some View {
        content.background {
            ZStack {
                shape.fill(.ultraThinMaterial)
                shape.fill(tint)
            }
            .overlay {
                shape.stroke(Color.white.opacity(strokeOpacity), lineWidth: 1)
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

/// Thin rule-of-thirds grid over the live viewfinder.
struct GridLines: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        for index in 1...2 {
            let x = rect.minX + rect.width * CGFloat(index) / 3
            path.move(to: CGPoint(x: x, y: rect.minY))
            path.addLine(to: CGPoint(x: x, y: rect.maxY))
            let y = rect.minY + rect.height * CGFloat(index) / 3
            path.move(to: CGPoint(x: rect.minX, y: y))
            path.addLine(to: CGPoint(x: rect.maxX, y: y))
        }
        return path
    }
}
