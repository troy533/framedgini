import Foundation
import UIKit

// MARK: - Normalized rectangle (top-left origin, 0...1)

struct NormalizedRect: Codable, Hashable {
    var x: Double
    var y: Double
    var width: Double
    var height: Double

    init(x: Double, y: Double, width: Double, height: Double) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }

    init(_ rect: CGRect) {
        self.x = Double(rect.minX)
        self.y = Double(rect.minY)
        self.width = Double(rect.width)
        self.height = Double(rect.height)
    }

    static let full = NormalizedRect(x: 0, y: 0, width: 1, height: 1)
    static let center = NormalizedRect(x: 0.16, y: 0.18, width: 0.68, height: 0.6)

    var cgRect: CGRect {
        let cx = min(max(x, 0), 1)
        let cy = min(max(y, 0), 1)
        let cw = min(max(width, 0.01), 1 - cx)
        let ch = min(max(height, 0.01), 1 - cy)
        return CGRect(x: cx, y: cy, width: max(0.01, cw), height: max(0.01, ch))
    }

    var midX: Double { x + width / 2 }
    var midY: Double { y + height / 2 }
    var isFullFrame: Bool { width >= 0.985 && height >= 0.985 }

    func clamped() -> NormalizedRect {
        NormalizedRect(cgRect)
    }
}

extension NormalizedRect {
    enum CodingKeys: String, CodingKey {
        case x, y, width, height
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let dx = (try? container.decode(Double.self, forKey: .x)) ?? 0.16
        let dy = (try? container.decode(Double.self, forKey: .y)) ?? 0.16
        let dw = (try? container.decode(Double.self, forKey: .width)) ?? 0.68
        let dh = (try? container.decode(Double.self, forKey: .height)) ?? 0.68
        self.init(x: dx, y: dy, width: dw, height: dh)
    }
}

// MARK: - Recipe (look + adjustments + effects + frame)

struct AIAdjustments: Codable, Hashable {
    var exposure: Double
    var contrast: Double
    var highlights: Double
    var shadows: Double
    var warmth: Double
    var tint: Double
    var vibrance: Double
    var clarity: Double
    var vignette: Double

    init(
        exposure: Double = 0,
        contrast: Double = 0,
        highlights: Double = 0,
        shadows: Double = 0,
        warmth: Double = 0,
        tint: Double = 0,
        vibrance: Double = 0,
        clarity: Double = 0,
        vignette: Double = 0
    ) {
        self.exposure = exposure
        self.contrast = contrast
        self.highlights = highlights
        self.shadows = shadows
        self.warmth = warmth
        self.tint = tint
        self.vibrance = vibrance
        self.clarity = clarity
        self.vignette = vignette
    }

    init(_ adjustments: PhotoAdjustments) {
        self.init(
            exposure: adjustments.exposure,
            contrast: adjustments.contrast,
            highlights: adjustments.highlights,
            shadows: adjustments.shadows,
            warmth: adjustments.warmth,
            tint: adjustments.tint,
            vibrance: adjustments.vibrance,
            clarity: adjustments.clarity,
            vignette: adjustments.vignette
        )
    }

    var photo: PhotoAdjustments {
        PhotoAdjustments(
            exposure: Self.unit(exposure),
            contrast: Self.unit(contrast),
            highlights: Self.unit(highlights),
            shadows: Self.unit(shadows),
            warmth: Self.unit(warmth),
            tint: Self.unit(tint),
            vibrance: Self.unit(vibrance),
            clarity: Self.unit(clarity),
            vignette: Self.unit(vignette)
        )
    }

    static func unit(_ value: Double) -> Double {
        min(1, max(-1, value))
    }
}

