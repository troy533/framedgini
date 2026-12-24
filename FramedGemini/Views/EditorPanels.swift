import SwiftUI
import UIKit

// MARK: - Looks panel

struct LooksPanel: View {
    @Binding var edit: EditSettings
    let thumbnails: [FilmLook: UIImage]

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 12) {
                ForEach([FilmLook.original, .cine, .honey, .sienna, .arc], id: \.self) { look in
                    Button {
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                            edit.look = look
                        }
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    } label: {
                        VStack(spacing: 6) {
                            if let thumb = thumbnails[look] {
                                Image(uiImage: thumb)
                                    .resizable()
                                    .scaledToFill()
                                    .frame(width: 72, height: 72)
                                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                                            .stroke(edit.look == look ? Theme.yellow : Color.clear, lineWidth: 2)
                                    )
                            } else {
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .fill(Color.white.opacity(0.1))
                                    .frame(width: 72, height: 72)
                            }
                            Text(look.name)
                                .font(Theme.rounded(10, weight: .heavy))
                                .foregroundStyle(edit.look == look ? Theme.yellow : Color.white.opacity(0.7))
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 14)
        }
    }
}

// MARK: - Adjust panel

struct AdjustPanel: View {
    @Binding var adjustments: PhotoAdjustments

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(spacing: 12) {
                sliderRow(label: "Exposure", value: $adjustments.exposure, range: -1...1)
                sliderRow(label: "Contrast", value: $adjustments.contrast, range: -1...1)
                sliderRow(label: "Highlights", value: $adjustments.highlights, range: -1...1)
                sliderRow(label: "Shadows", value: $adjustments.shadows, range: -1...1)
                sliderRow(label: "Warmth", value: $adjustments.warmth, range: -1...1)
                sliderRow(label: "Tint", value: $adjustments.tint, range: -1...1)
                sliderRow(label: "Vibrance", value: $adjustments.vibrance, range: -1...1)
                sliderRow(label: "Clarity", value: $adjustments.clarity, range: -1...1)
                sliderRow(label: "Vignette", value: $adjustments.vignette, range: -1...1)
            }
            .padding(.horizontal, 14)
        }
    }

    private func sliderRow(label: String, value: Binding<Double>, range: ClosedRange<Double>) -> some View {
        HStack {
            Text(label)
                .font(Theme.rounded(11, weight: .semibold))
                .foregroundStyle(Color.white.opacity(0.7))
                .frame(width: 80, alignment: .leading)
            Slider(value: value, in: range)
                .tint(Theme.yellow)
        }
    }
}

// MARK: - Effects panel

struct EffectsPanel: View {
    @Binding var effects: FilmEffects

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(spacing: 12) {
                sliderRow(label: "Grain", value: $effects.grain, range: 0...1)
                sliderRow(label: "Light Leak", value: $effects.lightLeak, range: 0...1)
                sliderRow(label: "Halation", value: $effects.halation, range: 0...1)
                sliderRow(label: "Dust", value: $effects.dust, range: 0...1)
            }
            .padding(.horizontal, 14)
        }
    }

    private func sliderRow(label: String, value: Binding<Double>, range: ClosedRange<Double>) -> some View {
        HStack {
            Text(label)
                .font(Theme.rounded(11, weight: .semibold))
                .foregroundStyle(Color.white.opacity(0.7))
                .frame(width: 80, alignment: .leading)
            Slider(value: value, in: range)
                .tint(Theme.yellow)
        }
    }
}

// MARK: - Frames panel

struct FramesPanel: View {
    @Binding var edit: EditSettings

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 14) {
                ForEach(FrameStyle.allCases, id: \.self) { style in
                    Button {
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                            edit.frameStyle = style
                        }
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    } label: {
                        VStack(spacing: 6) {
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(frameColor(for: style))
                                .frame(width: 56, height: 56)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .stroke(edit.frameStyle == style ? Theme.yellow : Color.clear, lineWidth: 2)
                                )
                            Text(style.name)
                                .font(Theme.rounded(9, weight: .heavy))
                                .foregroundStyle(edit.frameStyle == style ? Theme.yellow : Color.white.opacity(0.7))
                                .lineLimit(1)
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 14)
        }
    }

    private func frameColor(for style: FrameStyle) -> Color {
        switch style {
        case .white: return .white
        case .cream: return Color(white: 0.95)
        case .matteBlack: return .black
        case .filmStrip: return Color(white: 0.15)
        }
    }
}
