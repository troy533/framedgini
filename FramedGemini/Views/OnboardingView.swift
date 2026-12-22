import SwiftUI

struct OnboardingView: View {
    let onFinish: () -> Void
    @State private var page = 0

    private struct OnboardingPage {
        let headline: String
        let body: String
        let kind: IllustrationKind
    }

    private enum IllustrationKind {
        case framing
        case looks
    }

    private let pages: [OnboardingPage] = [
        OnboardingPage(
            headline: "What you see.\nWhat Framed sees.",
            body: "A live framing box sits over the viewfinder. Drag it, pinch it, or let Auto AI find the subject. A Polaroid preview shows the exact crop before you press the shutter.",
            kind: .framing
        ),
        OnboardingPage(
            headline: "Film looks that\ndon't look fake.",
            body: "Eight real film looks built with Core Image LUTs. Add grain, halation, light leaks, and paper frames. Gemini coaches your shot. Every feature is free and unlocked.",
            kind: .looks
        )
    ]

    var body: some View {
        ZStack {
            Theme.studio.ignoresSafeArea()
            RadialGradient(
                colors: [Theme.amber.opacity(0.20), .clear],
                center: .top,
                startRadius: 10,
                endRadius: 520
            )
            .ignoresSafeArea()

            VStack(spacing: 16) {
                brandBar
                pageArea
                bottomBar
            }
            .padding(.top, 10)
            .padding(.bottom, 18)
        }
        .preferredColorScheme(.dark)
    }

    private var brandBar: some View {
        HStack(spacing: 7) {
            Image(systemName: "camera.viewfinder")
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(Theme.yellow)
            Text("FRAMED")
                .font(Theme.sans(13, weight: .heavy))
                .tracking(3)
                .foregroundStyle(.white.opacity(0.9))
            Text("GEMINI")
                .font(Theme.sans(13, weight: .heavy))
                .tracking(3)
                .foregroundStyle(Theme.yellow)
        }
    }