extension AIAdjustments {
    enum CodingKeys: String, CodingKey {
        case exposure, contrast, highlights, shadows, warmth, tint, vibrance, clarity, vignette
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            exposure: (try? c.decode(Double.self, forKey: .exposure)) ?? 0,
            contrast: (try? c.decode(Double.self, forKey: .contrast)) ?? 0,
            highlights: (try? c.decode(Double.self, forKey: .highlights)) ?? 0,
            shadows: (try? c.decode(Double.self, forKey: .shadows)) ?? 0,
            warmth: (try? c.decode(Double.self, forKey: .warmth)) ?? 0,
            tint: (try? c.decode(Double.self, forKey: .tint)) ?? 0,
            vibrance: (try? c.decode(Double.self, forKey: .vibrance)) ?? 0,
            clarity: (try? c.decode(Double.self, forKey: .clarity)) ?? 0,
            vignette: (try? c.decode(Double.self, forKey: .vignette)) ?? 0
        )
    }
}

struct AIEffects: Codable, Hashable {
    var grain: Double
    var lightLeak: Double
    var halation: Double
    var dust: Double

    init(grain: Double = 0.24, lightLeak: Double = 0, halation: Double = 0, dust: Double = 0) {
        self.grain = grain
        self.lightLeak = lightLeak
        self.halation = halation
        self.dust = dust
    }

    init(_ effects: FilmEffects) {
        self.init(
            grain: effects.grain,
            lightLeak: effects.lightLeak,
            halation: effects.halation,
            dust: effects.dust
        )
    }

    var film: FilmEffects {
        FilmEffects(
            grain: Self.amount(grain),
            lightLeak: Self.amount(lightLeak),
            halation: Self.amount(halation),
            dust: Self.amount(dust)
        )
    }

    static func amount(_ value: Double) -> Double {
        min(1, max(0, value))
    }
}

extension AIEffects {
    enum CodingKeys: String, CodingKey {
        case grain, lightLeak, halation, dust
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            grain: (try? c.decode(Double.self, forKey: .grain)) ?? 0.24,
            lightLeak: (try? c.decode(Double.self, forKey: .lightLeak)) ?? 0,
            halation: (try? c.decode(Double.self, forKey: .halation)) ?? 0,
            dust: (try? c.decode(Double.self, forKey: .dust)) ?? 0
        )
    }
}

struct AIRecipe: Codable, Hashable {
    var look: String
    var adjustments: AIAdjustments
    var effects: AIEffects
    var frameStyle: String
    var frameThickness: Double
    var dateStamp: Bool

    init(
        look: String = "honey",
        adjustments: AIAdjustments = AIAdjustments(),
        effects: AIEffects = AIEffects(),
        frameStyle: String = "white",
        frameThickness: Double = 0.45,
        dateStamp: Bool = false
    ) {
        self.look = look
        self.adjustments = adjustments
        self.effects = effects
        self.frameStyle = frameStyle
        self.frameThickness = frameThickness
        self.dateStamp = dateStamp
    }

    init(_ edit: EditSettings) {
        self.init(
            look: edit.look.rawValue,
            adjustments: AIAdjustments(edit.adjustments),
            effects: AIEffects(edit.effects),
            frameStyle: edit.frameStyle.rawValue,
            frameThickness: min(1, max(0, edit.frameThickness)),
            dateStamp: edit.dateStamp
        )
    }

    var filmLook: FilmLook {
        FilmLook.parse(look) ?? .honey
    }

    var frame: FrameStyle {
        FrameStyle.parse(frameStyle) ?? .white
    }

    var frameThicknessClamped: Double {
        min(1, max(0, frameThickness))
    }

    func apply(to current: EditSettings) -> EditSettings {
        var next = current
        next.look = filmLook
        next.adjustments = adjustments.photo
        next.effects = effects.film
        next.frameStyle = frame
        next.frameThickness = frameThicknessClamped
        next.dateStamp = dateStamp
        return next
    }

    func summaryLine() -> String {
        let parts: [String] = [
            filmLook.name,
            String(format: "EV %+.2f", AIAdjustments.unit(adjustments.exposure)),
            String(format: "Warmth %+.2f", AIAdjustments.unit(adjustments.warmth)),
            "Grain \(Int((AIEffects.amount(effects.grain) * 100).rounded()))%",
            frame.name
        ]
        return parts.joined(separator: " · ")
    }
}

