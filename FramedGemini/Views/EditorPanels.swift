import SwiftUI
import UIKit

// MARK: - Reusable slider row

struct SliderRow: View {
    let title: String
    @Binding var value: Double
    var range: ClosedRange<Double> = -1...1
    var percent: Bool = false

    var body: some View {
        VStack(spacing: 2) {
            HStack {
                Text(title)
                    .font(Theme.sans(12, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.85))
                Spacer()
                Button {
                    value = 0
                } label: {
                    Text(displayValue)
                        .font(Theme.rounded(11, weight: .bold))
                        .monospacedDigit()
                        .foregroundStyle(abs(value) < 0.001 ? Color.white.opacity(0.45) : Theme.yellow)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(title) value \(displayValue). Tap to reset.")
            }
            Slider(value: $value, in: range)
                .tint(Theme.yellow)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 3)
    }

    private var displayValue: String {
        if percent {
            return "\(Int((value * 100).rounded()))%"
        }
        if abs(value) < 0.001 { return "0" }
        return String(format: "%+.2f", value)
    }
}

// MARK: - Looks

struct LooksPanel: View {
    @Binding var edit: EditSettings
    let thumbnails: [FilmLook: UIImage]

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text("Film Looks")
                    .font(Theme.serif(17, weight: .bold))
                    .foregroundStyle(.white)
                Spacer()
                Text(edit.look.tagline)
                    .font(Theme.sans(10, weight: .medium))
                    .foregroundStyle(.white.opacity(0.55))
                    .lineLimit(1)
            }
            .padding(.horizontal, 18)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(FilmLook.allCases) { look in
                        Button {
                            withAnimation(.spring(response: 0.25, dampingFraction: 0.85)) {
                                edit.look = look
                            }
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        } label: {
                            VStack(spacing: 6) {
                                ZStack {
                                    if let thumb = thumbnails[look] {
                                        Image(uiImage: thumb)
                                            .resizable()
                                            .scaledToFill()
                                    } else {
                                        LinearGradient(
                                            colors: [Theme.studioElevated, Theme.studio],
                                            startPoint: .top,
                                            endPoint: .bottom
                                        )
                                    }
                                }
                                .frame(width: 74, height: 96)
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                .overlay {
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .stroke(
                                            edit.look == look ? Theme.yellow : Color.white.opacity(0.12),
                                            lineWidth: edit.look == look ? 2.5 : 1
                                        )
                                }
                                Text(look.name)
                                    .font(Theme.rounded(10, weight: edit.look == look ? .heavy : .semibold))
                                    .foregroundStyle(edit.look == look ? Theme.yellow : Color.white.opacity(0.7))
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.7)
                                    .frame(width: 78)
                            }
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("\(look.name) film look")
                        .accessibilityAddTraits(edit.look == look ? .isSelected : [])
                    }
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 4)
            }
        }
    }
}

// MARK: - Adjust

struct AdjustPanel: View {
    @Binding var adjustments: PhotoAdjustments

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Adjust")
                    .font(Theme.serif(17, weight: .bold))
                    .foregroundStyle(.white)
                Spacer()
                Button("Reset") {
                    withAnimation(animationsSpring) {
                        adjustments = PhotoAdjustments()
                    }
                }
                .font(Theme.rounded(11, weight: .bold))
                .foregroundStyle(Theme.yellow)
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 4)

            ScrollView(showsIndicators: false) {
                VStack(spacing: 2) {
                    SliderRow(title: "Exposure", value: $adjustments.exposure)
                    SliderRow(title: "Contrast", value: $adjustments.contrast)
                    SliderRow(title: "Highlights", value: $adjustments.highlights)
                    SliderRow(title: "Shadows", value: $adjustments.shadows)
                    SliderRow(title: "Warmth", value: $adjustments.warmth)
                    SliderRow(title: "Tint", value: $adjustments.tint)
                    SliderRow(title: "Vibrance", value: $adjustments.vibrance)
                    SliderRow(title: "Clarity", value: $adjustments.clarity)
                    SliderRow(title: "Vignette", value: $adjustments.vignette)
                }
                .padding(.bottom, 8)
            }
        }
    }
}

// MARK: - Effects

