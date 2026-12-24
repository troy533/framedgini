import SwiftUI

/// Corner brackets for the compact target reticle.
struct ReticleCorners: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let length = rect.width * 0.24
        let inset: CGFloat = 1
        let minX = rect.minX + inset
        let maxX = rect.maxX - inset
        let minY = rect.minY + inset
        let maxY = rect.maxY - inset

        // Top-left
        path.move(to: CGPoint(x: minX, y: minY + length))
        path.addLine(to: CGPoint(x: minX, y: minY))
        path.addLine(to: CGPoint(x: minX + length, y: minY))
        // Top-right
        path.move(to: CGPoint(x: maxX - length, y: minY))
        path.addLine(to: CGPoint(x: maxX, y: minY))
        path.addLine(to: CGPoint(x: maxX, y: minY + length))
        // Bottom-right
        path.move(to: CGPoint(x: maxX, y: maxY - length))
        path.addLine(to: CGPoint(x: maxX, y: maxY))
        path.addLine(to: CGPoint(x: maxX - length, y: maxY))
        // Bottom-left
        path.move(to: CGPoint(x: minX + length, y: maxY))
        path.addLine(to: CGPoint(x: minX, y: maxY))
        path.addLine(to: CGPoint(x: minX, y: maxY - length))
        return path
    }
}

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

/// Analysis overlay with two fixed layers:
/// 1. The fixed center "+" aim reticle.
/// 2. A fixed target framing box + center dot at the detected composition anchor.
/// Neither layer has a drag gesture or an offset.
struct ReticleOverlay: View {
    let targetCenter: CGPoint
    let showTarget: Bool
    let progress: Double
    let inside: Bool
    let statusText: String
    let accent: Color

    /// Size of the fixed target box in points.
    static let targetSide: CGFloat = 88
    /// Extra edge tolerance for the center + to count as inside the box.
    static let hitTolerance: CGFloat = 10
    /// Radius around the target box center that counts as aligned with the box.
    static let lockRadius: CGFloat = targetSide / 2 + hitTolerance

    private var side: CGFloat { Self.targetSide }

    var body: some View {
        GeometryReader { geo in
            let w = max(1, geo.size.width)
            let h = max(1, geo.size.height)
            let centerPoint = CGPoint(x: w / 2, y: h / 2)
            let targetPoint = CGPoint(x: targetCenter.x * w, y: targetCenter.y * h)
            let labelX = min(max(targetPoint.x, 110), max(110, w - 110))
            let labelY = min(targetPoint.y + side / 2 + 34, max(120, h - 190))
            let canvasSize = CGSize(width: w, height: h)

            ZStack(alignment: .topLeading) {
                if showTarget {
                    fixedTargetLayer(
                        targetPoint: targetPoint,
                        labelPoint: CGPoint(x: labelX, y: labelY),
                        canvasSize: canvasSize
                    )
                }
                CenterAimReticle(inside: inside, accent: accent)
                    .frame(width: 64, height: 64)
                    .position(centerPoint)
            }
            .frame(width: w, height: h, alignment: .topLeading)
            .coordinateSpace(.named("analysisSpace"))
        }
        .ignoresSafeArea()
    }

    /// Fixed target layer: box, center dot, dwell ring and status chip. No gesture, no offset.
    /// The yellow box stays visible for the whole analysis session until lock or cancel.
    /// The LOCKED label shows only while `inside` is true.
    private func fixedTargetLayer(targetPoint: CGPoint, labelPoint: CGPoint, canvasSize: CGSize) -> some View {
        ZStack(alignment: .topLeading) {
            Circle()
                .fill(accent.opacity(inside ? 0.16 : 0.10))
                .frame(width: side + 26, height: side + 26)
                .position(targetPoint)

            Circle()
                .stroke(accent.opacity(inside ? 1 : 0.6), lineWidth: inside ? 2.6 : 1.4)
                .frame(width: side * 0.62, height: side * 0.62)
                .position(targetPoint)

            ReticleCorners()
                .stroke(accent, style: StrokeStyle(lineWidth: inside ? 3.6 : 3.2, lineCap: .round, lineJoin: .round))
                .frame(width: side, height: side)
                .position(targetPoint)
                .shadow(color: .black.opacity(0.5), radius: 4, y: 1)

            Circle()
                .fill(accent)
                .frame(width: inside ? 12 : 10, height: inside ? 12 : 10)
                .position(targetPoint)
                .shadow(color: .black.opacity(0.55), radius: 3, y: 1)

            Circle()
                .stroke(Color.white.opacity(0.22), lineWidth: 3)
                .frame(width: 54, height: 54)
                .position(targetPoint)
            Circle()
                .trim(from: 0, to: CGFloat(max(0.001, min(1, progress))))
                .stroke(accent, style: StrokeStyle(lineWidth: 3.6, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .frame(width: 54, height: 54)
                .position(targetPoint)
                .opacity(progress > 0.001 ? 1 : 0)

            VStack(spacing: 2) {
                if inside {
                    Text("LOCKED")
                        .font(Theme.rounded(9, weight: .heavy))
                        .tracking(0.8)
                        .foregroundStyle(accent)
                }
                Text(statusText)
                    .font(Theme.rounded(10, weight: .heavy))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .glassCapsule()
            }
            .position(x: labelPoint.x, y: labelPoint.y)
        }
        .frame(width: canvasSize.width, height: canvasSize.height, alignment: .topLeading)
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

                cornerHandle(at: CGPoint(x: box.maxX, y: box.maxY))
            }
            .frame(width: w, height: h, alignment: .topLeading)
        }
        .ignoresSafeArea()
    }

