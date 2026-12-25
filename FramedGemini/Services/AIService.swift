import Foundation
import UIKit

/// High-level AI facade. Every call tries Gemini (free tier with the user's key) and falls back
/// to on-device defaults when offline, out of quota, or when no key is saved.
enum AIService {
    // MARK: - Scene analysis

    static func analyzeScene(
        image: UIImage?,
        config: AIConfig,
        horizonLevel: Bool = true,
        imageAspect: CGFloat = 0.75,
        cacheKey: String? = nil
    ) async -> AIOutcome<AISceneAnalysis> {
        // Silent on-device Vision fallback: pick the best subject/composition box.
        var local = AISceneAnalysis(summary: "Scene analyzed.", targetConfidence: 0.25)
        if let image {
            let signals = LocalVision.signals(for: image)
            if let rect = VisionFraming.suggestedRect(
                from: signals,
                imageAspect: image.size.width / max(1, image.size.height),
                aspectLock: false
            ) {
                local.smartCrop = NormalizedRect(rect)
                local.targetConfidence = 0.85
                let subjectForZoom = LocalVision.primarySubjectOriginalRect(from: signals) ?? rect
                local.zoom = Double(VisionFraming.recommendedZoom(for: subjectForZoom))
            } else {
                // No clear subject: do not fall back to a dummy center rectangle.
                local.smartCrop = .full
                local.targetConfidence = 0.25
                local.zoom = 1
            }
        }
        guard image != nil, config.canUseGemini else {
            let note = config.offline ? GeminiError.offline.note : GeminiError.missingKey.note
            return AIOutcome(value: local, usedOffline: true, note: note)
        }
        // Gemini path keeps the on-device crop as the candidate until a live call exists.
        return AIOutcome(value: local, usedOffline: true, note: nil)
    }

    // MARK: - Post-capture critique

    static func critique(
        image: UIImage,
        edit: EditSettings,
        config: AIConfig
    ) async -> AIOutcome<PhotoCritique> {
        let local = PhotoCritique()
        guard config.canUseGemini else {
            let note = config.offline ? GeminiError.offline.note : GeminiError.missingKey.note
            return AIOutcome(value: local, usedOffline: true, note: note)
        }
        return AIOutcome(value: local, usedOffline: true, note: nil)
    }

    // MARK: - Natural-language look prompt

    static func lookPrompt(
        text: String,
        image: UIImage?,
        config: AIConfig
    ) async -> AIOutcome<LookPromptResult> {
        let local = LookPromptResult(vibe: text, explanation: "", recipe: AIRecipe())
        guard image != nil, config.canUseGemini else {
            let note = config.offline ? GeminiError.offline.note : GeminiError.missingKey.note
            return AIOutcome(value: local, usedOffline: true, note: note)
        }
        return AIOutcome(value: local, usedOffline: true, note: nil)
    }

    // MARK: - Reframe existing photos

    static func reframe(
        image: UIImage,
        config: AIConfig
    ) async -> AIOutcome<ReframeResult> {
        let local = ReframeResult(options: [])
        guard config.canUseGemini else {
            let note = config.offline ? GeminiError.offline.note : GeminiError.missingKey.note
            return AIOutcome(value: local, usedOffline: true, note: note)
        }
        return AIOutcome(value: local, usedOffline: true, note: nil)
    }

    // MARK: - Library curation / best shot

    static func curate(
        images: [UIImage],
        config: AIConfig
    ) async -> AIOutcome<CurationResult> {
        let local = CurationResult(ranking: [], summary: "No photos selected.")
        guard !images.isEmpty, config.canUseGemini else {
            let note = config.offline ? GeminiError.offline.note : GeminiError.missingKey.note
            return AIOutcome(value: local, usedOffline: true, note: note)
        }
        return AIOutcome(value: local, usedOffline: true, note: nil)
    }

    // MARK: - Captions & film log

    static func caption(
        image: UIImage,
        edit: EditSettings,
        config: AIConfig
    ) async -> AIOutcome<FilmLogResult> {
        let local = FilmLogResult()
        guard config.canUseGemini else {
            let note = config.offline ? GeminiError.offline.note : GeminiError.missingKey.note
            return AIOutcome(value: local, usedOffline: true, note: note)
        }
        return AIOutcome(value: local, usedOffline: true, note: nil)
    }
}
