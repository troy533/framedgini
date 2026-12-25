import SwiftUI

/// Fixed center "+" reticle. It always sits at the exact center of the viewfinder and has
/// no drag gesture and no offset binding.
struct CenterAimReticle: View {
    let inside: Bool
    let accent: Color

    var body: some View {
        ZStack {
            Circle()
                .stroke(Color.white.opacity(inside ? 0.4 : 0.18), lineWidth: 1)
                .frame(width: 56, height: 56)
            Capsule()
                .fill(inside ? accent : Color.white)
                .frame(width: 34, height: 2.4)
            Capsule()
                .fill(inside ? accent : Color.white)
                .frame(width: 2.4, height: 34)
            Circle()
                .fill(inside ? accent : Color.white)
                .frame(width: 8, height: 8)
        }
        .frame(width: 64, height: 64)
        .shadow(color: .black.opacity(0.45), radius: 4, y: 1)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

// MARK: - Aim guidance

/// Direction from the center reticle to the target, in screen terms.
enum AimDirection: Equatable {
    case left, right, up, down

    var label: String {
        switch self {
        case .left: return "Move left"
        case .right: return "Move right"
        case .up: return "Move up"
        case .down: return "Move down"
        }
    }

    var icon: String {
        switch self {
        case .left: return "arrow.left"
        case.right: return "arrow.right"
        case .up: return "arrow.up"
        case .down: return "arrow.down"
        }
    }
}

/// Shared math for the aiming guidance. Offsets are relative to the center reticle and
/// are corrected for the view aspect, so the tolerance is the same in points everywhere.
enum AimGuidanceState {
    /// Target center minus the reticle center, in units of view width.
    /// `zoom` magnifies the offset the same way the camera zoom magnifies the target.
    static func offset(target: CGPoint, zoom: CGFloat, viewAspect: CGFloat) -> CGVector {
        let z = max(1, zoom)
        let dx = (target.x - 0.5) * z
        let dy = (target.y - 0.5) * z / max(0.2, viewAspect)
        return CGVector(dx: dx, dy: dy)
    }

    /// Distance from the center reticle to the target, in units of view width.
    static func distance(target: CGPoint, zoom: CGFloat, viewAspect: CGFloat) -> CGFloat {
        let o = offset(target: target, zoom: zoom, viewAspect: viewAspect)
        return hypot(o.dx, o.dy)
    }

    /// True when the target sits inside the center reticle ring.
    static func isAligned(target: CGPoint, zoom: CGFloat, viewAspect: CGFloat, tolerance: CGFloat = 0.075) -> Bool {
        distance(target: target, zoom: zoom, viewAspect: viewAspect) < tolerance
    }

    /// Alignment progress for the reticle ring: 0 when far, 1 when aligned.
    static func closeness(target: CGPoint, zoom: CGFloat, viewAspect: CGFloat)-> CGFloat {
        let d = distance(target: target, zoom: zoom, viewAspect: viewAspect)
        let tolerance: CGFloat = 0.075
        if d <= tolerance { return 1 }
        let far: CGFloat = 0.42
        let span = max(0.0001, far - tolerance)
        return max(0, min(1, 1 - (d - tolerance) / span))
    }

    /// Dominant axis toward the target. Nil when aligned.
    static func direction(target: CGPoint, zoom: CGFloat, viewAspect: CGFloat) -> AimDirection? {
        guard !isAligned(target: target, zoom: zoom, viewAspect: viewAspect) else { return nil }
        let o = offset(target: target, zoom: zoom, viewAspect: viewAspect)
        if abs(o.dx) >= abs(o.dy) {
            return o.dx >= 0 ? .right : .left
        }
        return o.dy >= 0 ? .down : .up
    }
}

/// Thin ring around the center reticle that fills as the target gets closer.
/// It completes in emerald when the green "+" is aligned with the target.
struct AlignmentRing: View {
    let progress: CGFloat
    let aligned: Bool
    let accent: Color

    var body: some View {
        ZStack {
            Circle()
                .stroke(Color.white.opacity(0.20), lineWidth: 2)
            Circle()
                .trim(from: 0, to: max(0.002, min(1, progress)))
                .stroke(aligned ? accent : Color.white.opacity(0.9), style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        .frame(width: 76, height:76)
        .animation(.easeOut(duration: 0.18), value: progress)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Single soft chevron that sits near the edge of the viewfinder and points toward the target.
struct EdgeAimChevron: View {
    let angle: CGFloat
    let accent: Color

    var body: some View {
        ZStack {
            Circle()
                .fill(Color.black.opacity(0.30))
                .frame(width: 36, height: 36)
            Circle()
                .stroke(accent.opacity(0.65), lineWidth: 1.2)
                .frame(width: 36, height: 36)
            Image(systemName: "chevron.right")
                .font(.system(size: 16, weight: .heavy))
                .foregroundStyle(.white)
                .rotationEffect(.radians(Double(angle)))
        }
        .shadow(color: .black.opacity(0.35), radius: 5, y: 2)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Live aiming guidance for the sizing and lock phases. It tracks the target center
/// relative to the center reticle and draws one subtle chevron near the edge toward the
/// target. There is no badge over the viewfinder; the plain "Move left/right/up/down"
/// text lives in the bottom hint capsule. No background detections are drawn.
struct AimGuidanceOverlay: View {
    let targetCenter: CGPoint
    let zoom: CGFloat
    let viewAspect: CGFloat
    var accent: Color = Theme.yellow
    var active: Bool = true

    var body: some View {
        GeometryReader { geo in
            let w = max(1, geo.size.width)
            let h = max(1, geo.size.height)
            let center = CGPoint(x: w / 2, y: h / 2)
            let offset = AimGuidanceState.offset(target: targetCenter, zoom: zoom, viewAspect: viewAspect)
            let aligned = AimGuidanceState.isAligned(target: targetCenter, zoom: zoom, viewAspect: viewAspect)

            if active && !aligned {
                let length = max(0.0001, hypot(offset.dx, offset.dy))
                let radius = min(w, h) * 0.40
                let pos = CGPoint(
                    x: center.x + offset.dx / length * radius,
                    y: center.y + offset.dy / length * radius
                )
                EdgeAimChevron(angle: atan2(offset.dy, offset.dx), accent: accent)
                    .position(pos)
                    .frame(width: w, height: h)
                    .animation(.easeOut(duration: 0.2), value: aligned)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
        .ignoresSafeArea()
    }
}

/// Fixed (non-interactive) target box shown after lock. Anchored at lock time and
/// never re-projected from camera motion.
struct FixedTargetBox: View {
    let rect: CGRect
    let accent: Color

    var body: some View {
        GeometryReader { geo in
            let w = max(1, geo.size.width)
            let h = max(1, geo.size.height)
            let box = CGRect(
                x: rect.minX * w,
                y: rect.minY * h,
                width: rect.width * w,
                height: rect.height * h
            )
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(accent, lineWidth: 2)
                .frame(width: box.width, height: box.height)
                .position(x: box.midX, y: box.midY)
            Circle()
                .fill(accent)
                .frame(width: 8, height: 8)
                .position(x: box.midX, y: box.midY)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }
}

/// Target box overlay with a single bottom-right resize handle.
struct TargetBoxOverlay: View {
    @Binding var rect: CGRect
    let aligned: Bool
    let accent: Color
    var onRelease: (() -> Void)?

    @State private var cornerStart: (corner: Corner, rect: CGRect)?

    private enum Corner { case bottomRight }

    var body: some View {
        GeometryReader { geo in
            let w = max(1, geo.size.width)
            let h = max(1, geo.size.height)
            let box = CGRect(
                x: rect.minX * w,
                y: rect.minY * h,
                width: rect.width * w,
                height: rect.height * h
            )

            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(accent, lineWidth: aligned ? 3 : 2)
                    .frame(width: box.width, height: box.height)
                    .position(x: box.midX, y: box.midY)

                Circle()
                    .fill(accent)
                    .frame(width: 10, height: 10)
                    .position(x: box.midX, y: box.midY)

                cornerHandle(at: CGPoint(x: box.maxX, y: box.maxY), canvas: CGSize(width: w, height: h))
            }
            .frame(width: w, height: h, alignment: .topLeading)
            .allowsHitTesting(false)
        }
        .ignoresSafeArea()
    }

    private func cornerHandle(at point: CGPoint, canvas: CGSize) -> some View {
        Circle()
            .fill(accent)
            .frame(width: 24, height: 24)
            .overlay(Circle().stroke(Color.white, lineWidth: 2))
            .padding(10)
            .contentShape(Circle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        if cornerStart == nil {
                            cornerStart = (.bottomRight, rect)
                        }
                        guard let start = cornerStart else { return }
                        let dx = value.translation.width
                        let dy = value.translation.height
                        let minSize: CGFloat = 0.12
                        let high: CGFloat = 0.98
                        let minX = start.rect.minX
                        let minY = start.rect.minY
                        let maxX = max(min(high, start.rect.maxX + dx / max(1, canvas.width)), minX + minSize)
                        let maxY = max(min(high, start.rect.maxY + dy / max(1, canvas.height)), minY + minSize)
                        rect = CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
                    }
                    .onEnded { _ in
                        cornerStart = nil
                        onRelease?()
                    }
            )
            .position(point)
            .allowsHitTesting(true)
    }
}
