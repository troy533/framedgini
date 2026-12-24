import Foundation
import Combine

enum GeminiModel: String, CaseIterable, Identifiable, Codable {
    case flash = "gemini-2.5-flash"
    case flashLite = "gemini-2.5-flash-lite"

    var id: String { rawValue }

    var name: String {
        switch self {
        case .flash: return "Gemini 2.5 Flash"
        case .flashLite: return "Gemini 2.5 Flash-Lite"
        }
    }

    var detail: String {
        switch self {
        case .flash: return "Best quality framing tips and grading."
        case .flashLite: return "Faster answers for quick coaching."
        }
    }
}

/// Stores the Gemini API key in the Keychain and UI preferences in UserDefaults.
final class SettingsStore: ObservableObject {
    @Published var apiKey: String {
        didSet {
            guard apiKey != oldValue else { return }
            KeychainStore.save(apiKey)
        }
    }
    @Published var model: GeminiModel {
        didSet { defaults.set(model.rawValue, forKey: Keys.model) }
    }
    @Published var offlineMode: Bool {
        didSet { defaults.set(offlineMode, forKey: Keys.offlineMode) }
    }
    @Published var snapToCenter: Bool {
        didSet { defaults.set(snapToCenter, forKey: Keys.snapToCenter) }
    }
    @Published var immediateAnalysisSnap: Bool {
        didSet { defaults.set(immediateAnalysisSnap, forKey: Keys.immediateAnalysisSnap) }
    }
    @Published var showReticle: Bool {
        didSet { defaults.set(showReticle, forKey: Keys.showReticle) }
    }
    @Published var showGrid: Bool {
        didSet { defaults.set(showGrid, forKey: Keys.showGrid) }
    }

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.apiKey = KeychainStore.read()
        self.model = GeminiModel(rawValue: defaults.string(forKey: Keys.model) ?? "") ?? .flash
        self.offlineMode = defaults.object(forKey: Keys.offlineMode) as? Bool ?? false
        self.snapToCenter = defaults.object(forKey: Keys.snapToCenter) as? Bool ?? true
        self.immediateAnalysisSnap = defaults.object(forKey: Keys.immediateAnalysisSnap) as? Bool ?? false
        self.showReticle = defaults.object(forKey: Keys.showReticle) as? Bool ?? true
        self.showGrid = defaults.object(forKey: Keys.showGrid) as? Bool ?? false
    }

    var trimmedKey: String {
        apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var hasKey: Bool {
        !trimmedKey.isEmpty
    }

    var canUseGemini: Bool {
        hasKey && !offlineMode
    }

    private enum Keys {
        static let model = "framedgemini.model"
        static let offlineMode = "framedgemini.offlineMode"
        static let snapToCenter = "framedgemini.snapToCenter"
        static let immediateAnalysisSnap = "framedgemini.immediateAnalysisSnap"
        static let showReticle = "framedgemini.showReticle"
        static let showGrid = "framedgemini.showGrid"
    }
}
