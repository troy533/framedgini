import UIKit

/// On-device fallback for every AI feature. Uses Vision saliency/faces and pixel metrics.
/// Real, deterministic output: nothing is a stub, and no feature ever hard-locks.
enum OfflineAI {
    // MARK: - Scene analysis

    static func sceneAnalysis(
        image: UIImage?,
        horizonLevel: Bool = true,
        imageAspect: CGFloat = 0.75
    ) -> AISceneAnalysis {
        let signals = image.map { LocalVision.signals(for: $0) }
        let brightness = signals?.brightness ?? 0.5
        let contrast = signals?.contrast ?? 0.4
        let sharpness = signals?.sharpness ?? 0.5
        let saturation = signals?.saturation ?? 0.4
        let warmth = signals?.warmth ?? 0.05
        let aspect = max(0.05, Double(imageAspect))

        let recipe = localRecipe(
            brightness: brightness,
            contrast: contrast,
            saturation: saturation,
            warmth: warmth,
            sharpness: sharpness
        )

        // Subject detection with labels and direction cues.
        var subjects: [SceneSubject] = []
        if let signals {
            for face in signals.faces.prefix(2) {
                let rect = NormalizedRect(face)
                subjects.append(SceneSubject(
                    label: "Face",
                    kind: "face",
                    rect: rect,
                    confidence: 0.92,
                    leaderCue: LocalVision.directionCue(for: face)
                ))
            }
            if let salient = signals.saliency.first {
                let rect = NormalizedRect(salient)
                var label = "Main subject"
                var kind = "object"
                if sharpness > 0.52 && saturation < 0.36 {
                    label = "Fine texture"
                    kind = "texture"
                } else if contrast > 0.52 {
                    label = "Architecture"
                    kind = "architecture"
                } else if rect.width > rect.height * 1.5 {
                    label = "Leading lines"
                    kind = "leadingLines"
                }
                subjects.append(SceneSubject(
                    label: label,
                    kind: kind,
                    rect: rect,
                    confidence: 0.8,
                    leaderCue: LocalVision.directionCue(for: salient)
                ))
            }
        }
        if subjects.isEmpty {
            subjects.append(SceneSubject(
                label: "Open scene",
                kind: "object",
                rect: .center,
                confidence: 0.6,
                leaderCue: "center"
            ))
        }

        let primaryCGRect = signals.flatMap { sig -> CGRect? in
            LocalVision.primarySubjectRect(from: sig, aspectLock: false, imageAspect: CGFloat(aspect))
        }
        let primary = primaryCGRect.map { NormalizedRect($0) } ?? NormalizedRect(x: 0.2, y: 0.2, width: 0.6, height: 0.55)

        // Smart crop + aspect + zoom recommendation.
        let recommendedAspect: CameraAspectRatio = primary.width > primary.height * 1.15 ? .landscape43 : .portrait34
        let crop = cropRect(
            around: primary,
            targetAspect: Double(recommendedAspect.ratio),
            imageAspect: aspect,
            placementX: 0.5,
            placementY: 0.44,
            minHeight: 0.46
        )
        let zoom = zoomSuggestion(for: primary)

        // Lighting + mood wording.
        let lighting: String
        if brightness < 0.30 {
            lighting = "Low, moody light"
        } else if brightness < 0.46 {
            lighting = "Soft low light"
        } else if brightness < 0.64 {
            lighting = "Balanced natural light"
        } else {
            lighting = "Bright, open light"
        }
        let mood: String
        if brightness < 0.32 {
            mood = "Quiet and moody"
        } else if brightness > 0.68 {
            mood = "Airy and clean"
        } else if warmth > 0.1 {
            mood = "Warm and calm"
        } else {
            mood = "Natural and quiet"
        }
        let summary: String
        if let first = subjects.first {
            summary = "\(first.label) \(first.leaderCue.isEmpty ? "in frame" : "in the \(first.leaderCue)") · \(lighting.lowercased())."
        } else {
            summary = "\(lighting)."
        }

        // Live coaching tips.
        var tips: [String] = []
        if !horizonLevel {
            tips.append("Level horizon")
        }
        if let primaryRect = primaryCGRect {
            if primaryRect.width > 0.74 {
                tips.append("Step back")
            } else if primaryRect.width < 0.2 {
                tips.append("Move closer")
            } else if sharpness > 0.5 && (saturation < 0.34 || contrast > 0.52) {
                tips.append("Isolate the texture")
            } else if primaryRect.midX < 0.42 {
                tips.append("Move your phone left")
            } else if primaryRect.midX > 0.58 {
                tips.append("Move your phone right")
            } else if primaryRect.midY < 0.36 {
                tips.append("Move your phone up")
            } else if primaryRect.midY > 0.6 {
                tips.append("Move your phone down")
            }
        }
        if brightness < 0.28 {
            tips.insert("Find more light", at: min(1, tips.count))
        }
        if sharpness < 0.28 {
            tips.append("Hold steady")
        }
        if tips.isEmpty {
            tips.append("Framing looks balanced")
        }
        tips = Array(tips.prefix(3))

        let caption: String
        if brightness < 0.32 {
            caption = "Low light, soft grain, a quiet moment."
        } else if brightness > 0.7 {
            caption = "Clean light and open air."
        } else if warmth > 0.12 {
            caption = "Warm light on an ordinary day."
        } else {
            caption = "Gentle light, honest color."
        }
        let tags: [String] = {
            var result = [recipe.filmLook.name.lowercased(), "film"]
            result.append(brightness < 0.35 ? "lowlight" : (brightness > 0.68 ? "bright" : "natural-light"))
            result.append(warmth > 0.1 ? "warm" : (warmth < -0.08 ? "cool" : "neutral"))
            if !subjects.isEmpty { result.append(subjects[0].kind.lowercased()) }
            return Array(result.prefix(5))
        }()
        let locationMood: String = brightness < 0.33 ? "Evening quiet" : (brightness > 0.7 ? "Bright open air" : "Everyday calm")

        return AISceneAnalysis(
            summary: summary,
            lighting: lighting,
            mood: mood,
            subjects: subjects,
            smartCrop: crop,
            aspect: recommendedAspect.rawValue,
            zoom: zoom,
            tips: tips,
            coachNote: tips.first ?? "Framing looks balanced",
            recipe: recipe,
            caption: caption,
            tags: tags,
            locationMood: locationMood,
            shotNote: "\(lighting). \(recipe.filmLook.name) fits the \(mood.lowercased()) mood."
        )
    }

