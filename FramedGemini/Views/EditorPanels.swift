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
                Text("Looks")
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
                    ForEach([FilmLook.original, .cine, .honey, .sienna, .arc], id: \.self) { look in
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
                        .accessibilityLabel("\(look.name) look")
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
                Button {
                    adjustments = PhotoAdjustments()
                } label: {
                    Text("Reset")
                        .font(Theme.rounded(12, weight: .bold))
                        .foregroundStyle(Theme.yellow)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Reset all adjustments")
            }
            .padding(.horizontal, 18)

            ScrollView {
                VStack(spacing: 8) {
                    SliderRow(title: "Exposure", value: $adjustments.exposure, range: -1..1)
                    SliderRow(title: "Contrast", value: $adjustments.contrast, range: -1..1)
                    SliderRow(title: "Highlights", value: $adjustments.highlights, range: -1..1)
                    SliderRow(title: "Shadows", value: $adjustments.shadows, range: -1..1)
                    SliderRow(title: "Warmth", value: $adjustments.warmth, range: -1..1)
                    SliderRow(title: "Tint", value: $adjustments.tint, range: -1..1)
                    SliderRow(title: "Vibrance", value: $adjustments.vibrance, range: -1..1)
                    SliderRow(title: "Clarity", value: $adjustments.clarity, range: -1..1)
                    SliderRow(title: "Vignette", value: $adjustments.vignette, range: -1..1)
                }
                .padding(.horizontal, 11)
                .padding(.vertical, 4)
            }
        }
    }
}

// MARK: - Effects

struct EffectsPanel: View {
    @Interactive var edit: EditSettings

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Effects")
                    .font(Theme.serif(17, weight: .bold))
                    .foregroundStyle(.white)
                Spacer()
                Button {
                    edit.effects = FilmEffects()
                } label: {
                    Text("Reset")
                        .font(Theme.rounded(12, weight: .bold))
                        .foregroundStyle(Theme.yellow)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Reset all effects")
            }
            .padding(.horizontal, 18)

            ScrollView {
                VStack(spacing: 8) {
                    SliderRow(title: "Grain", value: $edit.effects.grain, range: 0...1, percent: true)
                    SliderRow(title: "Light leak", value: $edit.effects.lightLeak, range: 0...1, percent: true)
                    SliderRow(title: "Halation", value: $edit.effects.halation, range: 0...1, percent: true)
                    SliderRow(title: "Dust", value: $edit.effects.dust, range: 0...1, percent: true)
                }
                .padding(.horizontal, 11)
                .padding(.vertical, 4)
            }
        }
    }
}

// MARK: - Frames

struct FramesPanel: View {
    @Binding var edit: EditSettings

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Frames")
                    .font(Theme.serif(17, weight: .bold))
                    .foregroundStyle(.white)
                Spacer()
                Button {
                    edit.frameStyle = .filmStrip
                    edit.frameThickness = 0.075
                } label: {
                    Text("Preset")
                        .font(Theme.rounded(12, weight: .bold))
                        .foregroundStyle(Theme.yellow)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Reset frame")
            }
            .padding(.horizontal, 18)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(FrameStyle.allCases, id: \.self) { style in
                        Button {
                            edit.frameStyle = style
                        } label: {
                            FrameSwatch(style: style)
                                .overlay(alignment.bottom) {
                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                        .fill(edit.frameStyle == style ? Theme.yellow.opacity(0.85) : Color.black.opacity(0.45))
                                        .frame(width: 6, height: 6)
                                }
                            Text(style.name)
                                .font(Theme.rounded(10, weight: edit.frameStyle == style ? .bold : .medium))
                                .foregroundStyle(edit.frameStyle == style ? Theme.yellow : Color.white.opacity(0.65))
                                .lineLimit(1)
                                .minimumScaleFactor(0.75)
                                .frame(width: 78)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("\(style.name) frame")
                        .accessibilityAddTraits(edit.frameStyle == style ? .isSelected : [])
                    }
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 4)
            }
        }

        SliderRow(title: "Thickness", value: $edit.frameThickness, range: 0...0.15, percent: true)
            .padding(.horizontal, 18)
            .padding(.vertical, 4)

        ToggleRow(title: "Date stamp", value: $edit.dateStamp)
            .padding(.horizontal, 18)
            .padding(.vertical, 10)
        }
    }
}

struct ToggleRow: View {
    let title: String
    @Interactive var value: Bool

    var body: some View {
        HStack {
            Text(title)
                .font(Theme.sans(12, weight: .medium)
                .foregroundStyle(.white.opacity(0.85))
            Spacer()
            Toggle(isOn: $value)
                .tint(Theme.yellow)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 3)
    }
}
