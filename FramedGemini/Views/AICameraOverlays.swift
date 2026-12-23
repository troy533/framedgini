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

/// Analysis phase overlay: a small target reticle in the scene, a fixed center crosshair
/// (where the camera is aimed) and a dwell ring that fills while the center stays inside.
struct ReticleOverlay: View {
    let center: CGPoint
    let viewSize: CGSize
    let progress: Double
    let inside: Bool
    let subjectLabels: [String]
    let statusText: String
    let accent: Color

    private let side: CGFloat = 88

    var body: some View {
        let w = max(1, viewSize.width)
        let h = max(1, viewSize.height)
        let point = CGPoint(x: center.x * w, y: center.y * h)
        let safeLabelX = min(max(point.x, 110), max(110, w - 110))
        let safeLabelY = min(point.y + side / 2 + 34, max(120, h - 190))

        ZStack(alignment: .topLeading) {
            // Fixed aim point: screen center.
            Path { path in
                let c = CGPoint(x: w / 2, y: h / 2)
                path.move(to: CGPoint(x: c.x - 15, y: c.y))
                path.addLine(to: CGPoint(x: c.x - 5, y: c.y))
                path.move(to: CGPoint(x: c.x + 5, y: c.y))
                path.addLine(to: CGPoint(x: c.x + 15, y: c.y))
                path.move(to: CGPoint(x: c.x, y: c.y - 15))
                path.addLine(to: CGPoint(x: c.x, y: c.y - 5))
                path.move(to: CGPoint(x: c.x, y: c.y + 5))
                path.addLine(to: CGPoint(x: c.x, y: c.y + 15))
            }
            .stroke(Color.white.opacity(0.9), style: StrokeStyle(lineWidth: 1.8, lineCap: .round))

            // Soft target halo.
            Circle()
                .fill((inside ? accent : Color.white).opacity(0.10))
                .frame(width: side + 26, height: side + 26)
                .position(point)

            // Reticle brackets.
            ReticleCorners()
                .stroke(inside ? accent : Color.white, style: StrokeStyle(lineWidth: 3.2, lineCap: .round, lineJoin: .round))
                .frame(width: side, height: side)
                .position(point)
                .shadow(color: .black.opacity(0.5), radius: 4, y: 1)

            // Dwell ring.
            Circle()
                .stroke(Color.white.opacity(0.22), lineWidth: 3)
                .frame(width: 54, height: 54)
                .position(point)
            Circle()
                .trim(from: 0, to: CGFloat(max(0.001, min(1, progress))))
                .stroke(accent, style: StrokeStyle(lineWidth: 3.6, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .frame(width: 54, height: 54)
                .position(point)
                .opacity(progress > 0.001 ? 1 : 0)

            // Center dot inside the reticle.
            Circle()
                .fill(inside ? accent : Color.white.opacity(0.85))
                .frame(width: 8, height: 8)
                .position(point)

            // Status + subject label chip under the reticle.
            VStack(spacing: 3) {
                Text(statusText)
                    .font(Theme.rounded(12, weight: .bold))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                if !subjectLabels.isEmpty {
                    Text(subjectLabels.joined(separator: " · ").uppercased())
                        .font(Theme.rounded(9, weight: .heavy))
                        .tracking(0.6)
                        .foregroundStyle(accent)
                        .multilineTextAlignment(.center)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .glassCapsule()
            .fixedSize(horizontal: true, vertical: false)
            .position(x: safeLabelX, y: safeLabelY)
        }
        .frame(width: w, height: h, alignment: .topLeading)
        .allowsHitTesting(false)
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