    // MARK: - Natural language look prompt

    static func lookPrompt(text: String, image: UIImage?) -> LookPromptResult {
        let raw = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = raw.lowercased()
        let signals = image.map { LocalVision.signals(for: $0) }

        func has(_ words: [String]) -> Bool {
            words.contains { lower.contains($0) }
        }

        var look: FilmLook
        if has(["black and white", "black & white", "b&w", "bw", "mono", "noir", "ilford", "hp5"]) {
            look = .ilfordHP5
        } else if has(["cinestill", "800t", "night", "neon", "tungsten", "disposable", "90s", "80s", "party", "flash"]) {
            look = .cinestill800t
        } else if has(["portra", "portrait", "skin", "pastel", "wedding", "soft"]) {
            look = .portra400
        } else if has(["archive", "vintage", "faded", "retro", "old", "memory", "memories", "nostalg"]) {
            look = .archive
        } else if has(["sienna", "desert", "rust", "autumn", "sunset", "terracotta", "earth"]) {
            look = .sienna
        } else if has(["neo", "modern", "cyber", "editorial", "street", "moody", "cinematic", "teal", "cool"]) {
            look = .neo
        } else if has(["clear", "clean", "bright", "airy", "minimal", "fresh"]) {
            look = .clear
        } else if has(["honey", "golden", "warm", "sun", "sunny", "amber"]) {
            look = .honey
        } else if let sig = signals {
            look = localRecipe(
                brightness: sig.brightness,
                contrast: sig.contrast,
                saturation: sig.saturation,
                warmth: sig.warmth,
                sharpness: sig.sharpness
            ).filmLook
        } else {
            look = .honey
        }

        var adj = AIAdjustments()
        var eff = AIEffects()
        var frame = "white"

        switch look {
        case .original:
            adj = AIAdjustments()
            eff = AIEffects()
            frame = "white"
        case .honey:
            adj = AIAdjustments(exposure: 0.02, contrast: 0.08, highlights: -0.08, shadows: 0.08, warmth: 0.12, vibrance: 0.08, clarity: 0.06, vignette: 0.06)
            eff = AIEffects(grain: 0.22, lightLeak: 0.05, halation: 0.1, dust: 0.02)
            frame = "cream"
        case .sienna:
            adj = AIAdjustments(exposure: 0.03, contrast: 0.14, highlights: -0.1, shadows: 0.08, warmth: 0.16, tint: 0.02, vibrance: 0.06, clarity: 0.08, vignette: 0.12)
            eff = AIEffects(grain: 0.28, lightLeak: 0.1, halation: 0.12, dust: 0.03)
            frame = "cream"
        case .archive:
            adj = AIAdjustments(exposure: 0.05, contrast: -0.06, highlights: -0.14, shadows: 0.22, warmth: 0.06, tint: -0.02, vibrance: -0.14, clarity: -0.06, vignette: 0.14)
            eff = AIEffects(grain: 0.38, lightLeak: 0.12, halation: 0.14, dust: 0.2)
            frame = "cream"
        case .clear:
            adj = AIAdjustments(exposure: 0.04, contrast: 0.06, highlights: -0.14, shadows: 0.06, warmth: 0.0, vibrance: 0.0, clarity: 0.08, vignette: 0)
            eff = AIEffects(grain: 0.12, lightLeak: 0, halation: 0, dust: 0)
            frame = "white"
        case .neo:
            adj = AIAdjustments(exposure: -0.02, contrast: 0.16, highlights: -0.08, shadows: 0.02, warmth: -0.1, tint: -0.02, vibrance: 0.14, clarity: 0.14, vignette: 0.1)
            eff = AIEffects(grain: 0.18, lightLeak: 0, halation: 0.08, dust: 0)
            frame = "matteBlack"
        case .portra400:
            adj = AIAdjustments(exposure: 0.03, contrast: 0.04, highlights: -0.08, shadows: 0.1, warmth: 0.06, vibrance: 0.02, clarity: 0.04, vignette: 0.04)
            eff = AIEffects(grain: 0.2, lightLeak: 0.02, halation: 0.08, dust: 0)
            frame = "cream"
        case .cinestill800t:
            adj = AIAdjustments(exposure: 0.08, contrast: 0.1, highlights: -0.12, shadows: 0.16, warmth: -0.06, tint: 0.04, vibrance: 0.1, clarity: 0.08, vignette: 0.14)
            eff = AIEffects(grain: 0.3, lightLeak: 0.12, halation: 0.42, dust: 0.03)
            frame = "matteBlack"
        case .ilfordHP5:
            adj = AIAdjustments(exposure: 0.02, contrast: 0.18, highlights: -0.08, shadows: 0.1, warmth: 0.0, vibrance: 0.0, clarity: 0.16, vignette: 0.14)
            eff = AIEffects(grain: 0.4, lightLeak: 0, halation: 0.04, dust: 0.08)
            frame = "matteBlack"
        }

        var stamp = false
        var thickness = 0.45

        if has(["warm", "golden", "sun"]) { adj.warmth += 0.12; adj.highlights -= 0.04 }
        if has(["cool", "cold", "teal", "blue"]) { adj.warmth -= 0.14 }
        if has(["moody", "dark", "shadow", "low key", "lowkey"]) {
            adj.exposure -= 0.1
            adj.shadows += 0.16
            adj.contrast += 0.1
            adj.vignette += 0.12
            eff.grain += 0.06
        }
        if has(["bright", "airy", "light", "high key", "highkey"]) {
            adj.exposure += 0.12
            adj.highlights -= 0.12
            adj.clarity += 0.04
        }
        if has(["grain", "gritty", "analog", "film", "35mm"]) { eff.grain = max(eff.grain, 0.4) }
        if has(["leak", "flare"]) { eff.lightLeak = max(eff.lightLeak, 0.36) }
        if has(["bloom", "glow", "dreamy", "halation", "haze"]) { eff.halation = max(eff.halation, 0.36) }
        if has(["dust", "scratch", "worn", "aged"]) { eff.dust = max(eff.dust, 0.26) }
        if has(["polaroid", "instant", "white border"]) { frame = "white"; thickness = 0.6 }
        if has(["cream", "paper", "zine", "magazine"]) { frame = "cream" }
        if has(["matte black", "black border", "noir frame"]) { frame = "matteBlack" }
        if has(["strip", "contact sheet", "film border", "35mm border"]) { frame = "filmStrip" }
        if has(["date", "stamp", "90s", "80s", "disposable", "retro", "vintage"]) { stamp = true }
        if has(["thin border", "slim border"]) { thickness = 0.25 }
        if has(["thick border", "wide border"]) { thickness = 0.72 }

        let recipe = AIRecipe(
            look: look.rawValue,
            adjustments: AIAdjustments(
                exposure: AIAdjustments.unit(adj.exposure),
                contrast: AIAdjustments.unit(adj.contrast),
                highlights: AIAdjustments.unit(adj.highlights),
                shadows: AIAdjustments.unit(adj.shadows),
                warmth: AIAdjustments.unit(adj.warmth),
                tint: AIAdjustments.unit(adj.tint),
                vibrance: AIAdjustments.unit(adj.vibrance),
                clarity: AIAdjustments.unit(adj.clarity),
                vignette: AIAdjustments.unit(adj.vignette)
            ),
            effects: AIEffects(
                grain: AIEffects.amount(eff.grain),
                lightLeak: AIEffects.amount(eff.lightLeak),
                halation: AIEffects.amount(eff.halation),
                dust: AIEffects.amount(eff.dust)
            ),
            frameStyle: frame,
            frameThickness: min(1, max(0, thickness)),
            dateStamp: stamp
        )

        let explanation: String
        if raw.isEmpty {
            explanation = "Local recipe: \(recipe.summaryLine())."
        } else {
            explanation = "Local vibe match: \(recipe.summaryLine()). Add a Gemini key for deeper reading of your words and the scene."
        }
        return LookPromptResult(vibe: raw.isEmpty ? recipe.filmLook.name.lowercased() : raw, explanation: explanation, recipe: recipe)
    }

