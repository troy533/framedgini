import Foundation

/// Strict JSON contract requested from gemini-2.5-flash:
/// {"arrow":"LEFT|RIGHT|UP|DOWN|ZOOM_IN|ZOOM_OUT|PERFECT","tip":"...","score":1-10}
enum CoachArrow: String, Codable, Equatable {
    case left = "LEFT"
    case right = "RIGHT"
    case up = "UP"
    case down = "DOWN"
    case zoomIn = "ZOOM_IN"
    case zoomOut = "ZOOM_OUT"
    case perfect = "PERFECT"

    init(from decoder: Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .uppercased()
            .replacingOccurrences(of: " ", with: "_")
            .replacingOccurrences(of: "-", with: "_")

        switch raw {
        case "ZOOMIN", "IN", "CLOSER":
            self = .zoomIn
        case "ZOOMOUT", "OUT", "FARTHER", "FURTHER":
            self = .zoomOut
        case "OK", "GOOD", "CENTER", "READY", "ALIGNED":
            self = .perfect
        default:
            self = CoachArrow(rawValue: raw) ?? .perfect
        }
    }
}

struct CoachFeedback: Codable, Equatable {
    let arrow: CoachArrow
    let tip: String
    let score: Double

    init(arrow: CoachArrow, tip: String, score: Double) {
        self.arrow = arrow
        self.tip = tip
        self.score = score
    }

    var isReady: Bool { score >= 8 }
    var displayScore: String { String(format: "%.1f", score) }

    private enum CodingKeys: String, CodingKey {
        case arrow, tip, score
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        arrow = try container.decode(CoachArrow.self, forKey: .arrow)
        tip = (try? container.decode(String.self, forKey: .tip)) ?? ""

        let rawScore: Double
        if let number = try? container.decode(Double.self, forKey: .score) {
            rawScore = number
        } else if let text = try? container.decode(String.self, forKey: .score),
                  let number = Double(text.trimmingCharacters(in: .whitespacesAndNewlines)) {
            rawScore = number
        } else {
            rawScore = 5
        }
        score = Swift.min(10, Swift.max(1, rawScore))
    }
}
