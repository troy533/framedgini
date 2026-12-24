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

/// Analysis phase overlay split into two independent layers:
/// 1. A fixed target layer (outer brackets, target ring, dwell ring and status chip) anchored
///    to the analysis target coordinates. It has no drag gesture and no offset binding.
/// 2. A movable "+" reticle that follows the user's drag offset. The drag gesture and the
///    `.offset` modifier live only on this view.
struct ReticleOverlay: View {
    let targetCenter: CGPoint
    let reticleOffset: CGSize
    let progress: Double
    let inside: Bool
    let statusText: String
    let accent: Color
    let onDragChanged: (CGSize) -> Void
    let onDragEnded: (CGSize) -> Void
    let onDistanceChanged: (CGFloat) -> Void

    private let side: CGFloat = 88

    var body: some View {
        GeometryReader { geo in
            let w = max(1, geo.size.width)
            let h = max(1, geo.size.height)
            let hasSize = geo.size.width > 1 && geo.size.height > 1
            let targetPoint = CGPoint(x: targetCenter.x * w, y: targetCenter.y * h)
            let plusCenter = CGPoint(
                x: w / 2 + reticleOffset.width,
                y: h / 2 + reticleOffset.height
            )
            let dx = plusCenter.x - targetPoint.x
            let dy = plusCenter.y - targetPoint.y
            let distance = (dx * dx + dy * dy).squareRoot()
            let labelX = min(max(targetPoint.x, 110), max(110, w - 110))
            let labelY = min(targetPoint.y + side / 2 + 34, max(120, h - 190))
            let canvasSize = CGSize(width: w, height: h)

            ZStack(alignment: .topLeading) {
                fixedTargetLayer(
                    targetPoint: targetPoint,
                    labelPoint: CGPoint(x: labelX, y: labelY),
                    canvasSize: canvasSize
                )
                movablePlusLayer()
            }
            .frame(width: w, height: h, alignment: .topLeading)
            .coordinateSpace(.named("analysisSpace"))
            .onAppear {
                if hasSize {
                    onDistanceChanged(distance)
                }
            }
            .onChange(of: distance) { _, newDistance in
                if hasSize {
                    onDistanceChanged(newDistance)
                }
            }
        }
        .ignoresSafeArea()
    }

    /// Fixed target layer: anchored to the target point. No gesture, no offset.
    private func fixedTargetLayer(targetPoint: CGPoint, labelPoint: CGPoint, canvasSize: CGSize) -> some View {
        ZStack(alignment: .topLeading) {
            Circle()
                .fill((inside ? accent : Color.white).opacity(0.10))
                .frame(width: side + 26, height: side + 26)
                .position(targetPoint)

            Circle()
                .stroke(inside ? accent : Color.white.opacity(0.45), lineWidth: inside ? 2.6 : 1.4)
                .frame(width: side * 0.62, height: side * 0.62)
                .position(targetPoint)

            ReticleCorners()
                .stroke(inside ? accent : Color.white, style: StrokeStyle(lineWidth: 3.2, lineCap: .round, lineJoin: .round))
                .frame(width: side, height: side)
                .position(targetPoint)
                .shadow(color: .black.opacity(0.5), radius: 4, y: 1)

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
                    .font(Theme.rounded(12, weight: .bold))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .glassCapsule()
            .fixedSize(horizontal: true, vertical: false)
            .position(labelPoint)
        }
        .frame(width: canvasSize.width, height: canvasSize.height, alignment: .topLeading)
        .allowsHitTesting(false)
    }

    /// Movable "+" layer: the only view with a drag gesture and an offset.
    private func movablePlusLayer() -> some View {
        MovablePlusReticle(inside: inside, accent: accent)
            .frame(width: 64, height: 64)
            .contentShape(Rectangle())
            .offset(reticleOffset)
            .gesture(
                DragGesture(minimumDistance: 0, coordinateSpace: .named("analysisSpace"))
                    .onChanged { value in
                        onDragChanged(value.translation)
                    }
                    .onEnded { value in
                        onDragEnded(value.translation)
                    }
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
            .accessibilityHidden(true)
    }
}

/// The draggable "+" crosshair. Centered on the viewfinder center plus the drag offset.
struct MovablePlusReticle: View {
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