    // MARK: - Critique

    static func critique(image: UIImage, edit: EditSettings) -> PhotoCritique {
        let signals = LocalVision.signals(for: image)
        let imageAspect = Double(image.size.width / max(1, image.size.height))
        let subjectCGRect = LocalVision.primarySubjectRect(from: signals, imageAspect: CGFloat(imageAspect))
        let subjectRect = subjectCGRect.map { NormalizedRect($0) }
        let recipe = AIRecipe(edit)

        let centerOffset: Double = {
            guard let rect = subjectRect else { return 0.22 }
            return Double(hypot(CGFloat(rect.midX - 0.5), CGFloat(rect.midY - 0.5)))
        }()
        let composition = clampScore(8.4 - centerOffset * 4.0 + (subjectRect == nil ? -0.9 : 0.3))
        let light = clampScore(8.8 - abs(signals.brightness - 0.5) * 8.0 + signals.contrast * 0.8)
        let story = clampScore(
            6.4 + (subjectRect != nil ? 0.7 : 0.0) + (edit.look == .clear ? 0.0 : 0.4) + (edit.dateStamp ? 0.2 : 0)
        )
        let overall = clampScore((composition + light + story) / 3.0 + 0.15)

        let compositionNote: String
        if centerOffset < 0.06 {
            compositionNote = "Subject sits close to the center. Crop tighter for more punch."
        } else if centerOffset < 0.16 {
            compositionNote = "Subject is near a third. Strong, natural balance."
        } else {
            compositionNote = "Subject drifts to the edge. Recenter for balance."
        }

        let lightNote: String
        if signals.brightness < 0.3 {
            lightNote = "Scene is dark. Lift shadows and exposure a touch."
        } else if signals.brightness > 0.7 {
            lightNote = "Scene is bright. Pull highlights back to keep color."
        } else {
            lightNote = "Exposure sits in a good range. Highlights are safe."
        }

        let storyNote: String
        if edit.look == .clear {
            storyNote = "Clean look reads honest. A film look could add mood."
        } else {
            storyNote = "\(edit.look.name) gives the frame a clear film voice."
        }

        var strengths: [String] = []
        if composition >= 7 { strengths.append("Balanced framing") }
        if light >= 7 { strengths.append("Exposure holds detail") }
        if edit.look != .clear { strengths.append("Look adds mood") }
        if signals.sharpness > 0.45 { strengths.append("Sharp detail") }
        if strengths.isEmpty { strengths.append("Clear subject intent") }

        var improvements: [String] = []
        if light < 7.5 { improvements.append("Open the shadows") }
        if composition < 7.5 { improvements.append("Tighten the crop") }
        if edit.effects.grain < 0.16 { improvements.append("Add a little film grain") }
        if edit.dateStamp == false && edit.look != .clear { improvements.append("Try a date stamp") }

        var fixes: [CritiqueFix] = []

        // Fix 1: light.
        if light < 7.5 || signals.brightness < 0.36 || signals.brightness > 0.68 {
            var r = recipe
            if signals.brightness < 0.5 {
                r.adjustments.exposure = AIAdjustments.unit(r.adjustments.exposure + 0.14)
                r.adjustments.shadows = AIAdjustments.unit(r.adjustments.shadows + 0.24)
                r.adjustments.highlights = AIAdjustments.unit(r.adjustments.highlights - 0.08)
                fixes.append(CritiqueFix(
                    title: "Lift the shadows",
                    detail: "Raise exposure and open dark areas.",
                    hasRecipe: true,
                    hasCrop: false,
                    recipe: r,
                    crop: .full
                ))
            } else {
                r.adjustments.exposure = AIAdjustments.unit(r.adjustments.exposure - 0.14)
                r.adjustments.highlights = AIAdjustments.unit(r.adjustments.highlights - 0.24)
                r.adjustments.contrast = AIAdjustments.unit(r.adjustments.contrast + 0.06)
                fixes.append(CritiqueFix(
                    title: "Tame highlights",
                    detail: "Lower exposure and recover bright color.",
                    hasRecipe: true,
                    hasCrop: false,
                    recipe: r,
                    crop: .full
                ))
            }
        } else {
            var r = recipe
            r.adjustments.contrast = AIAdjustments.unit(r.adjustments.contrast + 0.1)
            r.adjustments.clarity = AIAdjustments.unit(r.adjustments.clarity + 0.1)
            fixes.append(CritiqueFix(
                title: "Add gentle contrast",
                detail: "A small contrast and clarity lift.",
                hasRecipe: true,
                hasCrop: false,
                recipe: r,
                crop: .full
            ))
        }

        // Fix 2: look suggestion.
        let suggested = localRecipe(
            brightness: signals.brightness,
            contrast: signals.contrast,
            saturation: signals.saturation,
            warmth: signals.warmth,
            sharpness: signals.sharpness
        )
        if suggested.filmLook != edit.look {
            var r = recipe
            r.look = suggested.look
            r.adjustments = suggested.adjustments
            r.effects = suggested.effects
            fixes.append(CritiqueFix(
                title: "Try \(suggested.filmLook.name)",
                detail: "Better fit for this light and mood.",
                hasRecipe: true,
                hasCrop: false,
                recipe: r,
                crop: .full
            ))
        }

        // Fix 3: crop.
        if let subjectRect {
            let crop = cropRect(
                around: subjectRect,
                targetAspect: 0.75,
                imageAspect: imageAspect,
                placementX: 0.5,
                placementY: 0.42,
                minHeight: 0.44
            )
            if centerOffset > 0.045 || !subjectRect.isFullFrame {
                fixes.append(CritiqueFix(
                    title: "Tighter subject crop",
                    detail: "Recenter the crop on the main subject.",
                    hasRecipe: false,
                    hasCrop: true,
                    recipe: recipe,
                    crop: crop
                ))
            }
        }

        return PhotoCritique(
            overall: overall,
            composition: composition,
            light: light,
            story: story,
            compositionNote: compositionNote,
            lightNote: lightNote,
            storyNote: storyNote,
            strengths: Array(strengths.prefix(3)),
            improvements: Array(improvements.prefix(3)),
            fixes: Array(fixes.prefix(4))
        )
    }

