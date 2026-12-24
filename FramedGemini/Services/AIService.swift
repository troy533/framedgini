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
            if result.fixes.isEmpty { result.fixes = local.fixes }
            return AIOutcome(value: result, usedOffline: false, note: nil)
        } catch let error as GeminiError {
            return AIOutcome(value: local, usedOffline: true, note: error.note)
        } catch {
            return AIOutcome(value: local, usedOffline: true, note: GeminiError.network.note)
        }
    }

    // MARK: - Natural-language look prompt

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
        let prompt = lookPromptText(vibe: text)
        var images: [UIImage] = []
        if let image { images = [image] }
        do {
            let result: LookPromptResult = try await GeminiClient.shared.generateJSON(
                prompt: prompt,
                images: images,
                schema: AISchemas.lookPrompt,
                cacheKey: "vibe|\(text.lowercased())",
                ttl: 1800,
                apiKey: config.apiKey,
                model: config.model
            )
            return AIOutcome(value: result, usedOffline: false, note: nil)
        } catch let error as GeminiError {
            return AIOutcome(value: local, usedOffline: true, note: error.note)
        } catch {
            return AIOutcome(value: local, usedOffline: true, note: GeminiError.network.note)
        }
    }

    // MARK: - Reframe existing photos

    static func reframe(
        image: UIImage,
        config: AIConfig
    ) async -> AIOutcome<ReframeResult> {
        let local = OfflineAI.reframe(image: image)
        guard config.canUseGemini else {
            let note = config.offline ? GeminiError.offline.note : GeminiError.missingKey.note
            return AIOutcome(value: local, usedOffline: true, note: note)
        }
        let prompt = reframePrompt(imageAspect: image.size.width / max(1, image.size.height))
        do {
            let result: ReframeResult = try await GeminiClient.shared.generateJSON(
                prompt: prompt,
                images: [image],
                schema: AISchemas.reframe,
                cacheKey: "reframe|\(signature(image))",
                ttl: 1800,
                apiKey: config.apiKey,
                model: config.model
            )
            return AIOutcome(value: result, usedOffline: false, note: nil)
        } catch let error as GeminiError {
            return AIOutcome(value: local, usedOffline: true, note: error.note)
        } catch {
            return AIOutcome(value: local, usedOffline: true, note: GeminiError.network.note)
        }
    }

    // MARK: - Library curation / best shot

    static func curate(
        images: [UIImage],
        config: AIConfig
    ) async -> AIOutcome<CurationResult> {
        let local = OfflineAI.curation(images: images)
        guard !images.isEmpty, config.canUseGemini else {
            let note = config.offline ? GeminiError.offline.note : GeminiError.missingKey.note
            return AIOutcome(value: local, usedOffline: true, note: note)
        }
        let batch = Array(images.prefix(6))
        let prompt = curationPrompt(count: batch.count)
        do {
            let result: CurationResult = try await GeminiClient.shared.generateJSON(
                prompt: prompt,
                images: batch,
                schema: AISchemas.curation,
                cacheKey: "curate|\(batch.count)",
                ttl: 900,
                apiKey: config.apiKey,
                model: config.model
            )
            return AIOutcome(value: result, usedOffline: false, note: nil)
        } catch let error as GeminiError {
            return AIOutcome(value: local, usedOffline: true, note: error.note)
        } catch {
            return AIOutcome(value: local, usedOffline: true, note: GeminiError.network.note)
        }
    }

    // MARK: - Captions & film log

    static func caption(
        image: UIImage,
        edit: EditSettings,
        config: AIConfig
    ) async -> AIOutcome<FilmLogResult> {
        let local = OfflineAI.logResult(image: image, edit: edit)
        guard config.canUseGemini else {
            let note = config.offline ? GeminiError.offline.note : GeminiError.missingKey.note
            return AIOutcome(value: local, usedOffline: true, note: note)
        }
        let prompt = captionPrompt(edit: edit)
        do {
            let result: FilmLogResult = try await GeminiClient.shared.generateJSON(
                prompt: prompt,
                images: [image],
                schema: AISchemas.log,
                cacheKey: "log|\(signature(image))",
                ttl: 1800,
                apiKey: config.apiKey,
                model: config.model
            )
            return AIOutcome(value: result, usedOffline: false, note: nil)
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

    private static func scenePrompt(horizonLevel: Bool, imageAspect: CGFloat) -> String { "Analyze this photo for framing and composition." }
    private static func critiquePrompt(edit: EditSettings) -> String { "Critique this photo and suggest improvements." }
    private static func lookPromptText(vibe: String) -> String { "Suggest a film look for: \(vibe)" }
    private static func reframePrompt(imageAspect: CGFloat) -> String { "Suggest a reframe crop for this photo." }
    private static func curationPrompt(count: Int) -> String { "Rank these photos and pick the best." }
    private static func captionPrompt(edit: EditSettings) -> String { "Generate a film log entry for this photo." }
    private static func sanitize(_ raw: AISceneAnalysis, fallback: AISceneAnalysis) -> AISceneAnalysis { raw }
}
