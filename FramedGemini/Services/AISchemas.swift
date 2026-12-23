import Foundation

/// JSON schemas passed to Gemini (`responseSchema`) so every reply decodes into our models.
enum AISchemas {
    private static let filmLooks = ["honey", "sienna", "archive", "clear", "neo", "portra400", "cinestill800t", "ilfordHP5"]
    private static let frameStyles = ["white", "cream", "matteBlack", "filmStrip"]
    private static let aspectRatios = ["3:4", "4:3", "16:9", "1:1"]

    static let rect: [String: Any] = [
        "type": "OBJECT",
        "properties": [
            "x": ["type": "NUMBER"],
            "y": ["type": "NUMBER"],
            "width": ["type": "NUMBER"],
            "height": ["type": "NUMBER"]
        ],
        "required": ["x", "y", "width", "height"]
    ]

    static let adjustments: [String: Any] = [
        "type": "OBJECT",
        "properties": [
            "exposure": ["type": "NUMBER"],
            "contrast": ["type": "NUMBER"],
            "highlights": ["type": "NUMBER"],
            "shadows": ["type": "NUMBER"],
            "warmth": ["type": "NUMBER"],
            "tint": ["type": "NUMBER"],
            "vibrance": ["type": "NUMBER"],
            "clarity": ["type": "NUMBER"],
            "vignette": ["type": "NUMBER"]
        ],
        "required": ["exposure", "contrast", "highlights", "shadows", "warmth", "tint", "vibrance", "clarity", "vignette"]
    ]

    static let effects: [String: Any] = [
        "type": "OBJECT",
        "properties": [
            "grain": ["type": "NUMBER"],
            "lightLeak": ["type": "NUMBER"],
            "halation": ["type": "NUMBER"],
            "dust": ["type": "NUMBER"]
        ],
        "required": ["grain", "lightLeak", "halation", "dust"]
    ]

    static let recipe: [String: Any] = [
        "type": "OBJECT",
        "properties": [
            "look": ["type": "STRING", "enum": filmLooks],
            "adjustments": adjustments,
            "effects": effects,
            "frameStyle": ["type": "STRING", "enum": frameStyles],
            "frameThickness": ["type": "NUMBER"],
            "dateStamp": ["type": "BOOLEAN"]
        ],
        "required": ["look", "adjustments", "effects", "frameStyle", "frameThickness", "dateStamp"]
    ]

    static let subject: [String: Any] = [
        "type": "OBJECT",
        "properties": [
            "label": ["type": "STRING"],
            "kind": ["type": "STRING"],
            "rect": rect,
            "confidence": ["type": "NUMBER"],
            "leaderCue": ["type": "STRING"]
        ],
        "required": ["label", "kind", "rect", "confidence", "leaderCue"]
    ]

    static let scene: [String: Any] = [
        "type": "OBJECT",
        "properties": [
            "summary": ["type": "STRING"],
            "lighting": ["type": "STRING"],
            "mood": ["type": "STRING"],
            "subjects": ["type": "ARRAY", "items": subject],
            "smartCrop": rect,
            "aspect": ["type": "STRING", "enum": aspectRatios],
            "zoom": ["type": "NUMBER"],
            "tips": ["type": "ARRAY", "items": ["type": "STRING"]],
            "coachNote": ["type": "STRING"],
            "recipe": recipe,
            "caption": ["type": "STRING"],
            "tags": ["type": "ARRAY", "items": ["type": "STRING"]],
            "locationMood": ["type": "STRING"],
            "shotNote": ["type": "STRING"]
        ],
        "required": [
            "summary", "lighting", "mood", "subjects", "smartCrop", "aspect", "zoom",
            "tips", "coachNote", "recipe", "caption", "tags", "locationMood", "shotNote"
        ]
    ]

    static let critiqueFix: [String: Any] = [
        "type": "OBJECT",
        "properties": [
            "title": ["type": "STRING"],
            "detail": ["type": "STRING"],
            "hasRecipe": ["type": "BOOLEAN"],
            "hasCrop": ["type": "BOOLEAN"],
            "recipe": recipe,
            "crop": rect
        ],
        "required": ["title", "detail", "hasRecipe", "hasCrop", "recipe", "crop"]
    ]

    static let critique: [String: Any] = [
        "type": "OBJECT",
        "properties": [
            "overall": ["type": "NUMBER"],
            "composition": ["type": "NUMBER"],
            "light": ["type": "NUMBER"],
            "story": ["type": "NUMBER"],
            "compositionNote": ["type": "STRING"],
            "lightNote": ["type": "STRING"],
            "storyNote": ["type": "STRING"],
            "strengths": ["type": "ARRAY", "items": ["type": "STRING"]],
            "improvements": ["type": "ARRAY", "items": ["type": "STRING"]],
            "fixes": ["type": "ARRAY", "items": critiqueFix]
        ],
        "required": [
            "overall", "composition", "light", "story",
            "compositionNote", "lightNote", "storyNote",
            "strengths", "improvements", "fixes"
        ]
    ]

    static let lookPrompt: [String: Any] = [
        "type": "OBJECT",
        "properties": [
            "vibe": ["type": "STRING"],
            "explanation": ["type": "STRING"],
            "recipe": recipe
        ],
        "required": ["vibe", "explanation", "recipe"]
    ]

    static let reframeOption: [String: Any] = [
        "type": "OBJECT",
        "properties": [
            "title": ["type": "STRING"],
            "rationale": ["type": "STRING"],
            "aspect": ["type": "STRING", "enum": aspectRatios],
            "zoom": ["type": "NUMBER"],
            "crop": rect
        ],
        "required": ["title", "rationale", "aspect", "zoom", "crop"]
    ]

    static let reframe: [String: Any] = [
        "type": "OBJECT",
        "properties": [
            "options": ["type": "ARRAY", "items": reframeOption]
        ],
        "required": ["options"]
    ]

    static let curationItem: [String: Any] = [
        "type": "OBJECT",
        "properties": [
            "index": ["type": "INTEGER"],
            "score": ["type": "NUMBER"],
            "composition": ["type": "NUMBER"],
            "exposure": ["type": "NUMBER"],
            "note": ["type": "STRING"]
        ],
        "required": ["index", "score", "composition", "exposure", "note"]
    ]

    static let curation: [String: Any] = [
        "type": "OBJECT",
        "properties": [
            "ranking": ["type": "ARRAY", "items": curationItem],
            "summary": ["type": "STRING"]
        ],
        "required": ["ranking", "summary"]
    ]

    static let log: [String: Any] = [
        "type": "OBJECT",
        "properties": [
            "caption": ["type": "STRING"],
            "tags": ["type": "ARRAY", "items": ["type": "STRING"]],
            "locationMood": ["type": "STRING"],
            "shotNote": ["type": "STRING"]
        ],
        "required": ["caption", "tags", "locationMood", "shotNote"]
    ]
}
