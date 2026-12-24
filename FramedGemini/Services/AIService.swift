import Foundation
import UIKit

/// AI service that wraps Gemini calls with offline fallbacks.
enum AIService {
    static func critique(image: UIImage, edit: EditSettings) async throws -> PhotoCritique {
        do {
            return try await GeminiCoachService.shared.critique(image: image, edit: edit)
        } catch {
            return OfflineAI.critique(image: image, edit: edit)
        }
    }

    static func lookPrompt(text: String, image: UIImage?) async throws -> LookPromptResult {
        do {
            return try await GeminiCoachService.shared.lookPrompt(text: text, image: image)
        } catch {
            return OfflineAI.lookPrompt(text: text, image: image)
        }
    }

    static func reframe(image: UIImage) async throws -> ReframeResult {
        do {
            return try await GeminiCoachService.shared.reframe(image: image)
        } catch {
            return OfflineAI.reframe(image: image)
        }
    }

    static func curation(images: [UIImage]) async throws -> CurationResult {
        do {
            return try await GeminiCoachService.shared.curation(images: images)
        } catch {
            return OfflineAI.curation(images: images)
        }
    }

    static func logResult(image: UIImage, edit: EditSettings) async throws -> FilmLogResult {
        do {
            return try await GeminiCoachService.shared.logResult(image: image, edit: edit)
        } catch {
            return OfflineAI.logResult(image: image, edit: edit)
        }
    }

    static func snapZoom(_ value: Double) -> Double {
        OfflineAI.snapZoom(value)
    }
}
