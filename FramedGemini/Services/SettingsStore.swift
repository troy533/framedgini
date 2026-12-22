import Foundation
import Combine

/// Stores the user's Gemini API key and UI preferences in UserDefaults.
/// No API key is hardcoded anywhere in the app.
final class SettingsStore: ObservableObject {
    @Published var apiKey: String {
        didSet { defaults.set(apiKey, forKey: Keys.apiKey) }
    }
    @Published var demoMode: Bool {
        didSet { defaults.set(demoMode, forKey: Keys.demoMode) }
    }
    @Published var coachEnabled: Bool {
        didSet { defaults.set(coachEnabled, forKey: Keys.coachEnabled) }
    }
    @Published var showReticle: Bool {
        didSet { defaults.set(showReticle, forKey: Keys.showReticle) }
    }

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.apiKey = defaults.string(forKey: Keys.apiKey) ?? ""
        self.demoMode = defaults.object(forKey: Keys.demoMode) as? Bool ?? false
        self.coachEnabled = defaults.object(forKey: Keys.coachEnabled) as? Bool ?? true
        self.showReticle = defaults.object(forKey: Keys.showReticle) as? Bool ?? true
    }

    var trimmedKey: String {
        apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var hasKey: Bool {
        !trimmedKey.isEmpty
    }

    private enum Keys {
        static let apiKey = "framedgemini.gemini.apiKey"
        static let demoMode = "framedgemini.demoMode"
        static let coachEnabled = "framedgemini.coachEnabled"
        static let showReticle = "framedgemini.showReticle"
    }
}
