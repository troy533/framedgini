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
            if result.fixes.isEmpty {
                result.fixes = local.fixes
            }
            if result.overall < 1 || result.overall > 10 { result.overall = local.overall }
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
        guard config.canUseGemini else {
            let note = config.offline ? GeminiError.offline.note : GeminiError.missingKey.note
            return AIOutcome(value: local, usedOffline: true, note: note)
        }
        let prompt = lookPromptText(vibe: text)
        var images: [UIImage] = []
        if let image { images = [image] }
        let key = "\(text.lowercased())|\(image.map { signature($0) } ?? "noimg")"
        do {
            let result: LookPromptResult = try await GeminiClient.shared.generateJSON(
                prompt: prompt,
                images: images,
                schema: AISchemas.lookPrompt,
                cacheKey: "vibe|\(key)",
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
            let valid = result.options
                .map { option -> ReframeOption in
                    var next = option
                    next.crop = option.crop.clamped()
                    next.zoom = OfflineAI.snapZoom(option.zoom)
                    if next.aspect.isEmpty { next.aspect = "3:4" }
                    return next
                }
                .filter { $0.crop.width > 0.06 && $0.crop.height > 0.06 }
            guard !valid.isEmpty else {
                return AIOutcome(value: local, usedOffline: true, note: "Gemini returned no usable crops. Using on-device Vision.")
            }
            return AIOutcome(value: ReframeResult(options: Array(valid.prefix(5))), usedOffline: false, note: nil)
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
        guard !images.isEmpty else {
            return AIOutcome(value: local, usedOffline: true, note: nil)
        }
        guard config.canUseGemini else {
            let note = config.offline ? GeminiError.offline.note : GeminiError.missingKey.note
            return AIOutcome(value: local, usedOffline: true, note: note)
        }
        let batch = Array(images.prefix(6))
        let prompt = curationPrompt(count: batch.count)
        let key = batch.map { signature($0) }.joined(separator: ",")
        do {
            let result: CurationResult = try await GeminiClient.shared.generateJSON(
                prompt: prompt,
                images: batch,
                schema: AISchemas.curation,
                cacheKey: "curate|\(key)",
                ttl: 900,
                apiKey: config.apiKey,
                model: config.model
            )
            let valid = result.ranking.filter { $0.index >= 1 && $0.index <= batch.count }
            guard !valid.isEmpty else {
                return AIOutcome(value: local, usedOffline: true, note: "Gemini returned no ranking. Using on-device analysis.")
            }
            var seen = Set<Int>()
            var unique: [CurationItem] = []
            for item in valid.sorted(by: { $0.score > $1.score }) where !seen.contains(item.index) {
                seen.insert(item.index)
                unique.append(item)
            }
            return AIOutcome(value: CurationResult(ranking: unique, summary: result.summary), usedOffline: false, note: nil)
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
            var result: FilmLogResult = try await GeminiClient.shared.generateJSON(
                prompt: prompt,
                images: [image],
                schema: AISchemas.log,
                cacheKey: "log|\(signature(image))|\(edit.look.rawValue)",
                ttl: 1800,
                apiKey: config.apiKey,
                model: config.model
            )
            if result.caption.isEmpty { result.caption = local.caption }
            if result.tags.isEmpty { result.tags = local.tags }
            if result.locationMood.isEmpty { result.locationMood = local.locationMood }
            if result.shotNote.isEmpty { result.shotNote = local.shotNote }
            return AIOutcome(value: result, usedOffline: false, note: nil)
        } catch let error as GeminiError {
            return AIOutcome(value: local, usedOffline: true, note: error.note)
        } catch {
            return AIOutcome(value: local, usedOffline: true, note: GeminiError.network.note)
        }
    }

    // MARK: - Sanitize Gemini scene output

    private static func sanitize(_ raw: AISceneAnalysis, fallback: AISceneAnalysis) -> AISceneAnalysis {
        var result = raw
        result.smartCrop = raw.smartCrop.clamped()
        result.subjects = raw.subjects.map { subject in
            var next = subject
            next.rect = subject.rect.clamped()
            if next.leaderCue.isEmpty { next.leaderCue = LocalVision.directionCue(for: subject.rect.cgRect) }
            return next
        }
        if result.subjects.isEmpty { result.subjects = fallback.subjects }
        if CameraAspectRatio.parse(result.aspect) == nil {
            result.aspect = fallback.aspect
        }
        result.zoom = OfflineAI.snapZoom(result.zoom)
        if result.tips.isEmpty { result.tips = fallback.tips }
        if result.summary.isEmpty { result.summary = fallback.summary }
        if result.caption.isEmpty { result.caption = fallback.caption }
        if result.tags.isEmpty { result.tags = fallback.tags }
        return result
    }

    private static func signature(_ image: UIImage) -> String {
        "\(Int(image.size.width.rounded()))x\(Int(image.size.height.rounded()))-\(UInt(bitPattern: image.hashValue))"
    }

    // MARK: - Prompts

    private static func scenePrompt(horizonLevel: Bool, imageAspect: CGFloat) -> String {
        """
        You are Framed, an expert film photographer, composition coach and colorist.
        Analyze the attached camera frame. Coordinates are normalized with a TOP-LEFT origin: x and y from 0 to 1.
        Frame orientation: imageAspect \(String(format: "%.3f", Double(imageAspect))) (width divided by height). Horizon is \(horizonLevel ? "level" : "tilted").
        Reply with JSON that matches the response schema exactly.

        Rules:
        - subjects: up to 4 main subjects. Detect faces, textures, architecture, leading lines, objects and light. label = 1-3 words. kind = one of "face", "texture", "architecture", "leadingLines", "object", "light". rect = tight box around the subject. confidence = 0 to 1. leaderCue = short direction from frame center, e.g. "upper left", "right", "center".
        - smartCrop: the best composition crop as x, y, width, height inside the frame (0 to 1). Keep the subject strong and leave natural negative space.
        - aspect: best output aspect: "3:4", "4:3", "16:9" or "1:1".
        - zoom: best lens suggestion: exactly one of 0.5, 1, 2 or 5.
        - tips: up to 3 short live coaching prompts, max 6 words each. Examples: "Level horizon", "Step back", "Isolate the texture", "Move your phone up", "Move closer".
        - coachNote: one sentence about framing.
        - lighting: short phrase. mood: short phrase. summary: one sentence about what you see.
        - recipe: film look + complete grading recipe:
          look = one of honey, sienna, archive, clear, neo, portra400, cinestill800t, ilfordHP5.
          adjustments: exposure, contrast, highlights, shadows, warmth, tint, vibrance, clarity, vignette, each between -1 and 1 (gentle, natural).
          effects: grain, lightLeak, halation, dust, each between 0 and 1. Pick realistic film character for the scene (for example grain around 0.2-0.4, halation on bright night highlights, subtle light leak only when it fits).
          frameStyle = one of white, cream, matteBlack, filmStrip. frameThickness = 0 to 1. dateStamp = true for retro or night disposable moods, else false.
        - caption: one short poetic caption under 12 words. tags: 3 to 5 lowercase mood/location tags. locationMood: short phrase. shotNote: one sentence about light and composition.
        """
    }

    private static func critiquePrompt(edit: EditSettings) -> String {
        """
        You are Framed, a sharp but kind photo editor. Critique the attached edited photo.
        Current edit: look = \(edit.look.name), frame = \(edit.frameStyle.name), grain = \(String(format: "%.2f", edit.effects.grain)), dateStamp = \(edit.dateStamp).
        Reply with JSON that matches the response schema exactly.

        Rules:
        - overall, composition, light, story: scores from 1 to 10 (decimals allowed).
        - compositionNote, lightNote, storyNote: one sentence each.
        - strengths: 2 or 3 short points. improvements: 2 or 3 short points.
        - fixes: 2 to 4 one-tap fixes. Each fix has title (max 4 words), detail (max 12 words), hasRecipe (true if it changes look/grade/effects/frame), hasCrop (true if it changes framing), recipe (complete resulting recipe when hasRecipe is true; otherwise repeat the current recipe as best you can), crop (normalized top-left x,y,width,height inside 0..1 when hasCrop is true; otherwise use 0,0,1,1).
        - recipe fields: look one of honey, sienna, archive, clear, neo, portra400, cinestill800t, ilfordHP5; adjustments each -1..1; effects each 0..1; frameStyle one of white, cream, matteBlack, filmStrip; frameThickness 0..1; dateStamp boolean.
        """
    }

    private static func lookPromptText(vibe: String) -> String {
        """
        You are Framed, a film colorist. Translate the user's vibe into a real Framed film recipe.
        User vibe: "\(vibe)"
        Also look at the attached photo (if present) so the recipe fits its light and colors.
        Reply with JSON that matches the response schema exactly.

        Rules:
        - vibe: the echoed vibe in 2-5 words.
        - explanation: one or two sentences explaining the look, in plain language, max 30 words.
        - recipe: look one of honey, sienna, archive, clear, neo, portra400, cinestill800t, ilfordHP5.
          adjustments: exposure, contrast, highlights, shadows, warmth, tint, vibrance, clarity, vignette, each -1..1.
          effects: grain, lightLeak, halation, dust, each 0..1. Use light leaks, halation and dust only when the vibe asks for them (for example 90s disposable night, dusty archive).
          frameStyle: one of white, cream, matteBlack, filmStrip. frameThickness: 0..1. dateStamp: true for retro, 90s, 80s, disposable or archive vibes.
        """
    }

    private static func reframePrompt(imageAspect: CGFloat) -> String {
        """
        You are Framed, a composition coach. Propose 4 or 5 alternative crops for the attached photo.
        Photo aspect (width/height): \(String(format: "%.3f", Double(imageAspect))).
        Coordinates are normalized with a TOP-LEFT origin: x and y from 0 to 1.
        Reply with JSON that matches the response schema exactly.

        Rules:
        - Each option: title (max 4 words), rationale (max 12 words), aspect ("3:4", "4:3", "16:9" or "1:1"), zoom (lens suggestion: 0.5, 1, 2 or 5), crop (x, y, width, height inside 0..1).
        - Make each crop match its chosen aspect in pixel space: (width * photoWidth) / (height * photoHeight) should equal the aspect ratio.
        - Include: a centered hero crop, a crop placing the subject on a third, a tight detail crop, and one wide cinematic crop.
        - Keep the main subject inside the crop and never cut faces.
        """
    }

    private static func curationPrompt(count: Int) -> String {
        """
        You are Framed, a photo editor curating a burst. The \(count) attached photos are in order: Photo 1, Photo 2, ... Photo \(count).
        Rank ALL photos from best to worst by composition and exposure balance.
        Reply with JSON that matches the response schema exactly.

        Rules:
        - ranking: one item per photo. index = 1-based photo number. score = 1..10 overall. composition = 1..10. exposure = 1..10. note = one short sentence (max 12 words) why it ranks there.
        - Put the best shot first. summary: one sentence naming the best photo and why.
        """
    }

    private static func captionPrompt(edit: EditSettings) -> String {
        """
        You are Framed, a film journal writer. Look at the attached edited photo and write its film log.
        Applied film look: \(edit.look.name). Frame: \(edit.frameStyle.name). Date stamp: \(edit.dateStamp ? "on" : "off").
        Reply with JSON that matches the response schema exactly.

        Rules:
        - caption: one short poetic caption under 12 words, no hashtags, no quotes.
        - tags: 3 to 5 short lowercase mood, subject or location tags.
        - locationMood: 2-4 words describing the place or mood, e.g. "Quiet evening street".
        - shotNote: one or two sentences about light, composition and why the film look fits, max 28 words.
        """
    }
}
