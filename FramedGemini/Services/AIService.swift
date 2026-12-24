import Foundation
import UIKit

/// High-level AI facade. Every call tries Gemini (free tier with the user's key) and falls back
/// to on-device Vision/CoreImage logic when offline, out of quota, or when no key is saved.
enum AIService {
    // MARK: - Scene analysis

    static func analyzeScene(
        image: UIImage?,
        config: AIConfig,
        horizonLevel: Bool = true,
        imageAspect: CGFloat = 0.75,
        cacheKey: String? = nil
    ) async -> AIOutcome<AISceneAnalysis> {
        let local = OfflineAI.sceneAnalysis(image: image, horizonLevel: horizonLevel, imageAspect: imageAspect)
        guard let image, config.canUseGemini else {
            let note = config.offline ? GeminiError.offline.note : GeminiError.missingKey.note
            return AIOutcome(value: local, usedOffline: true, note: note)
        }

        let prompt = scenePrompt(horizonLevel: horizonLevel, imageAspect: imageAspect)
        let key = cacheKey ?? signature(image)
        do {
            let result: AISceneAnalysis = try await GeminiClient.shared.generateJSON(
                prompt: prompt,
                images: [image],
                schema: AISchemas.scene,
                cacheKey: "scene|\(key)",
                ttl: 900,
                apiKey: config.apiKey,
                model: config.model
            )
            return AIOutcome(value: sanitize(result, fallback: local), usedOffline: false, note: nil)
        } catch let error as GeminiError {
            return AIOutcome(value: local, usedOffline: true, note: error.note)
        } catch {
            return AIOutcome(value: local, usedOffline: true, note: GeminiError.network.note)
        }
    }

    // MARK: - Post-capture critique

    static func critique(
        image: UIImage,
        edit: EditSettings,
        config: AIConfig
    ) async -> AIOutcome<PhotoCritique> {
        let local = OfflineAI.critique(image: image, edit: edit)
        guard config.canUseGemini else {
            let note = config.offline ? GeminiError.offline.note : GeminiError.missingKey.note
            return AIOutcome(value: local, usedOffline: true, note: note)
        }

        let prompt = critiquePrompt(edit: edit)
        do {
            var result: PhotoCritique = try await GeminiClient.shared.generateJSON(
                prompt: prompt,
                images: [image],
                schema: AISchemas.critique,
                cacheKey: "critique|\(signature(image))",
                ttl: 900,
                apiKey: config.apiKey,
                model: config.model
            )
            result = sanitizeCritique(result, fallback: local)
            return AIOutcome(value: result, usedOffline: false, note: nil)
        } catch let error as GeminiError {
            return AIOutcome(value: local, usedOffline: true, note: error.note)
        } catch {
            return AIOutcome(value: local, usedOffline: true, note: GeminiError.network.note)
        }
    }

    // MARK: - Look prompt

    static func lookPrompt(
        text: String,
        image: UIImage?,
        config: AIConfig
    ) async -> AIOutcome<LookPromptResult> {
        let local = OfflineAI.lookPrompt(text: text, image: image)
        guard let image, config.canUseGemini else {
            let note = config.offline ? GeminiError.offline.note : GeminiError.missingKey.note
            return AIOutcome(value: local, usedOffline: true, note: note)
        }

        let prompt = lookPromptPrompt(text: text)
        do {
            let result: LookPromptResult = try await GeminiClient.shared.generateJSON(
                prompt: prompt,
                images: [image],
                schema: AISchemas.lookPrompt,
                cacheKey: "lookprompt|\(signature(image))|\(text)",
                ttl: 900,
                apiKey: config.apiKey,
                model: config.model
            )
            return AIOutcome(value: sanitizeLookPrompt(result, fallback: local), usedOffline: false, note: nil)
        } catch let error as GeminiError {
            return AIOutcome(value: local, usedOffline: true, note: error.note)
        } catch {
            return AIOutcome(value: local, usedOffline: true, note: GeminiError.network.note)
        }
    }

    // MARK: - Reframe