    private func cornerHandle(at point: CGPoint) -> some View {
        Circle()
            .fill(accent)
            .frame(width: 24, height: 24)
            .overlay(Circle().stroke(Color.white, lineWidth: 2))
            .position(point)
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        if cornerStart == nil {
                            cornerStart = (.bottomRight, rect)
                        }
                        guard let start = cornerStart else { return }
                        let dx = value.translation.width
                        let dy = value.translation.height
                        let geo = value.location
                        _ = geo
                        let minSize: CGFloat = 0.12
                        let low: CGFloat = 0.02
                        let high: CGFloat = 0.98
                        var minX = start.rect.minX
                        var maxX = start.rect.maxX
                        var minY = start.rect.minY
                        var maxY = start.rect.maxY
                        maxX = max(min(high, start.rect.maxX + dx / max(1, UIScreen.main.bounds.width)), minX + minSize)
                        maxY = max(min(high, start.rect.maxY + dy / max(1, UIScreen.main.bounds.height)), minY + minSize)
                        rect = CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
                    }
                    .onEnded { _ in
                        cornerStart = nil
                        onRelease?()
                    }
            )
    }
}

/// One subject label bubble with a leader line pointing at its subject.
struct SubjectLabelBubble: View {
    let subject: SceneSubject
    let anchor: CGPoint
    let tip: CGPoint
    let accent: Color

    var body: some View {
        ZStack(alignment: .topLeading) {
            Path { path in
                path.move(to: anchor)
                path.addLine(to: tip)
            }
            .stroke(accent.opacity(0.9), lineWidth: 1.4)

            Circle()
                .fill(accent)
                .frame(width: 7, height: 7)
                .position(anchor)

            Circle()
                .stroke(accent, lineWidth: 1.4)
                .frame(width: 7, height: 7)
                .position(tip)

            VStack(alignment: .leading, spacing: 1) {
                Text(subject.label.uppercased())
                    .font(Theme.rounded(9, weight: .heavy))
                    .tracking(0.5)
                    .foregroundStyle(accent)
                    .lineLimit(1)
                if !subject.leaderCue.isEmpty {
                    Text(subject.leaderCue)
                        .font(Theme.sans(8, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.85))
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, 7)
            .padding(.vertical, 4)
            .glassRounded(8)
            .fixedSize()
            .position(x: tip.x, y: tip.y - 15)
        }
    }
}

/// Shows AI detected subjects with concise labels, leader lines and direction cues.
struct SubjectLabelsOverlay: View {
    let subjects: [SceneSubject]
    let viewSize: CGSize
    let accent: Color
    var maxCount: Int = 3

    var body: some View {
        let w = max(1, viewSize.width)
        let h = max(1, viewSize.height)
        ZStack(alignment: .topLeading) {
            ForEach(Array(subjects.prefix(maxCount))) { subject in
                let rect = subject.rect.cgRect
                let anchor = CGPoint(x: rect.midX * w, y: rect.midY * h)
                let offsetX: CGFloat = rect.midX > 0.52 ? -64 : 64
                let offsetY: CGFloat = rect.midY > 0.5 ? -42 : 42
                let tip = CGPoint(
                    x: min(max(anchor.x + offsetX, 64), max(64, w - 64)),
                    y: min(max(anchor.y + offsetY, 130), max(130, h - 190))
                )
                SubjectLabelBubble(subject: subject, anchor: anchor, tip: tip, accent: accent)
            }
        }
        .frame(width: w, height: h, alignment: .topLeading)
        .allowsHitTesting(false)
    }
}