extension AIRecipe {
    enum CodingKeys: String, CodingKey {
        case look, adjustments, effects, frameStyle, frameThickness, dateStamp
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            look: (try? c.decode(String.self, forKey: .look)) ?? "honey",
            adjustments: (try? c.decode(AIAdjustments.self, forKey: .adjustments)) ?? AIAdjustments(),
            effects: (try? c.decode(AIEffects.self, forKey: .effects)) ?? AIEffects(),
            frameStyle: (try? c.decode(String.self, forKey: .frameStyle)) ?? "white",
            frameThickness: (try? c.decode(Double.self, forKey: .frameThickness)) ?? 0.45,
            dateStamp: (try? c.decode(Bool.self, forKey: .dateStamp)) ?? false
        )
    }
}

// MARK: - Scene analysis

struct SceneSubject: Codable, Hashable, Identifiable {
    var label: String
    var kind: String
    var rect: NormalizedRect
    var confidence: Double
    var leaderCue: String

    init(
        label: String,
        kind: String = "object",
        rect: NormalizedRect,
        confidence: Double = 0.8,
        leaderCue: String = ""
    ) {
        self.label = label
        self.kind = kind
        self.rect = rect
        self.confidence = confidence
        self.leaderCue = leaderCue
    }

    var id: String {
        "\(label)-\(Int(rect.x * 1000))-\(Int(rect.y * 1000))"
    }
}

extension SceneSubject {
    enum CodingKeys: String, CodingKey {
        case label, kind, rect, confidence, leaderCue
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            label: (try? c.decode(String.self, forKey: .label)) ?? "Subject",
            kind: (try? c.decode(String.self, forKey: .kind)) ?? "object",
            rect: (try? c.decode(NormalizedRect.self, forKey: .rect))
                ?? NormalizedRect(x: 0.32, y: 0.3, width: 0.36, height: 0.36),
            confidence: min(1, max(0, (try? c.decode(Double.self, forKey: .confidence)) ?? 0.75)),
            leaderCue: (try? c.decode(String.self, forKey: .leaderCue)) ?? ""
        )
    }
}

struct AISceneAnalysis: Codable, Hashable {
    var summary: String
    var lighting: String
    var mood: String
    var subjects: [SceneSubject]
    var smartCrop: NormalizedRect
    var targetConfidence: Double
    var aspect: String
    var zoom: Double
    var tips: [String]
    var coachNote: String
    var recipe: AIRecipe
    var caption: String
    var tags: [String]
    var locationMood: String
    var shotNote: String

    init(
        summary: String,
        lighting: String = "",
        mood: String = "",
        subjects: [SceneSubject] = [],
        smartCrop: NormalizedRect = .center,
        targetConfidence: Double = 0.5,
        aspect: String = "3:4",
        zoom: Double = 1,
        tips: [String] = [],
        coachNote: String = "",
        recipe: AIRecipe = AIRecipe(),
        caption: String = "",
        tags: [String] = [],
        locationMood: String = "",
        shotNote: String = ""
    ) {
        self.summary = summary
        self.lighting = lighting
        self.mood = mood
        self.subjects = subjects
        self.smartCrop = smartCrop
        self.targetConfidence = targetConfidence
        self.aspect = aspect
        self.zoom = zoom
        self.tips = tips
        self.coachNote = coachNote
        self.recipe = recipe
        self.caption = caption
        self.tags = tags
        self.locationMood = locationMood
        self.shotNote = shotNote
    }

    var cameraAspect: CameraAspectRatio {
        CameraAspectRatio.parse(aspect) ?? .portrait34
    }

    var primaryTip: String {
        if let first = tips.first, !first.isEmpty { return first }
        if !coachNote.isEmpty { return coachNote }
        return "Framing looks balanced"
    }
}

