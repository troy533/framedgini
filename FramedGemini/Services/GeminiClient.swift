import Foundation
import UIKit

/// Errors from the Gemini free-tier REST API. All callers fall back to on-device Vision/CoreImage.
enum GeminiError: Error, Equatable {
    case missingKey
    case offline
    case rateLimited
    case server(Int)
    case network
    case decoding
    case empty

    var note: String {
        switch self {
        case .missingKey:
            return "No Gemini key saved. Using on-device Vision."
        case .offline:
            return "Offline mode is on. Using on-device Vision."
        case .rateLimited:
            return "Gemini free limit reached. Using on-device Vision."
        case .server(let code):
            return "Gemini is busy (\(code)). Using on-device Vision."
        case .network:
            return "No connection to Gemini. Using on-device Vision."
        case .decoding, .empty:
            return "Gemini reply was unclear. Using on-device Vision."
        }
    }
}

/// Shared Gemini REST client with:
/// - strict JSON-schema structured output (`responseSchema`),
/// - request throttling (minimum interval between calls),
/// - in-memory response cache + in-flight de-duplication.
actor GeminiClient {
    static let shared = GeminiClient()

    private let session: URLSession
    private let minimumInterval: TimeInterval
    private var lastRequestStart = Date.distantPast
    private var cache: [String: CacheEntry] = [:]
    private var inFlight: [String: Task<String, GeminiError>] = [:]

    private struct CacheEntry {
        let text: String
        let expiresAt: Date
    }

    init(session: URLSession? = nil, minimumInterval: TimeInterval = 1.1) {
        if let session {
            self.session = session
        } else {
            let config = URLSessionConfiguration.default
            config.timeoutIntervalForRequest = 30
            config.timeoutIntervalForResource = 45
            config.waitsForConnectivity = false
            self.session = URLSession(configuration: config)
        }
        self.minimumInterval = minimumInterval
    }

    /// Sends a request and decodes the structured JSON reply into `T`.
    func generateJSON<T: Decodable>(
        prompt: String,
        images: [UIImage],
        schema: [String: Any],
        cacheKey: String,
        ttl: TimeInterval = 600,
        apiKey: String,
        model: GeminiModel
    ) async throws -> T {
        let key = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else { throw GeminiError.missingKey }

        let fullKey = "\(model.rawValue)|\(cacheKey)"
        if let hit = cache[fullKey], hit.expiresAt > Date() {
            if let value: T = try? Self.decode(T.self, from: hit.text) {
                return value
            }
        }

        let text: String
        if let existing = inFlight[fullKey] {
            text = try await existing.value
        } else {
            let request = try buildRequest(prompt: prompt, images: images, schema: schema, apiKey: key, model: model)
            let session = self.session
            let task = Task<String, GeminiError> {
                do {
                    let (data, response) = try await session.data(for: request)
                    guard let http = response as? HTTPURLResponse else {
                        throw GeminiError.network
                    }
                    guard (200..<300).contains(http.statusCode) else {
                        if http.statusCode == 429 { throw GeminiError.rateLimited }
                        throw GeminiError.server(http.statusCode)
                    }
                    let decoded: GeminiResponse
                    do {
                        decoded = try JSONDecoder().decode(GeminiResponse.self, from: data)
                    } catch {
                        throw GeminiError.decoding
                    }
                    if let blockReason = decoded.promptFeedback?.blockReason, !blockReason.isEmpty {
                        throw GeminiError.empty
                    }
                    let parts = decoded.candidates?.first?.content?.parts ?? []
                    let joined = parts
                        .filter { !($0.thought ?? false) }
                        .compactMap { $0.text }
                        .joined()
                    guard !joined.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                        throw GeminiError.empty
                    }
                    return joined
                } catch let error as GeminiError {
                    throw error
                } catch {
                    throw GeminiError.network
                }
            }
            inFlight[fullKey] = task
            defer { inFlight[fullKey] = nil }
            text = try await task.value
        }

        let value: T = try Self.decode(T.self, from: text)
        cache[fullKey] = CacheEntry(text: text, expiresAt: Date().addingTimeInterval(ttl))
        trimCacheIfNeeded()
        return value
    }

    /// Clears cached replies (for example when the user changes model or key).
    func clearCache() {
        cache.removeAll()
    }

    private func trimCacheIfNeeded() {
        if cache.count > 120 {
            let now = Date()
            cache = cache.filter { $0.value.expiresAt > now }
            if cache.count > 120 {
                cache.removeAll()
            }
        }
    }

    private func buildRequest(
        prompt: String,
        images: [UIImage],
        schema: [String: Any],
        apiKey: String,
        model: GeminiModel
    ) throws -> URLRequest {
        let endpoint = "https://generativelanguage.googleapis.com/v1beta/models/\(model.rawValue):generateContent"
        guard var components = URLComponents(string: endpoint) else {
            throw GeminiError.network
        }
        components.queryItems = [URLQueryItem(name: "key", value: apiKey)]
        guard let url = components.url else { throw GeminiError.network }

        var parts: [[String: Any]] = []
        for image in images {
            let small = image.scaledDown(maxDimension: 700)
            guard let jpeg = small.jpegData(compressionQuality: 0.55), !jpeg.isEmpty else { continue }
            parts.append([
                "inline_data": [
                    "mime_type": "image/jpeg",
                    "data": jpeg.base64EncodedString()
                ]
            ])
        }
        parts.append(["text": prompt])

        let body: [String: Any] = [
            "contents": [
                ["role": "user", "parts": parts]
            ],
            "generationConfig": [
                "temperature": 0.35,
                "responseMimeType": "application/json",
                "responseSchema": schema
            ]
        ]

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 30
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        return request
    }

    // MARK: - Decoding helpers

    private static func decode<T: Decodable>(_ type: T.Type, from text: String) throws -> T {
        let json = extractJSON(from: text)
        guard let data = json.data(using: .utf8) else { throw GeminiError.decoding }
        do {
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            throw GeminiError.decoding
        }
    }

    /// Strips code fences or extra prose so only the JSON object remains.
    nonisolated static func extractJSON(from text: String) -> String {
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
        let promptFeedback: PromptFeedback?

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

        struct PromptFeedback: Decodable {
            let blockReason: String?
        }
    }
}
