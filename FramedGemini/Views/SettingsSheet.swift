import SwiftUI
import UIKit

/// Clean settings sheet: paste and save the Gemini API key, toggle Demo Preview Mode,
/// the live coach, and the framing reticle.
struct SettingsSheet: View {
    @EnvironmentObject private var settings: SettingsStore
    @Environment(\.dismiss) private var dismiss

    @State private var draftKey = ""
    @State private var didLoad = false
    @State private var justSaved = false
    @FocusState private var keyFieldFocused: Bool

    private var trimmedDraft: String {
        draftKey.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        ZStack {
            Color(red: 0.045, green: 0.05, blue: 0.07).ignoresSafeArea()
            RadialGradient(
                colors: [CoachTheme.amber.opacity(0.16), .clear],
                center: .topLeading,
                startRadius: 20,
                endRadius: 420
            )
            .ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    header
                    apiKeyCard
                    coachCard
                    footer
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 30)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .preferredColorScheme(.dark)
        .onAppear {
            guard !didLoad else { return }
            draftKey = settings.apiKey
            didLoad = true
        }
    }

    // MARK: - Header

    private var header: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("Settings")
                    .font(.system(size: 28, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                Text("FramedGemini")
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.5))
            }
            Spacer()
            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 38, height: 38)
                    .glass(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Close settings")
        }
        .padding(.top, 12)
    }

    // MARK: - API key card

    private var apiKeyCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "key.fill")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(CoachTheme.amber)
                Text("Google Gemini API Key")
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
            }

            SecureField("Paste your API key", text: $draftKey)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .keyboardType(.asciiCapable)
                .focused($keyFieldFocused)
                .font(.system(size: 15, weight: .medium, design: .monospaced))
                .foregroundStyle(.white)
                .padding(.horizontal, 14)
                .padding(.vertical, 13)
                .background {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(Color.white.opacity(0.07))
                        .overlay {
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .stroke(
                                    keyFieldFocused ? CoachTheme.amber.opacity(0.7) : Color.white.opacity(0.15),
                                    lineWidth: 1
                                )
                        }
                }
                .animation(.easeOut(duration: 0.2), value: keyFieldFocused)

            HStack(spacing: 10) {
                HStack(spacing: 6) {
                    Circle()
                        .fill(settings.hasKey ? CoachTheme.emerald : CoachTheme.amber.opacity(0.7))
                        .frame(width: 7, height: 7)
                    Text(settings.hasKey ? "Key saved on this device" : "No key saved")
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.65))
                }
                Spacer()
                Button(action: saveKey) {
                    Text(justSaved ? "Saved" : "Save Key")
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .foregroundStyle(.black)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 9)
                        .background(Capsule().fill(justSaved ? CoachTheme.emerald : CoachTheme.amber))
                }
                .buttonStyle(.plain)
                .animation(.easeOut(duration: 0.2), value: justSaved)
            }

            Link(destination: URL(string: "https://aistudio.google.com/app/apikey")!) {
                HStack(spacing: 5) {
                    Text("Get a free key at Google AI Studio")
                    Image(systemName: "arrow.up.right")
                        .font(.system(size: 10, weight: .bold))
                }
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .foregroundStyle(CoachTheme.amber)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassRounded(22)
    }

    private func saveKey() {
        settings.apiKey = trimmedDraft
        draftKey = trimmedDraft
        keyFieldFocused = false
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        withAnimation(.spring(response: 0.28, dampingFraction: 0.8)) {
            justSaved = true
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) {
            withAnimation(.easeOut(duration: 0.2)) {
                justSaved = false
            }
        }
    }

    // MARK: - Coach toggles

    private var coachCard: some View {
        VStack(spacing: 0) {
            settingRow(
                icon: "wand.and.stars",
                tint: CoachTheme.emerald,
                title: "Live Composition Coach",
                subtitle: "Shows direction arrows, Hebrew tips and a live score.",
                isOn: $settings.coachEnabled
            )
            divider
            settingRow(
                icon: "play.circle.fill",
                tint: CoachTheme.amber,
                title: "Demo Preview Mode",
                subtitle: "Simulates live arrows and a 9.2 score without an API key.",
                isOn: $settings.demoMode
            )
            divider
            settingRow(
                icon: "viewfinder",
                tint: CoachTheme.emerald,
                title: "Framing Reticle",
                subtitle: "Subtle center guide that never hides the subject.",
                isOn: $settings.showReticle
            )
        }
        .padding(.vertical, 4)
        .frame(maxWidth: .infinity)
        .glassRounded(22)
    }

    private var divider: some View {
        Rectangle()
            .fill(Color.white.opacity(0.1))
            .frame(height: 1)
            .padding(.horizontal, 16)
    }

    private func settingRow(
        icon: String,
        tint: Color,
        title: String,
        subtitle: String,
        isOn: Binding<Bool>
    ) -> some View {
        HStack(alignment: .center, spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(tint)
                .frame(width: 34, height: 34)
                .background(Circle().fill(tint.opacity(0.16)))
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                Text(subtitle)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.white.opacity(0.55))
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            Toggle("", isOn: isOn)
                .labelsHidden()
                .tint(tint)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    // MARK: - Footer

    private var footer: some View {
        HStack(alignment: .top, spacing: 6) {
            Image(systemName: "lock.fill")
                .font(.system(size: 10, weight: .bold))
            Text("Your key stays on this device in UserDefaults. Nothing is hardcoded.")
        }
        .font(.system(size: 12, weight: .medium))
        .foregroundStyle(.white.opacity(0.45))
        .padding(.horizontal, 4)
    }
}