extension AISceneAnalysis {
    enum CodingKeys: String, CodingKey {
        case summary, lighting, mood, subjects, smartCrop, targetConfidence, aspect, zoom, tips, coachNote
        case recipe, caption, tags, locationMood, shotNote
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let tips = (try? c.decode([String].self, forKey: .tips)) ?? []
        let coachNote = (try? c.decode(String.self, forKey: .coachNote)) ?? ""
        self.init(
            summary: (try? c.decode(String.self, forKey: .summary)) ?? "Scene analyzed.",
            lighting: (try? c.decode(String.self, forKey: .lighting)) ?? "",
            mood: (try? c.decode(String.self, forKey: .mood)) ?? "",
            subjects: (try? c.decode([SceneSubject].self, forKey: .subjects)) ?? [],
            smartCrop: (try? c.decode(NormalizedRect.self, forKey: .smartCrop)) ?? .center,
            targetConfidence: min(1, max(0, (try? c.decode(Double.self, forKey: .targetConfidence)) ?? 0.5)),
            aspect: (try? c.decode(String.self, forKey: .aspect)) ?? "3:4",
            zoom: (try? c.decode(Double.self, forKey: .zoom)) ?? 1,
            tips: tips.filter { !$0.isEmpty },
            coachNote: coachNote,
            recipe: (try? c.decode(AIRecipe.self, forKey: .recipe)) ?? AIRecipe(),
            caption: (try? c.decode(String.self, forKey: .caption)) ?? "",
            tags: ((try? c.decode([String].self, forKey: .tags)) ?? []).filter { !$0.isEmpty },
            locationMood: (try? c.decode(String.self, forKey: .locationMood)) ?? "",
            shotNote: (try? c.decode(String.self, forKey: .shotNote)) ?? ""
        )
    }
}

// MARK: - Critique

struct CritiqueFix: Codable, Hashable, Identifiable {
    var id: String
    var title: String
    var detail: String
    var hasRecipe: Bool
    var hasCrop: Bool
    var recipe: AIRecipe
    var crop: NormalizedRect

    init(
        id: String = UUID().uuidString,
        title: String,
        detail: String,
        hasRecipe: Bool = false,
        hasCrop: Bool = false,
        recipe: AIRecipe = AIRecipe(),
        crop: NormalizedRect = .full
    ) {
        self.id = id
        self.title = title
        self.detail = detail
        self.hasRecipe = hasRecipe
        self.hasCrop = hasCrop
        self.recipe = recipe
        self.crop = crop
    }
}

extension CritiqueFix {
    enum CodingKeys: String, CodingKey {
        case id, title, detail, hasRecipe, hasCrop, recipe, crop
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            id: (try? c.decode(String.self, forKey: .id)) ?? UUID().uuidString,
            title: (try? c.decode(String.self, forKey: .title)) ?? "Apply fix",
            detail: (try? c.decode(String.self, forKey: .detail)) ?? "",
            hasRecipe: (try? c.decode(Bool.self, forKey: .hasRecipe)) ?? false,
            hasCrop: (try? c.decode(Bool.self, forKey: .hasCrop)) ?? false,
            recipe: (try? c.decode(AIRecipe.self, forKey: .recipe)) ?? AIRecipe(),
            crop: (try? c.decode(NormalizedRect.self, forKey: .crop)) ?? .full
        )
    }
}

struct PhotoCritique: Codable, Hashable {
    var overall: Double
    var composition: Double
    var light: Double
    var story: Double
    var compositionNote: String
    var lightNote: String
    var storyNote: String
    var strengths: [String]
    var improvements: [String]
    var fixes: [CritiqueFix]