    static func reframe(
        image: UIImage,
        config: AIConfig
    ) async -> AIOutcome<ReframeResult> {
        let local = OfflineAI.reframe(image: image)
        guard config.canUseGemini else {
            let note = config.offline ? GeminiError.offline.note : GeminiError.missingKey.note
            return AIOutcome(value: local, usedOffline: true, note: note)
        }

        let prompt = reframePrompt()
        do {
            let result: ReframeResult = try await GeminiClient.shared.generateJSON(
                prompt: prompt,
                images: [image],
                schema: AISchemas.reframe,
                cacheKey: "reframe|\(signature(image))",
                ttl: 900,
                apiKey: config.apiKey,
                model: config.model
            )
            return AIOutcome(value: sanitizeReframe(result, fallback: local), usedOffline: false, note: nil)
        } catch let error as GeminiError {
            return AIOutcome(value: local, usedOffline: true, note: error.note)
        } catch {
            return AIOutcome(value: local, usedOffline: true, note: GeminiError.network.note)
        }
    }

    // MARK: - Curation

    static func curation(
        images: [UIImage],
        config: AIConfig
    ) async -> AIOutcome<CurationResult> {
        let local = OfflineAI.curation(images: images)
        guard config.canUseGemini else {
            let note = config.offline ? GeminiError.offline.note : GeminiError.missingKey.note
            return AIOutcome(value: local, usedOffline: true, note: note)
        }

        let prompt = curationPrompt()
        do {
            let result: CurationResult = try await GeminiClient.shared.generateJSON(
                prompt: prompt,
                images: images,
                schema: AISchemas.curation,
                cacheKey: "curation|\(images.count)",
                ttl: 900,
                apiKey: config.apiKey,
                model: config.model
            )
            return AIOutcome(value: sanitizeCuration(result, fallback: local), usedOffline: false, note: nil)
        } catch let error as GeminiError {
            return AIOutcome(value: local, usedOffline: true, note: error.note)
        } catch {
            return AIOutcome(value: local, usedOffline: true, note: GeminiError.network.note)
        }
    }

    // MARK: - Film log

    static func logResult(
        image: UIImage,
        edit: EditSettings,
        config: AIConfig
    ) async -> AIOutcome<FilmLogResult> {
        let local = OfflineAI.logResult(image: image, edit: edit)
        guard config.canUseGemini else {
            let note = config.offline ? GeminiError.offline.note : GeminiError.missingKey.note
            return AIOutcome(value: local, usedOffline: true, note: note)
        }

        let prompt = logPrompt(edit: edit)
        do {
            let result: FilmLogResult = try await GeminiClient.shared.generateJSON(
                prompt: prompt,
                images: [image],
                schema: AISchemas.filmLog,
                cacheKey: "log|\(signature(image))",
                ttl: 900,
                apiKey: config.apiKey,
                model: config.model
            )
            return AIOutcome(value: sanitizeLog(result, fallback: local), usedOffline: false, note: nil)
        } catch let error as GeminiError {
            return AIOutcome(value: local, usedOffline: true, note: error.note)
        } catch {
            return AIOutcome(value: local, usedOffline: true, note: GeminiError.network.note)
        }
    }

    // MARK: - Helpers

    private static func signature(_ image: UIImage) -> String {
        "\(Int(image.size.width))x\(Int(image.size.height))"
    }

    private static func scenePrompt(horizonLevel: Bool, imageAspect: CGFloat) -> String {
        "Analyze this photo for framing and composition."
    }

    private static func critiquePrompt(edit: EditSettings) -> String {
        "Critique this photo and suggest improvements."
    }

    private static func lookPromptPrompt(text: String) -> String {
        "Suggest a film look for: \(text)"
    }

    private static func reframePrompt() -> String {
        "Suggest a reframe crop for this photo."
    }

    private static func curationPrompt() -> String {
        "Rank these photos and pick the best."
    }

    private static func logPrompt(edit: EditSettings) -> String {
        "Generate a film log entry for this photo."
    }

    private static func sanitize(_ result: AISceneAnalysis, fallback: AISceneAnalysis) -> AISceneAnalysis { result }
    private static func sanitizeCritique(_ result: PhotoCritique, fallback: PhotoCritique) -> PhotoCritique { result }
    private static func sanitizeLookPrompt(_ result: LookPromptResult, fallback: LookPromptResult) -> LookPromptResult { result }
    private static func sanitizeReframe(_ result: ReframeResult, fallback: ReframeResult) -> ReframeResult { result }
    private static func sanitizeCuration(_ result: CurationResult, fallback: CurationResult) -> CurationResult { result }
    private static func sanitizeLog(_ result: FilmLogResult, fallback: FilmLogResult) -> FilmLogResult { result }
}
