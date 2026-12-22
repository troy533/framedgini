import Foundation

/// Calls gemini-2.5-flash with one compressed camera frame and parses strict JSON.
struct GeminiCoachService {
    enum CoachError: Error {
        case missingKey
        case badResponse
        case server(Int)
        case decoding
    }

    private let session: URLSession

    init(session: URLSession = .shared) {
        self.session = session
    }

    private static let endpoint =
        "https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash:generateContent"

    private static let prompt = """
    You are a photo composition coach. Look at this camera frame and give exactly one short composition hint.

    Reply with STRICT JSON only. No markdown, no code fences, no extra text. Use exactly this shape:
    {"arrow":"LEFT|RIGHT|UP|DOWN|ZOOM_IN|ZOOM_OUT|PERFECT","tip":"short Hebrew instruction, max 5 words","score":1-10}

    Rules:
    - "arrow" tells the user how to move or zoom the camera to improve framing. Use PERFECT when framing is already good.
    - "tip" must be Hebrew, simple, and no more than 5 words.
    - "score" is a number from 1 to 10 that rates the composition quality.
    """

    func analyze(jpeg: Data, apiKey: String) async throws -> CoachFeedback {
        let key = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else { throw CoachError.missingKey }

        guard var components = URLComponents(string: Self.endpoint) else {
            throw CoachError.badResponse
        }
        components.queryItems = [URLQueryItem(name: "key", value: key)]
        guard let url = components.url else { throw CoachError.badResponse }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 25
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")

        let body: [String: Any] = [
            "contents": [
                [
                    "parts": [
                        [
                            "inline_data": [
                                "mime_type": "image/jpeg",
                                "data": jpeg.base64EncodedString()
                            ]
                        ],
                        ["text": Self.prompt]
                    ]
                ]
            ],
            "generationConfig": [
                "temperature": 0.4,
                "responseMimeType": "application/json"
            ]
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw CoachError.badResponse
        }
        guard (200..<300).contains(http.statusCode) else {
            throw CoachError.server(http.statusCode)
        }

        let gemini = try JSONDecoder().decode(GeminiResponse.self, from: data)
        let parts = gemini.candidates?.first?.content?.parts ?? []
        let text = parts
            .filter { !($0.thought ?? false) }
            .compactMap { $0.text }
            .joined()

        guard !text.isEmpty else { throw CoachError.decoding }

        let json = Self.extractJSON(from: text)
        guard let jsonData = json.data(using: .utf8) else { throw CoachError.decoding }
        return try JSONDecoder().decode(CoachFeedback.self, from: jsonData)
    }

    /// Strips code fences or extra prose so only the JSON object remains.
    static func extractJSON(from text: String) -> String {
        var cleaned = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.contains("```") {
            cleaned = cleaned
                .replacingOccurrences(of: "```json", with: "")
                .replacingOccurrences(of: "```JSON", with: "")
                .replacingOccurrences(of: "```", with: "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }
        if let start = cleaned.firstIndex(of: "{"),
           let end = cleaned.lastIndex(of: "}"),
           start < end {
            return String(cleaned[start...end])
        }
        return cleaned
    }

    private struct GeminiResponse: Decodable {
        let candidates: [Candidate]?

        struct Candidate: Decodable {
            let content: Content?
        }

        struct Content: Decodable {
            let parts: [Part]?
        }

        struct Part: Decodable {
            let text: String?
            let thought: Bool?
        }
    }
}
