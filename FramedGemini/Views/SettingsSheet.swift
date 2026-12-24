import SwiftUI
import UIKit

/// Settings: paste the free Google Gemini API key (stored in Keychain), choose the model,
/// switch on offline mode, and tune camera helpers.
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
            Theme.studio.ignoresSafeArea()
            RadialGradient(
                colors: [Theme.amber.opacity(0.16), .clear],
                center: .topLeading,
                startRadius: 20,
                endRadius: 420
            )
            .ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    header
                    apiKeyCard
                    modelCard
                    cameraCard
                    freeCard
                    footer
                }
                .padding(.horizontal, 20)
                .padding(.top, 10)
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
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Settings")
                    .font(Theme.serif(30, weight: .bold))
                    .foregroundStyle(.white)
                Text("FramedGemini")
                    .font(Theme.sans(12, weight: .semibold))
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
        .padding(.top, 8)
    }

    // MARK: - API key

    private var apiKeyCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "key.fill")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Theme.yellow)
                Text("Google Gemini API Key")
                    .font(Theme.rounded(15, weight: .bold))
                    .foregroundStyle(.white)
            }

            SecureField("Paste your free API key", text: $draftKey)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .keyboardType(.asciiCapable)
                .focused($keyFieldFocused)
                .font(.system(size: 14, weight: .medium, design: .monospaced))
                .foregroundStyle(.white)
                .padding(.horizontal, 14)
                .padding(.vertical, 13)
                .background {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(Color.white.opacity(0.07))
                        .overlay {
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .stroke(
                                    keyFieldFocused ? Theme.yellow.opacity(0.8) : Color.white.opacity(0.15),
                                    lineWidth: 1
                                )
                        }
                }
                .animation(.easeOut(duration: 0.2), value: keyFieldFocused)

            HStack(spacing: 10) {
                HStack(spacing: 6) {
                    Circle()
                        .fill(settings.hasKey ? Theme.emerald : Theme.amber.opacity(0.7))
                        .frame(width: 7, height: 7)
                    Text(settings.hasKey ? "Key saved in Keychain" : "No key saved")
                        .font(Theme.sans(12, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.65))
                }
                Spacer()
                Button(action: saveKey) {
                    Text(justSaved ? "Saved" : "Save Key")
                        .font(Theme.rounded(14, weight: .bold))
                        .foregroundStyle(.black)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 9)
                        .background(Capsule().fill(justSaved ? Theme.emerald : Theme.yellow))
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
                .font(Theme.sans(12, weight: .semibold))
                .foregroundStyle(Theme.yellow)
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

    // MARK: - Model

    private var modelCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Gemini Model")
                .font(Theme.rounded(15, weight: .bold))
                .foregroundStyle(.white)

            ForEach(GeminiModel.allCases) { model in
                Button {
                    settings.model = model
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                } label: {
                    HStack(alignment: .center, spacing: 10) {
                        ZStack {
                            Circle()
                                .stroke(settings.model == model ? Theme.yellow : Color.white.opacity(0.3), lineWidth: 2)
                                .frame(width: 20, height: 20)
                            if settings.model == model {
                                Circle()
                                    .fill(Theme.yellow)
                                    .frame(width: 10, height: 10)
                            }
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            Text(model.name)
                                .font(Theme.rounded(14, weight: .bold))
                                .foregroundStyle(.white)
                            Text(model.detail)
                                .font(Theme.sans(12, weight: .medium))
                                .foregroundStyle(.white.opacity(0.55))
                        }
                        Spacer()
                    }
                    .padding(12)
                    .background {
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(settings.model == model ? Color.white.opacity(0.09) : Color.clear)
                            .overlay {
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .stroke(settings.model == model ? Theme.yellow.opacity(0.6) : Color.white.opacity(0.1), lineWidth: 1)
                            }
                    }
                }
                .buttonStyle(.plain)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassRounded(22)
    }

    // MARK: - Camera + offline

    private var cameraCard: some View {
        VStack(spacing: 0) {
            settingRow(
                icon: "wifi.slash",
                tint: Theme.amber,
                title: "Offline Mode",
                subtitle: "Coach uses local advice. Camera and editor always work without internet.",
                isOn: $settings.offlineMode
            )
            divider
            settingRow(
                icon: "viewfinder",
                tint: Theme.yellow,
                title: "Framing Reticle",
                subtitle: "Third-line guides inside the framing box.",
                isOn: $settings.showReticle
            )
            divider
            settingRow(
                icon: "square.grid.3x3",
                tint: Theme.yellow,
                title: "Camera Grid",
                subtitle: "Rule-of-thirds lines over the viewfinder.",
                isOn: $settings.showGrid
            )
            divider
            settingRow(
                icon: "scope",
                tint: Theme.emerald,
                title: "Snap to Center",
                subtitle: "The framing box clicks to the center when it is close.",
                isOn: $settings.snapToCenter
            )
            divider
            settingRow(
                icon: "bolt.fill",
                tint: Theme.amber,
                title: "Instant Analysis Lock",
                subtitle: "Expand framing as soon as the + reaches the target. Off uses a short dwell.",
                isOn: $settings.immediateAnalysisSnap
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
                    .font(Theme.rounded(15, weight: .bold))
                    .foregroundStyle(.white)
                Text(subtitle)
                    .font(Theme.sans(12, weight: .medium))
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

    // MARK: - Free card

    private var freeCard: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "lock.open.fill")
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(Theme.yellow)
            VStack(alignment: .leading, spacing: 3) {
                Text("Everything is unlocked")
                    .font(Theme.rounded(14, weight: .bold))
                    .foregroundStyle(.white)
                Text("All 8 film looks, every adjustment, every effect, every frame, and the Gemini coach are free. No subscriptions, no trials, no limits.")
                    .font(Theme.sans(12, weight: .medium))
                    .foregroundStyle(.white.opacity(0.6))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassRounded(22)
    }

    private var footer: some View {
        HStack(alignment: .top, spacing: 6) {
            Image(systemName: "lock.fill")
                .font(.system(size: 10, weight: .bold))
            Text("Your key stays on this device in the iOS Keychain. Nothing is hardcoded.")
                .font(Theme.sans(12, weight: .medium))
                .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(.white.opacity(0.45))
        .padding(.horizontal, 4)
    }
}