struct EffectsPanel: View {
    @Binding var effects: FilmEffects

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Film Effects")
                    .font(Theme.serif(17, weight: .bold))
                    .foregroundStyle(.white)
                Spacer()
                Button("Reset") {
                    withAnimation(animationsSpring) {
                        effects = FilmEffects()
                    }
                }
                .font(Theme.rounded(11, weight: .bold))
                .foregroundStyle(Theme.yellow)
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 4)

            ScrollView(showsIndicators: false) {
                VStack(spacing: 4) {
                    SliderRow(title: "Organic Grain", value: $effects.grain, range: 0...1, percent: true)
                    SliderRow(title: "Light Leaks", value: $effects.lightLeak, range: 0...1, percent: true)
                    SliderRow(title: "Halation / Bloom", value: $effects.halation, range: 0...1, percent: true)
                    SliderRow(title: "Dust & Scratches", value: $effects.dust, range: 0...1, percent: true)
                }
                .padding(.bottom, 8)
            }
        }
    }
}

// MARK: - Frames

struct FramesPanel: View {
    @Binding var edit: EditSettings

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Frames")
                    .font(Theme.serif(17, weight: .bold))
                    .foregroundStyle(.white)
                Spacer()
                HStack(spacing: 6) {
                    Text("Date stamp")
                        .font(Theme.sans(12, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.85))
                    Toggle("", isOn: $edit.dateStamp)
                        .labelsHidden()
                        .tint(Theme.yellow)
                        .scaleEffect(0.85)
                }
            }
            .padding(.horizontal, 18)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(FrameStyle.allCases) { style in
                        Button {
                            withAnimation(.spring(response: 0.25, dampingFraction: 0.85)) {
                                edit.frameStyle = style
                            }
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        } label: {
                            VStack(spacing: 5) {
                                FrameSwatch(style: style)
                                    .frame(width: 56, height: 56)
                                    .overlay {
                                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                                            .stroke(
                                                edit.frameStyle == style ? Theme.yellow : Color.white.opacity(0.15),
                                                lineWidth: edit.frameStyle == style ? 2.5 : 1
                                            )
                                    }
                                Text(style.name)
                                    .font(Theme.rounded(10, weight: edit.frameStyle == style ? .heavy : .semibold))
                                    .foregroundStyle(edit.frameStyle == style ? Theme.yellow : Color.white.opacity(0.7))
                                    .lineLimit(1)
                            }
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("\(style.name) frame")
                        .accessibilityAddTraits(edit.frameStyle == style ? .isSelected : [])
                    }
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 2)
            }

            SliderRow(title: "Frame thickness", value: $edit.frameThickness, range: 0...1, percent: true)
                .padding(.top, 2)
        }
    }
}

struct FrameSwatch: View {
    let style: FrameStyle

    var body: some View {
        ZStack {
            switch style {
            case .white:
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color(red: 0.985, green: 0.98, blue: 0.965))
                RoundedRectangle(cornerRadius: 3, style: .continuous)
                    .fill(LinearGradient(colors: [Theme.amber, Theme.studio], startPoint: .top, endPoint: .bottom))
                    .padding(10)
            case .cream:
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color(red: 0.957, green: 0.925, blue: 0.855))
                RoundedRectangle(cornerRadius: 3, style: .continuous)
                    .fill(LinearGradient(colors: [Theme.amber.opacity(0.8), Theme.studio], startPoint: .top, endPoint: .bottom))
                    .padding(10)
            case .matteBlack:
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color(red: 0.075, green: 0.075, blue: 0.08))
                RoundedRectangle(cornerRadius: 3, style: .continuous)
                    .fill(LinearGradient(colors: [Theme.amber.opacity(0.7), Theme.studioElevated], startPoint: .top, endPoint: .bottom))
                    .padding(10)
            case .filmStrip:
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color(red: 0.055, green: 0.05, blue: 0.05))
                VStack(spacing: 2) {
                    HStack(spacing: 3) {
                        ForEach(0..<5, id: \.self) { _ in
                            RoundedRectangle(cornerRadius: 1).fill(Theme.cream.opacity(0.85)).frame(width: 5, height: 3)
                        }
                    }
                    RoundedRectangle(cornerRadius: 2, style: .continuous)
                        .fill(LinearGradient(colors: [Theme.amber, Theme.studio], startPoint: .top, endPoint: .bottom))
                        .frame(width: 34, height: 28)
                    HStack(spacing: 3) {
                        ForEach(0..<5, id: \.self) { _ in
                            RoundedRectangle(cornerRadius: 1).fill(Theme.cream.opacity(0.85)).frame(width: 5, height: 3)
                        }
                    }
                }
            }
        }
    }
}

private let animationsSpring = Animation.spring(response: 0.28, dampingFraction: 0.85)
