import SwiftUI

// MARK: - Score badge

/// Rounded bold score badge. Amber while adjusting, emerald with glow when ready (score >= 8).
struct ScoreBadge: View {
    let score: Double?

    private var value: Double { score ?? 0 }
    private var ready: Bool { value >= 8 }
    private var accent: Color { CoachTheme.accent(ready: ready) }

    var body: some View {
        HStack(spacing: 7) {
            Circle()
                .fill(accent)
                .frame(width: 8, height: 8)
                .shadow(color: accent.opacity(0.9), radius: ready ? 6 : 3)
            Text(score.map { String(format: "%.1f", $0) } ?? "--")
                .font(.system(size: 22, weight: .heavy, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(.white)
                .contentTransition(.numericText())
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .glassCapsule()
        .overlay {
            Capsule().stroke(accent.opacity(ready ? 0.7 : 0), lineWidth: 1)
        }
        .shadow(color: ready ? accent.opacity(0.55) : .clear, radius: 14)
        .animation(.spring(response: 0.32, dampingFraction: 0.8), value: score)
        .animation(.easeOut(duration: 0.25), value: ready)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(score.map { "Composition score \(String(format: "%.1f", $0)) out of 10" } ?? "Composition score not ready")
    }
}

// MARK: - Directional arrow

/// Animated high-contrast direction arrow floating in the center of the view.
struct CoachArrowView: View {
    let arrow: CoachArrow
    let ready: Bool

    @State private var pulsing = false

    private var accent: Color { CoachTheme.accent(ready: ready) }

    private var symbol: String {
        switch arrow {
        case .left: return "arrow.left"
        case .right: return "arrow.right"
        case .up: return "arrow.up"
        case .down: return "arrow.down"
        case .zoomIn: return "plus.magnifyingglass"
        case .zoomOut: return "minus.magnifyingglass"
        case .perfect: return "checkmark"
        }
    }

    private var nudge: CGSize {
        switch arrow {
        case .left: return CGSize(width: -14, height: 0)
        case .right: return CGSize(width: 14, height: 0)
        case .up: return CGSize(width: 0, height: -14)
        case .down: return CGSize(width: 0, height: 14)
        case .zoomIn, .zoomOut, .perfect: return .zero
        }
    }

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: 46, weight: .black, design: .rounded))
            .foregroundStyle(.white)
            .frame(width: 96, height: 96)
            .glass(Circle())
            .overlay {
                Circle().stroke(accent.opacity(0.8), lineWidth: 1.5)
            }
            .shadow(color: .black.opacity(0.45), radius: 12, y: 4)
            .shadow(color: accent.opacity(0.45), radius: ready ? 20 : 10)
            .scaleEffect(pulsing ? 1.05 : 0.95)
            .offset(nudge)
            .animation(.spring(response: 0.30, dampingFraction: 0.72), value: arrow)
            .animation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true), value: pulsing)
            .onAppear { pulsing = true }
            .accessibilityHidden(true)
    }
}

// MARK: - Framing reticle

/// Subtle corner-bracket framing guide in the center of the preview.
struct ReticleView: View {
    var body: some View {
        ZStack {
            ReticleCorners(cornerLength: 26)
                .stroke(Color.white.opacity(0.55), style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
                .frame(width: 250, height: 330)
                .shadow(color: .black.opacity(0.35), radius: 3)
            Circle()
                .fill(Color.white.opacity(0.4))
                .frame(width: 4, height: 4)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

struct ReticleCorners: Shape {
    var cornerLength: CGFloat = 26

    func path(in rect: CGRect) -> Path {
        var path = Path()

        // Top-left
        path.move(to: CGPoint(x: rect.minX, y: rect.minY + cornerLength))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.minX + cornerLength, y: rect.minY))

        // Top-right
        path.move(to: CGPoint(x: rect.maxX - cornerLength, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + cornerLength))

        // Bottom-right
        path.move(to: CGPoint(x: rect.maxX, y: rect.maxY - cornerLength))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.maxX - cornerLength, y: rect.maxY))

        // Bottom-left
        path.move(to: CGPoint(x: rect.minX + cornerLength, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY - cornerLength))

        return path
    }
}

// MARK: - Coaching tip pill

/// Compact Hebrew RTL coaching pill. Max 5-6 words, one line.
struct TipPill: View {
    let tip: String
    let ready: Bool
    var isLoading: Bool = false

    private var accent: Color { CoachTheme.accent(ready: ready) }

    var body: some View {
        HStack(spacing: 9) {
            if isLoading {
                ProgressView()
                    .progressViewStyle(.circular)
                    .tint(accent)
                    .scaleEffect(0.7)
                    .frame(width: 16, height: 16)
            } else {
                Circle()
                    .fill(accent)
                    .frame(width: 7, height: 7)
                    .shadow(color: accent.opacity(0.9), radius: ready ? 6 : 3)
            }
            Text(tip)
                .font(.system(size: 17, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .multilineTextAlignment(.trailing)
                .environment(\.layoutDirection, .rightToLeft)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
        .glassCapsule()
        .overlay {
            Capsule().stroke(accent.opacity(ready ? 0.6 : 0.25), lineWidth: 1)
        }
        .shadow(color: ready ? accent.opacity(0.45) : .clear, radius: 14)
        .animation(.spring(response: 0.30, dampingFraction: 0.82), value: tip)
        .animation(.easeOut(duration: 0.25), value: ready)
    }
}

// MARK: - Status pill (errors and connection notes)

struct StatusPill: View {
    let text: String

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(CoachTheme.amber)
            Text(text)
                .font(.system(size: 14, weight: .semibold, design: .rounded))
                .foregroundStyle(.white.opacity(0.92))
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .glassCapsule()
    }
}

// MARK: - Glass chip button

/// Compact glass pill chip used for flash, coach toggle and zoom chips.
struct GlassChipButton<Label: View>: View {
    let active: Bool
    let accent: Color
    let action: () -> Void
    @ViewBuilder var label: () -> Label

    var body: some View {
        Button(action: action) {
            label()
                .foregroundStyle(active ? Color.black : Color.white)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background {
                    ZStack {
                        Capsule().fill(.ultraThinMaterial)
                        Capsule().fill(CoachTheme.ink)
                        if active {
                            Capsule().fill(accent.opacity(0.92))
                        }
                    }
                    .overlay {
                        Capsule().stroke(Color.white.opacity(active ? 0.25 : 0.15), lineWidth: 1)
                    }
                }
                .shadow(color: active ? accent.opacity(0.45) : .clear, radius: 10)
        }
        .buttonStyle(.plain)
        .animation(.spring(response: 0.28, dampingFraction: 0.8), value: active)
    }
}