    private var pageArea: some View {
        ZStack {
            ForEach(0..<pages.count, id: \.self) { index in
                if page == index {
                    pageCard(pages[index])
                        .transition(.asymmetric(
                            insertion: .move(edge: .trailing).combined(with: .opacity),
                            removal: .move(edge: .leading).combined(with: .opacity)
                        ))
                }
            }
        }
        .animation(.spring(response: 0.42, dampingFraction: 0.86), value: page)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func pageCard(_ item: OnboardingPage) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            illustration(for: item.kind)
                .frame(maxWidth: .infinity)
                .frame(height: 248)
                .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Theme.studio))
                .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))

            Text(item.headline)
                .font(Theme.serif(34, weight: .bold))
                .foregroundStyle(Theme.creamInk)
                .fixedSize(horizontal: false, vertical: true)

            Text(item.body)
                .font(Theme.sans(15, weight: .medium))
                .foregroundStyle(Theme.creamInk.opacity(0.75))
                .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: 0)
        }
        .padding(22)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(
            RoundedRectangle(cornerRadius: 34, style: .continuous)
                .fill(Theme.cream)
        )
        .shadow(color: .black.opacity(0.45), radius: 26, y: 14)
        .padding(.horizontal, 20)
    }

    private var bottomBar: some View {
        VStack(spacing: 14) {
            HStack(spacing: 7) {
                ForEach(0..<pages.count, id: \.self) { index in
                    Capsule()
                        .fill(index == page ? Theme.yellow : Color.white.opacity(0.25))
                        .frame(width: index == page ? 22 : 7, height: 7)
                        .animation(.spring(response: 0.3, dampingFraction: 0.8), value: page)
                }
            }

            Button {
                if page < pages.count - 1 {
                    withAnimation(.spring(response: 0.42, dampingFraction: 0.86)) {
                        page += 1
                    }
                } else {
                    onFinish()
                }
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
            } label: {
                HStack(spacing: 8) {
                    Text(page < pages.count - 1 ? "Continue" : "Start shooting")
                        .font(Theme.rounded(16, weight: .heavy))
                    Image(systemName: page < pages.count - 1 ? "arrow.right" : "camera.fill")
                        .font(.system(size: 13, weight: .bold))
                }
                .foregroundStyle(.black)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 16)
                .background(Capsule().fill(Theme.yellow))
                .shadow(color: Theme.yellow.opacity(0.35), radius: 14, y: 5)
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 24)
            .accessibilityLabel(page < pages.count - 1 ? "Continue" : "Start shooting")
        }
    }

    // MARK: - Illustrations

    private var handleDot: some View {
        Circle()
            .fill(Color.white)
            .frame(width: 12, height: 12)
            .overlay(Circle().stroke(Theme.yellow, lineWidth: 2.5))
    }

    @ViewBuilder
    private func illustration(for kind: IllustrationKind) -> some View {
        switch kind {
        case .framing:
            ZStack {
                LinearGradient(
                    colors: [
                        Color(red: 0.94, green: 0.58, blue: 0.24),
                        Color(red: 0.55, green: 0.26, blue: 0.34),
                        Color(red: 0.12, green: 0.10, blue: 0.20)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
                Circle()
                    .fill(Color(red: 1.0, green: 0.86, blue: 0.52).opacity(0.8))
                    .frame(width: 110, height: 110)
                    .blur(radius: 14)
                    .offset(x: -78, y: -58)

                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(Theme.yellow, lineWidth: 3)
                    .frame(width: 190, height: 118)
                    .overlay(alignment: .topLeading) { handleDot.offset(x: -6, y: -6) }
                    .overlay(alignment: .topTrailing) { handleDot.offset(x: 6, y: -6) }
                    .overlay(alignment: .bottomLeading) { handleDot.offset(x: -6, y: 6) }
                    .overlay(alignment: .bottomTrailing) { handleDot.offset(x: 6, y: 6) }
                    .shadow(color: .black.opacity(0.3), radius: 8, y: 3)

                VStack(spacing: 5) {
                    LinearGradient(
                        colors: [Color(red: 0.98, green: 0.72, blue: 0.36), Color(red: 0.55, green: 0.30, blue: 0.36)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    .frame(width: 62, height: 62)
                    .clipShape(RoundedRectangle(cornerRadius: 3))
                    Text("WHAT FRAMED SEES")
                        .font(Theme.sans(6, weight: .heavy))
                        .tracking(0.6)
                        .foregroundStyle(Theme.creamInk.opacity(0.7))
                }
                .padding(6)
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.cream))
                .rotationEffect(.degrees(3.5))
                .shadow(color: .black.opacity(0.4), radius: 10, y: 5)
                .offset(x: 104, y: 76)
            }
        case .looks:
            ZStack {
                LinearGradient(
                    colors: [Color(red: 0.11, green: 0.10, blue: 0.12), Theme.studio],
                    startPoint: .top,
                    endPoint: .bottom
                )
                HStack(spacing: 10) {
                    lookCard(name: "Honey", colors: [Color(red: 0.96, green: 0.76, blue: 0.38), Color(red: 0.52, green: 0.28, blue: 0.14)], angle: -6)
                    lookCard(name: "Portra", colors: [Color(red: 0.96, green: 0.82, blue: 0.68), Color(red: 0.72, green: 0.47, blue: 0.36)], angle: 2)
                    lookCard(name: "800T", colors: [Color(red: 0.20, green: 0.55, blue: 0.62), Color(red: 0.92, green: 0.48, blue: 0.24)], angle: -2)
                    lookCard(name: "HP5", colors: [Color(white: 0.82), Color(white: 0.25)], angle: 6)
                }
                .padding(.horizontal, 14)

                VStack {
                    HStack(spacing: 12) {
                        ForEach(0..<10, id: \.self) { _ in
                            RoundedRectangle(cornerRadius: 2)
                                .fill(Theme.cream.opacity(0.7))
                                .frame(width: 16, height: 8)
                        }
                    }
                    Spacer()
                    HStack(spacing: 12) {
                        ForEach(0..<10, id: \.self) { _ in
                            RoundedRectangle(cornerRadius: 2)
                                .fill(Theme.cream.opacity(0.7))
                                .frame(width: 16, height: 8)
                        }
                    }
                }
                .padding(.vertical, 12)
            }
        }
    }

    private func lookCard(name: String, colors: [Color], angle: Double) -> some View {
        VStack(spacing: 5) {
            LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom)
                .frame(width: 58, height: 112)
                .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
            Text(name)
                .font(Theme.rounded(9, weight: .bold))
                .foregroundStyle(.white.opacity(0.85))
        }
        .padding(5)
        .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Color.white.opacity(0.06)))
        .rotationEffect(.degrees(angle))
    }
}