    // MARK: - Reframe

    static func reframe(image: UIImage) -> ReframeResult {
        let signals = LocalVision.signals(for: image)
        let imageAspect = Double(image.size.width / max(1, image.size.height))
        let primary = LocalVision.primarySubjectRect(from: signals, imageAspect: CGFloat(imageAspect))
        let subject = primary.map { NormalizedRect($0) } ?? NormalizedRect(x: 0.24, y: 0.22, width: 0.52, height: 0.52)

        let portraits = cropRect(around: subject, targetAspect: 0.75, imageAspect: imageAspect, placementX: 0.5, placementY: 0.42, minHeight: 0.48)
        let left = cropRect(around: subject, targetAspect: 0.75, imageAspect: imageAspect, placementX: 0.34, placementY: 0.42, minHeight: 0.52)
        let right = cropRect(around: subject, targetAspect: 0.75, imageAspect: imageAspect, placementX: 0.68, placementY: 0.42, minHeight: 0.52)
        let wide = cropRect(around: subject, targetAspect: 16.0 / 9.0, imageAspect: imageAspect, placementX: 0.48, placementY: 0.44, minHeight: 0.46)
        let square = cropRect(around: subject, targetAspect: 1.0, imageAspect: imageAspect, placementX: 0.5, placementY: 0.45, minHeight: 0.38)

        let options: [ReframeOption] = [
            ReframeOption(
                title: "Hero crop",
                rationale: "Centered subject with clean breathing room.",
                aspect: "3:4",
                zoom: zoomSuggestion(for: subject),
                crop: portraits
            ),
            ReframeOption(
                title: "Left third",
                rationale: "Subject on the left third, room to look into.",
                aspect: "3:4",
                zoom: 1,
                crop: left
            ),
            ReframeOption(
                title: "Right third",
                rationale: "Subject on the right third, more negative space.",
                aspect: "3:4",
                zoom: 1,
                crop: right
            ),
            ReframeOption(
                title: "Cinematic wide",
                rationale: "16:9 framing for a film-still feeling.",
                aspect: "16:9",
                zoom: 0.5,
                crop: wide
            ),
            ReframeOption(
                title: "Square detail",
                rationale: "Tight 1:1 crop on the focal point.",
                aspect: "1:1",
                zoom: 2,
                crop: square
            )
        ]
        return ReframeResult(options: options)
    }

