import Foundation
import UIKit
import CoreImage

/// Offline fallbacks for AI Studio features. Used when Gemini API is unavailable
/// or the user has no API key configured.
enum OfflineAI {
    struct LookPromptResult {
        var look: FilmLook
        var frameStyle: FrameStyle
        var adjustments: PhotoAdjustments
        var effects: FilmEffects
        var dateStamp: Bool
        var caption: String
        var tags: [String]
        var shotNote: String
    }

    struct PhotoCritique {
        var summary: String
        var issues: [String]
        var fixes: [CritiqueFix]
        var score: Double
    }

    struct CritiqueFix {
        var title: String
        var description: String
        var hasRecipe: Bool
        var recipe: ShotCoachAdvice
        var hasCrop: Bool
        var crop: CritiqueCrop

        var isApplicable: Bool { hasRecipe || (hasCrop && !crop.isFullFrame) }
    }

    struct CritiqueCrop {
        var normalizedRect: CGRect
        var isFullFrame: Bool
        var cgRect: CGRect { normalizedRect }
    }

    struct ReframeResult {
        var cropRect: CGRect
        var suggestion: String
        var confidence: Double
    }

    struct CurationResult {
        var bestIndex: Int
        var ranking: [Int]
        var summary: String
    }

    struct FilmLogResult {
        var caption: String
        var tags: [String]
        var mood: String
        var shotNote: String
    }

    static func lookPrompt(text: String, image: UIImage?) -> LookPromptResult {
        let lower = text.lowercased()
        var look: FilmLook = .honey
        if lower.contains("cinema") || lower.contains("movie") || lower.contains("film noir") { look = .cine }
        else if lower.contains("warm") || lower.contains("golden") || lower.contains("sunset") { look = .honey }
        else if lower.contains("cool") || lower.contains("blue") || lower.contains("winter") { look = .sienna }
        else if lower.contains("bw") || lower.contains("black") || lower.contains("mono") { look = .arc }
        else if lower.contains("vintage") || lower.contains("retro") { look = .archive }
        else if lower.contains("clean") || lower.contains("bright") { look = .clear }
        else if lower.contains("vivid") || lower.contains("punchy") { look = .neo }
        let frameStyle: FrameStyle = lower.contains("black") ? .matteBlack : (lower.contains("film") ? .filmStrip : .white)
        let adjustments = PhotoAdjustments()
        let effects = FilmEffects()
        let dateStamp = lower.contains("date")
        let caption = ""
        let tags: [String] = []
        let shotNote = ""
        return LookPromptResult(look: look, frameStyle: frameStyle, adjustments: adjustments, effects: effects, dateStamp: dateStamp, caption: caption, tags: tags, shotNote: shotNote)
    }

    static func critique(image: UIImage, edit: EditSettings) -> PhotoCritique {
        let issues: [String] = []
        let fixes: [CritiqueFix] = []
        return PhotoCritique(summary: "Looks good.", issues: issues, fixes: fixes, score: 8.0)
    }

    static func reframe(image: UIImage) -> ReframeResult {
        ReframeResult(cropRect: CGRect(x: 0, y: 0, width: 1, height: 1), suggestion: "Center your subject", confidence: 0.8)
    }

    static func curation(images: [UIImage]) -> CurationResult {
        CurationResult(bestIndex: 0, ranking: Array(0..<images.count), summary: "Best shot selected.")
    }

    static func logResult(image: UIImage, edit: EditSettings) -> FilmLogResult {
        FilmLogResult(caption: "", tags: [], mood: "", shotNote: "")
    }

    static func snapZoom(_ value: Double) -> Double {
        min(10, max(1, value))
    }
}
