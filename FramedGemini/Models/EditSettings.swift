import Foundation

// MARK: - Film look

enum FilmLook: String, CaseIterable, Identifiable, Hashable, Codable {
    case original
    case honey
    case sienna
    case archive
    case clear
    case neo
    case portra400
    case cinestill800t
    case ilfordHP5

    var id: String { rawValue }

    var name: String {
        switch self {
        case .original: return "Original"
        case .honey: return "Honey"
        case .sienna: return "Sienna"
        case .archive: return "Archive"
        case .clear: return "Clear"
        case .neo: return "Neo"
        case .portra400: return "Portra 400"
        case .cinestill800t: return "CineStill 800T"
        case .ilfordHP5: return "Ilford HP5"
        }
    }

    var tagline: String {
        switch self {
        case .original: return "Plain photo. No film look."
        case .honey: return "Warm golden highlights with soft shadows."
        case .sienna: return "Sun-baked reds and earthy film contrast."
        case .archive: return "Faded vintage print with lifted blacks."
        case .clear: return "Clean, bright, and true to life."
        case .neo: return "Modern contrast with cool, vivid color."
        case .portra400: return "Soft skin tones and gentle warm pastels."
        case .cinestill800t: return "Tungsten night film with teal shadows."
        case .ilfordHP5: return "Classic black and white with rich grain feel."
        }
    }

    static func parse(_ text: String) -> FilmLook? {
        let needle = normalize(text)
        guard !needle.isEmpty else { return nil }
        for look in FilmLook.allCases {
            if normalize(look.rawValue) == needle || normalize(look.name) == needle {
                return look
            }
        }
        for look in FilmLook.allCases {
            let candidate = normalize(look.name)
            if candidate.contains(needle) || needle.contains(candidate) {
                return look
            }
        }
        return nil
    }

    private static func normalize(_ text: String) -> String {
        text.lowercased().filter { $0.isLetter || $0.isNumber }
    }
}

// MARK: - Manual adjustments

struct PhotoAdjustments: Hashable {
    var exposure: Double = 0
    var contrast: Double = 0
    var highlights: Double = 0
    var shadows: Double = 0
    var warmth: Double = 0
    var tint: Double = 0
    var vibrance: Double = 0
    var clarity: Double = 0
    var vignette: Double = 0

    var isNeutral: Bool {
        abs(exposure) < 0.001 && abs(contrast) < 0.001 && abs(highlights) < 0.001
            && abs(shadows) < 0.001 && abs(warmth) < 0.001 && abs(tint) < 0.001
            && abs(vibrance) < 0.001 && abs(clarity) < 0.001 && abs(vignette) < 0.001
    }
}

// MARK: - Film effects

struct FilmEffects: Hashable {
    var grain: Double = 0
    var lightLeak: Double = 0
    var halation: Double = 0
    var dust: Double = 0

    var isNeutral: Bool {
        abs(grain) < 0.001 && abs(lightLeak) < 0.001 && abs(halation) < 0.001 && abs(dust) < 0.001
    }
}

// MARK: - Frames

enum FrameStyle: String, CaseIterable, Identifiable, Hashable, Codable {
    case white
    case cream
    case matteBlack
    case filmStrip

    var id: String { rawValue }

    var name: String {
        switch self {
        case .white: return "White"
        case .cream: return "Cream Paper"
        case .matteBlack: return "Matte Black"
        case .filmStrip: return "35mm Strip"
        }
    }

    static func parse(_ text: String) -> FrameStyle? {
        let needle = text.lowercased().filter { $0.isLetter || $0.isNumber }
        guard !needle.isEmpty else { return nil }
        for style in FrameStyle.allCases {
            let raw = style.rawValue.lowercased().filter { $0.isLetter || $0.isNumber }
            let name = style.name.lowercased().filter { $0.isLetter || $0.isNumber }
            if raw == needle || name == needle || name.contains(needle) {
                return style
            }
        }
        if needle.contains("strip") || needle.contains("film") { return .filmStrip }
        if needle.contains("black") || needle.contains("matte") { return .matteBlack }
        if needle.contains("cream") || needle.contains("paper") { return .cream }
        if needle.contains("white") { return .white }
        return nil
    }
}

