import Foundation
import UIKit

/// Calls the selected Gemini model with one image and parses strict JSON advice.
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

    private static let prompt = """
    You are Framed, an expert film camera coach and colorist. Look at this photo or camera frame.
    Reply with STRICT JSON only. No markdown, no code fences, no extra text.
    Use exactly this shape:
    {"framingTip":"one short framing hint (max 8 words)","compositionScore":1-10,"summary":"one short sentence","look":"honey|sienna|archive|clear|neo|portra400|cinestill800t|ilfordHP5","frameStyle":"white|cream|matteBlack|filmStrip","dateStamp":true|false,"exposure":-1..1,"contrast":-1..1,"warmth":-1..1,"vibrance":-1..1,"grain":0..1}

    Rules:
    - framingTip tells the user how to move the phone or adjust the frame.
    - compositionScore rates framing and light from 1 to 10.
    - choose the film look that best fits the light and mood.
    - keep exposure, contrast, warmth and vibrance gentle and natural, between -1 and 1.
    - grain is between 0 and 1.
    """

    func analyze(image: UIImage, apiKey: String, model: GeminiModel) async throws -> ShotCoachAdvice {
        let key = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else { throw CoachError.missingKey }

        let jpeg = image.scaledDown(maxDimension: 768).jpegData(compressionQuality: 0.6) ?? Data()
        guard !jpeg.isEmpty else { throw CoachError.decoding }

        let endpoint = "https://generativelanguage.googleapis.com/v1beta/models/\(model.rawValue):generateContent"
        guard var components = URLComponents(string: endpoint) else {
            throw CoachError.badResponse
        }
        components.queryItems = [URLQueryItem(name: "key", value: key)]
        guard let url = components.url else { throw CoachError.badResponse }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 30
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
                "temperature": 0.5,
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

        let decoded = try JSONDecoder().decode(GeminiResponse.self, from: data)
        let parts = decoded.candidates?.first?.content?.parts ?? []
        let text = parts
            .filter { !($0.thought ?? false) }
            .compactMap { $0.text }
            .joined()

        guard !text.isEmpty else { throw CoachError.decoding }

        let json = Self.extractJSON(from: text)
        guard let jsonData = json.data(using: .utf8) else { throw CoachError.decoding }
        return try JSONDecoder().decode(ShotCoachAdvice.self, from: jsonData)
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