    init(
        overall: Double = 7,
        composition: Double = 7,
        light: Double = 7,
        story: Double = 7,
        compositionNote: String = "",
        lightNote: String = "",
        storyNote: String = "",
        strengths: [String] = [],
        improvements: [String] = [],
        fixes: [CritiqueFix] = []
    ) {
        self.overall = overall
        self.composition = composition
        self.light = light
        self.story = story
        self.compositionNote = compositionNote
        self.lightNote = lightNote
        self.storyNote = storyNote
        self.strengths = strengths
        self.improvements = improvements
        self.fixes = fixes
    }
}

extension PhotoCritique {
    enum CodingKeys: String, CodingKey {
        case overall, composition, light, story
        case compositionNote, lightNote, storyNote
        case strengths, improvements, fixes
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func score(_ key: CodingKeys) -> Double {
            min(10, max(1, (try? c.decode(Double.self, forKey: key)) ?? 7))
        }
        self.init(
            overall: score(.overall),
            composition: score(.composition),
            light: score(.light),
            story: score(.story),
            compositionNote: (try? c.decode(String.self, forKey: .compositionNote)) ?? "",
            lightNote: (try? c.decode(String.self, forKey: .lightNote)) ?? "",
            storyNote: (try? c.decode(String.self, forKey: .storyNote)) ?? "",
            strengths: (try? c.decode([String].self, forKey: .strengths)) ?? [],
            improvements: (try? c.decode([String].self, forKey: .improvements)) ?? [],
            fixes: (try? c.decode([CritiqueFix].self, forKey: .fixes)) ?? []
        )
    }
}

// MARK: - Natural language look prompt

struct LookPromptResult: Codable, Hashable {
    var vibe: String
    var explanation: String
    var recipe: AIRecipe

    init(vibe: String, explanation: String, recipe: AIRecipe) {
        self.vibe = vibe
        self.explanation = explanation
        self.recipe = recipe
    }
}

extension LookPromptResult {
    enum CodingKeys: String, CodingKey {
        case vibe, explanation, recipe
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            vibe: (try? c.decode(String.self, forKey: .vibe)) ?? "",
            explanation: (try? c.decode(String.self, forKey: .explanation)) ?? "",
            recipe: (try? c.decode(AIRecipe.self, forKey: .recipe)) ?? AIRecipe()
        )
    }
}

// MARK: - Reframe

struct ReframeOption: Codable, Hashable, Identifiable {
    var id: String
    var title: String
    var rationale: String
    var aspect: String
    var zoom: Double
    var crop: NormalizedRect

    init(
        id: String = UUID().uuidString,
        title: String,
        rationale: String,
        aspect: String,
        zoom: Double,
        crop: NormalizedRect
    ) {
        self.id = id
        self.title = title
        self.rationale = rationale
        self.aspect = aspect
        self.zoom = zoom
        self.crop = crop
    }

    var cameraAspect: CameraAspectRatio {
        CameraAspectRatio.parse(aspect) ?? .portrait34
    }
}

extension ReframeOption {
    enum CodingKeys: String, CodingKey {
        case id, title, rationale, aspect, zoom, crop
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            id: (try? c.decode(String.self, forKey: .id)) ?? UUID().uuidString,
            title: (try? c.decode(String.self, forKey: .title)) ?? "Crop",
            rationale: (try? c.decode(String.self, forKey: .rationale)) ?? "",
            aspect: (try? c.decode(String.self, forKey: .aspect)) ?? "3:4",
            zoom: (try? c.decode(Double.self, forKey: .zoom)) ?? 1,
            crop: ((try? c.decode(NormalizedRect.self, forKey: .crop)) ?? .center).clamped()
        )
    }
}

struct ReframeResult: Codable, Hashable {
    var options: [ReframeOption]

    init(options: [ReframeOption]) {
        self.options = options
    }
}

extension ReframeResult {
    enum CodingKeys: String, CodingKey {
        case options
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(options: (try? c.decode([ReframeOption].self, forKey: .options)) ?? [])
    }
}

// MARK: - Curation / best shot picker

struct CurationItem: Codable, Hashable, Identifiable {
    var index: Int
    var score: Double
    var composition: Double
    var exposure: Double
    var note: String