    // MARK: - Curation / best shot picker

    static func curation(images: [UIImage]) -> CurationResult {
        guard !images.isEmpty else {
            return CurationResult(ranking: [], summary: "No photos selected.")
        }
        struct Scored {
            var index: Int
            var score: Double
            var composition: Double
            var exposure: Double
            var note: String
        }
        var scored: [Scored] = []
        for (offset, image) in images.enumerated() {
            let signals = LocalVision.signals(for: image)
            let imageAspect = CGFloat(image.size.width / max(1, image.size.height))
            let subject = LocalVision.primarySubjectRect(from: signals, imageAspect: imageAspect)
            let offsetFromCenter: Double = {
                guard let subject else { return 0.2 }
                return Double(hypot(subject.midX - 0.5, subject.midY - 0.5))
            }()
            let subjectArea: Double = {
                guard let subject else { return 0.12 }
                return Double(subject.width * subject.height)
            }()
            let composition = clampScore(6.2 + (subject == nil ? -0.6 : 1.0) - offsetFromCenter * 3.0 + (subjectArea > 0.06 && subjectArea < 0.55 ? 0.9 : 0.0))
            let exposure = clampScore(9.4 - abs(signals.brightness - 0.52) * 11.0 - max(0, 0.28 - signals.sharpness) * 8.0)
            let focus = clampScore(signals.sharpness * 10.0)
            let score = clampScore(composition * 0.45 + exposure * 0.35 + focus * 0.20)
            let note: String
            if score >= 8.2 {
                note = "Strong balance of subject, light and sharpness."
            } else if exposure < 6.5 {
                note = "Exposure drifts. Pick a frame with steadier light."
            } else if composition < 6.5 {
                note = "Subject placement is loose. Try a tighter frame."
            } else {
                note = "Solid frame. The leader has cleaner balance."
            }
            scored.append(Scored(index: offset + 1, score: score, composition: composition, exposure: exposure, note: note))
        }
        scored.sort { $0.score > $1.score }
        let ranking = scored.map { item in
            CurationItem(
                index: item.index,
                score: item.score,
                composition: item.composition,
                exposure: item.exposure,
                note: item.note
            )
        }
        let summary: String
        if let best = ranking.first {
            summary = "Photo \(best.index) leads on composition and exposure balance."
        } else {
            summary = "Ranking complete."
        }
        return CurationResult(ranking: ranking, summary: summary)
    }

