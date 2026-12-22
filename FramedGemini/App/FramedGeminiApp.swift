import SwiftUI

@main
struct FramedGeminiApp: App {
    @StateObject private var settings = SettingsStore()

    var body: some Scene {
        WindowGroup {
            CameraScreen()
                .environmentObject(settings)
                .preferredColorScheme(.dark)
                .tint(CoachTheme.amber)
        }
    }
}