// MARK: - Full edit state

struct EditSettings: Hashable {
    var look: FilmLook = .original
    var adjustments = PhotoAdjustments()
    var effects = FilmEffects()
    var frameStyle: FrameStyle = .white
    var frameThickness: Double = 0
    var dateStamp: Bool = false
    var date: Date = Date()
}

// MARK: - AI advice

struct ShotCoachAdvice: Equatable {
    var framingTip: String
    var compositionScore: Double
    var summary: String
    var look: FilmLook
    var frameStyle: FrameStyle
    var dateStamp: Bool
    var exposure: Double
    var contrast: Double
    var warmth: Double
    var vibrance: Double
    var grain: Double

    init(
        framingTip: String,
        compositionScore: Double = 7.5,
        summary: String = "",
        look: FilmLook = .honey,
        frameStyle: FrameStyle = .white,
        dateStamp: Bool = false,
        exposure: Double = 0,
        contrast: Double = 0,
        warmth: Double = 0,
        vibrance: Double = 0,
        grain: Double = 0.2
    ) {
        self.framingTip = framingTip
        self.compositionScore = min(10, max(1, compositionScore))
        self.summary = summary
        self.look = look
        self.frameStyle = frameStyle
        self.dateStamp = dateStamp
        self.exposure = exposure
        self.contrast = contrast
        self.warmth = warmth
        self.vibrance = vibrance
        self.grain = grain
    }

    /// Applies the coach suggestions on top of the current edit.
    func applying(to current: EditSettings) -> EditSettings {
        var next = current
        next.look = look
        next.frameStyle = frameStyle
        next.dateStamp = dateStamp
        next.adjustments.exposure = clampUnit(exposure)
        next.adjustments.contrast = clampUnit(contrast)
        next.adjustments.warmth = clampUnit(warmth)
        next.adjustments.vibrance = clampUnit(vibrance)
        next.effects.grain = min(1, max(0, grain))
        return next
    }

    private func clampUnit(_ value: Double) -> Double {
        min(1, max(-1, value))
    }
}

extension ShotCoachAdvice: Decodable {
    private enum CodingKeys: String, CodingKey {
        case framingTip
        case compositionScore
        case summary
        case look
        case frameStyle
        case dateStamp
        case exposure
        case contrast
        case warmth
        case vibrance
        case grain
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        framingTip = (try? container.decode(String.self, forKey: .framingTip)) ?? ""
        compositionScore = ShotCoachAdvice.clampScore((try? container.decode(Double.self, forKey: .compositionScore)) ?? 7.5)
        summary = (try? container.decode(String.self, forKey: .summary)) ?? ""
        let lookText = (try? container.decode(String.self, forKey: .look)) ?? ""
        look = FilmLook.parse(lookText) ?? .honey
        let frameText = (try? container.decode(String.self, forKey: .frameStyle)) ?? ""
        frameStyle = FrameStyle.parse(frameText) ?? .white
        dateStamp = (try? container.decode(Bool.self, forKey: .dateStamp)) ?? false
        exposure = ShotCoachAdvice.clampUnitValue((try? container.decode(Double.self, forKey: .exposure)) ?? 0)
        contrast = ShotCoachAdvice.clampUnitValue((try? container.decode(Double.self, forKey: .contrast)) ?? 0)
        warmth = ShotCoachAdvice.clampUnitValue((try? container.decode(Double.self, forKey: .warmth)) ?? 0)
        vibrance = ShotCoachAdvice.clampUnitValue((try? container.decode(Double.self, forKey: .vibrance)) ?? 0)
        grain = ShotCoachAdvice.clampUnitValue((try? container.decode(Double.self, forKey: .grain)) ?? 0.2)
        if framingTip.isEmpty { framingTip = "Center your subject" }
    }

    private static func clampScore(_ value: Double) -> Double {
        min(10, max(1, value))
    }

    private static func clampUnitValue(_ value: Double) -> Double {
        min(1, max(-1, value))
    }
}
