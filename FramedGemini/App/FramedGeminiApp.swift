import SwiftUI

@main
struct FramedGeminiApp: App {
    @StateObject private var settings = SettingsStore()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(settings)
                .tint(Theme.yellow)
                .preferredColorScheme(.dark)
        }
    }
}

struct RootView: View {
    @EnvironmentObject private var settings: SettingsStore
    @AppStorage("framedgemini.hasOnboarded") private var hasOnboarded = false

    var body: some View {
        ZStack {
            Theme.studio.ignoresSafeArea()
            if hasOnboarded {
                CameraScreen()
            } else {
                OnboardingView {
                    withAnimation(.easeInOut(duration: 0.35)) {
                        hasOnboarded = true
                    }
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}