    var id: Int { index }
}

extension CurationItem {
    enum CodingKeys: String, CodingKey {
        case index, score, composition, exposure, note
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            index: (try? c.decode(Int.self, forKey: .index)) ?? 1,
            score: min(10, max(1, (try? c.decode(Double.self, forKey: .score)) ?? 6)),
            composition: min(10, max(1, (try? c.decode(Double.self, forKey: .composition)) ?? 6)),
            exposure: min(10, max(1, (try? c.decode(Double.self, forKey: .exposure)) ?? 6)),
            note: (try? c.decode(String.self, forKey: .note)) ?? ""
        )
    }
}

struct CurationResult: Codable, Hashable {
    var ranking: [CurationItem]
    var summary: String

    init(ranking: [CurationItem], summary: String) {
        self.ranking = ranking
        self.summary = summary
    }
}

extension CurationResult {
    enum CodingKeys: String, CodingKey {
        case ranking, summary
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            ranking: (try? c.decode([CurationItem].self, forKey: .ranking)) ?? [],
            summary: (try? c.decode(String.self, forKey: .summary)) ?? ""
        )
    }
}

// MARK: - Film log / captions

struct FilmLogResult: Codable, Hashable {
    var caption: String
    var tags: [String]
    var locationMood: String
    var shotNote: String

    init(caption: String = "", tags: [String] = [], locationMood: String = "", shotNote: String = "") {
        self.caption = caption
        self.tags = tags
        self.locationMood = locationMood
        self.shotNote = shotNote
    }
}

extension FilmLogResult {
    enum CodingKeys: String, CodingKey {
        case caption, tags, locationMood, shotNote
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            caption: (try? c.decode(String.self, forKey: .caption)) ?? "",
            tags: ((try? c.decode([String].self, forKey: .tags)) ?? []).filter { !$0.isEmpty },
            locationMood: (try? c.decode(String.self, forKey: .locationMood)) ?? "",
            shotNote: (try? c.decode(String.self, forKey: .shotNote)) ?? ""
        )
    }
}

struct FilmLogEntry: Codable, Hashable, Identifiable {
    var id: UUID
    var createdAt: Date
    var caption: String
    var tags: [String]
    var locationMood: String
    var shotNote: String
    var look: String
    var frame: String
    var aspect: String

    init(
        id: UUID = UUID(),
        createdAt: Date = Date(),
        caption: String,
        tags: [String],
        locationMood: String,
        shotNote: String,
        look: String,
        frame: String,
        aspect: String
    ) {
        self.id = id
        self.createdAt = createdAt
        self.caption = caption
        self.tags = tags
        self.locationMood = locationMood
        self.shotNote = shotNote
        self.look = look
        self.frame = frame
        self.aspect = aspect
    }

    var metadataText: String {
        var lines: [String] = []
        if !caption.isEmpty { lines.append("Caption: \(caption)") }
        if !tags.isEmpty { lines.append("Tags: \(tags.joined(separator: ", "))") }
        if !locationMood.isEmpty { lines.append("Mood: \(locationMood)") }
        if !shotNote.isEmpty { lines.append("Note: \(shotNote)") }
        lines.append("Film: \(look) · Frame: \(frame) · \(aspect)")
        return lines.joined(separator: "\n")
    }
}

// MARK: - Configuration snapshot (safe to pass across tasks)

struct AIConfig {
    let apiKey: String
    let model: GeminiModel
    let offline: Bool

    init(settings: SettingsStore) {
        self.apiKey = settings.trimmedKey
        self.model = settings.model
        self.offline = settings.offlineMode
    }

    init(apiKey: String, model: GeminiModel = .flash, offline: Bool = false) {
        self.apiKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        self.model = model
        self.offline = offline
    }

    var canUseGemini: Bool {
        !offline && !apiKey.isEmpty
    }
}

struct AIOutcome<Value> {
    let value: Value
    let usedOffline: Bool
    let note: String?
}