    // MARK: - Film log

    static func logResult(image: UIImage, edit: EditSettings) -> FilmLogResult {
        let aspect = Double(image.size.width / max(1, image.size.height))
        let analysis = sceneAnalysis(image: image, imageAspect: CGFloat(aspect))
        var tags = analysis.tags
        let lookTag = edit.look.name.lowercased()
        if !tags.contains(lookTag) { tags.insert(lookTag, at: 0) }
        return FilmLogResult(
            caption: analysis.caption,
            tags: Array(tags.prefix(5)),
            locationMood: analysis.locationMood,
            shotNote: "\(edit.look.name) look, \(edit.frameStyle.name) frame. \(analysis.shotNote)"
        )
    }

    // MARK: - Shared helpers

    static func localRecipe(
        brightness: Double,
        contrast: Double,
        saturation: Double,
        warmth: Double,
        sharpness: Double
    ) -> AIRecipe {
        if brightness < 0.32 {
            return AIRecipe(
                look: "portra400",
                adjustments: AIAdjustments(exposure: 0.24, contrast: 0.05, highlights: -0.2, shadows: 0.28, warmth: 0.16, tint: 0.02, vibrance: 0.05, clarity: 0.08, vignette: 0.08),
                effects: AIEffects(grain: 0.36, lightLeak: 0.06, halation: 0.22, dust: 0.03),
                frameStyle: "cream"
            )
        }
        if brightness > 0.72 {
            return AIRecipe(
                look: "clear",
                adjustments: AIAdjustments(exposure: -0.14, contrast: 0.12, highlights: -0.24, shadows: 0.06, warmth: -0.02, vibrance: -0.06, clarity: 0.1, vignette: 0),
                effects: AIEffects(grain: 0.16, lightLeak: 0, halation: 0, dust: 0),
                frameStyle: "white"
            )
        }
        if warmth > 0.14 && saturation > 0.4 {
            return AIRecipe(
                look: "sienna",
                adjustments: AIAdjustments(exposure: 0.04, contrast: 0.14, highlights: -0.08, shadows: 0.08, warmth: 0.08, vibrance: 0.06, clarity: 0.08, vignette: 0.12),
                effects: AIEffects(grain: 0.26, lightLeak: 0.08, halation: 0.1, dust: 0.02),
                frameStyle: "cream"
            )
        }
        if warmth < -0.08 && saturation > 0.4 {
            return AIRecipe(
                look: "neo",
                adjustments: AIAdjustments(exposure: 0, contrast: 0.12, highlights: -0.06, shadows: 0.02, warmth: -0.06, tint: -0.02, vibrance: 0.12, clarity: 0.12, vignette: 0.06),
                effects: AIEffects(grain: 0.18, lightLeak: 0, halation: 0.06, dust: 0),
                frameStyle: "white"
            )
        }
        if saturation < 0.16 && contrast > 0.35 {
            return AIRecipe(
                look: "ilfordHP5",
                adjustments: AIAdjustments(exposure: 0, contrast: 0.16, highlights: -0.08, shadows: 0.1, vibrance: 0, clarity: 0.16, vignette: 0.12),
                effects: AIEffects(grain: 0.34, lightLeak: 0, halation: 0.04, dust: 0.04),
                frameStyle: "matteBlack"
            )
        }
        return AIRecipe(
            look: "honey",
            adjustments: AIAdjustments(
                exposure: 0.02,
                contrast: contrast < 0.34 ? 0.14 : 0.08,
                highlights: -0.08,
                shadows: 0.08,
                warmth: 0.1,
                vibrance: 0.08,
                clarity: sharpness < 0.32 ? 0.18 : 0.08,
                vignette: 0.06
            ),
            effects: AIEffects(grain: 0.22, lightLeak: 0.04, halation: 0.1, dust: 0.02),
            frameStyle: "cream"
        )
    }

