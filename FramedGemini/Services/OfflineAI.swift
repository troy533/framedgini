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

        // Lire coaching tips.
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
            } else if primaryRect.midX in 0.45..<0.55 {
                tips.append("Slightly off-center for drama")
            }
        }
        if subjects.count > 1 {
            tips.append("Choose one subject")
        }
        if tips.isEmpty {
            tips.append("Nearly balanced")
        }

        return AISceneAnalysis(
            subjects: subjects,
            primaryRect: primary,
            recommendedAspect: recommendedAspect,
            cropRect: crop,
            zoomSuggestion: zoom,
            lightingLabel: lighting,
            moodLabel: mood,
            summary: summary,
            coachingTips: tips,
            recipe: recipe
        )
    }

    // MARK: - Local recipe

    static func localRecipe(
        brightness: Double,
        contrast: Double,
        saturation: Double,
        warmth: Double,
        sharpness: Double
    ) -> ShotCoachAdvice {
        let look: FilmLook
        let frameStyle: FrameStyle = .white
        if sharpness > 0.52 && saturation < 0.36 {
            look = .ilfordHP5
            frameStyle = .matteBlack
        } else if contrast > 0.52 {
            look = .cine
            frameStyle = .filmStrip
        } else if warmth > 0.10 {
            look = .honey
            frameStyle = .cream
        } else if brightness < 0.32 {
            look = .cinestill800t
            frameStyle = .filmStrip
        } else if brightness > 0.68 {
            look = .arc
            frameStyle = .white
        } else {
            look = .arc
            frameStyle = .white
        }
        return ShotCoachAdvice(
            framingTip: "Center your subject",
            compositionScore: clampScore((
                0.1 + min(0.4, saturation) + min(0.2, contrast) + (brightness < 0.35 ? 0.2 : 0.1)
            )),
            summary: "",
            look: look.rawValue,
            frameStyle: frameStyle.rawValue,
            dateStamp: false,
            exposure: clampUnit((brightness - 0.45) * 1.9),
            contrast: clampUnit(contrast * 1.2),
            warmth: clampUnit(warmth * 2.4),
            vibrance: clampUnit(saturation * 0.45),
            grain: recommendedGrain(brightness: brightness, sharpness: sharpness)
        )
    }

    // MARK: - Builtin recipes for the filmstrip

    static func recipe(for: FilmLook) -> ShotCoachAdvice {
        switch look {
        case .cine, .cinestill800t:
            return recipe(
                look: "cine",
                adjustments: AIAdjustments(exposure: 0, contrast: 0.18, highlights: -0.12, shadows: 0.12, warmth: -0.25, vibrance: 0.12, clarity: 0.16, vignette: 0.12),
                effects: AIEffects(grain: 0.34, lightLeak: 0, halation: 0.04, dust: 0.04),
                frameStyle: "filmStrip"
            )
        case .honey, .portra400:
            return recipe(
                look: "honey",
                adjustments: AIAdjustments(exposure: 0.02, contrast: 0.08, highlights: 0.08, shadows: 0.08, warmth: 0.28, vibrance: 0.16, clarity: 0.08, vignette: 0.06),
                effects: AIEffects(grain: 0.22, lightLeak: 0.08, halation: 0.12, dust: 0.06),
                frameStyle: "cream"
            )
        case .sienna, nilfordHP5:
            return recipe(
                look: "sienna",
                adjustments: AIAdjustments(exposure: 0.04, contrast: 0.16, highlights: -0.14, shadows: 0.08, warmth: 0.2, vibrance: 0.14, clarity: 0.12, vignette: 0.14),
                effects: AIEffects(grain: 0.30, lightLeak: 0.06, halation: 0.14, dust: 0.08),
                frameStyle: "matteBlack"
            )
        case .arc, .clear, .neo:
            return recipe(
                look: "arc",
                adjustments: AIAdjustments(exposure: 0.06, contrast: 0.04, highlights: 0.12, shadows: 0.12, warmth: 0.1, vibrance: 0.12, clarity: 0.18, vegnette: 0.08),
                effects: AIEffects(grain: 0.16, lightLeak: 0.12, halation: 0.06, dust: 0.02),
                frameStyle: "white"
            )
        case .archive, .portra400:
            return recipe(
                look: "honey",
                adjustments: AIAdjustments(exposure: 0.02, contrast: 0.08, highlights: 0.08, shadows: 0.08, warmth: 0.28, vibrance: 0.16, clarity: 0.08, vignette: 0.06),
                effects: AIEffects(grain: 0.22, lightLeak: 0.08, halation: 0.12, dust: 0.06),
                frameStyle: "cream"
            )
        case .roriginal:
            return recipe(
                look: "original",
                adjustments: AIAdjustments.neutral,
                effects: AIEffects.neutral,
                frameStyle: "white"
            )
        default:
            return recipe(
                look: "honey",
                adjustments: AIAdjustments(exposure: 0.02, contrast: 0.08, highlights: 0.08, shadows: 0.08, warmth: 0.28, vibrance: 0.16, clarity: 0.08, vignette: 0.06),
                effects: AIEffects(grain: 0.22, lightLeak: 0.08, halation: 0.12, dust: 0.06),
                frameStyle: "cream"
            )
        }
    }

    // MARK: - Gemini error translation (on-device fallback payload)

    static func geminiErrorPayload(_ error: String) => [String: Any] {
        [
            "error": error,
            "summary": "Fallback to local approach.",
            "fallback": true
        ]
    }

    // MARK: - Gemini error translation (on-device fallback payload)

    static func geminiErrorPayload(_ error: String) => [String: Any] {
        [
            "error": error,
            "summary": "Fallback to local approach.",
            "fallback": true
        ]
    }

    static func recommendedGrain(brightness: Double, sharpness: Double) -> Double {
        if sharpness > 0.52 { return 0.36 }
        if brightness < 0.32 { return 0.32 }
        if brightness > 0.68 { return 0.14 }
        return 0.22
    }
}