    static func cropRect(
        around subject: NormalizedRect,
        targetAspect: Double,
        imageAspect: Double,
        placementX: Double = 0.5,
        placementY: Double = 0.44,
        minHeight: Double = 0.42
    ) -> NormalizedRect {
        let safeAspect = max(0.2, targetAspect)
        let safeImageAspect = max(0.05, imageAspect)
        var h = min(1.0, max(minHeight, subject.height * 1.5))
        var w = safeAspect * h / safeImageAspect
        if w > 1 {
            w = 1
            h = w * safeImageAspect / safeAspect
        }
        let minSubjectW = min(1.0, subject.width * 1.15)
        if w < minSubjectW {
            w = min(1.0, subject.width * 1.2)
            h = w * safeImageAspect / safeAspect
            if h > 1 {
                h = 1
                w = h * safeAspect / safeImageAspect
            }
        }
        h = min(max(h, 0.05), 1)
        w = min(max(w, 0.05), 1)
        var x = subject.midX - placementX * w
        var y = subject.midY - placementY * h
        x = min(max(0, x), max(0, 1 - w))
        y = min(max(0, y), max(0, 1 - h))
        return NormalizedRect(x: x, y: y, width: w, height: h)
    }

    static func zoomSuggestion(for subject: NormalizedRect) -> Double {
        let width = subject.width
        if width < 0.13 { return 5 }
        if width < 0.24 { return 2 }
        if width > 0.74 { return 0.5 }
        return 1
    }

    static func snapZoom(_ value: Double) -> Double {
        let options: [Double] = [0.5, 1, 2, 5]
        return options.min { abs($0 - value) < abs($1 - value) } ?? 1
    }

    private static func clampScore(_ value: Double) -> Double {
        min(10, max(1, value))
    }
}
