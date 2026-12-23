import Foundation

// MARK: - Card orientation

nonisolated enum CardOrientation: String, Codable, Hashable, CaseIterable, Sendable {
    case upright
    case reversed
}

// MARK: - Spread

nonisolated enum Spread: String, Codable, CaseIterable, Identifiable, Hashable, Sendable {
    case daily
    case oneCard = "one_card"
    case threeCard = "three_card"

    var id: String { rawValue }

    var cardCount: Int {
        switch self {
        case .daily, .oneCard: return 1
        case .threeCard: return 3
        }
    }

    var creditCost: Int {
        switch self {
        case .daily: return 0
        case .oneCard: return 1
        case .threeCard: return 2
        }
    }

    /// Mock (English) position labels. Localized AI position labels arrive with M4.
    var positions: [String] {
        switch self {
        case .daily: return ["Today"]
        case .oneCard: return ["Guidance"]
        case .threeCard: return ["Past", "Present", "Future"]
        }
    }
}

// MARK: - Drawn card

struct DrawnCard: Identifiable, Hashable {
    let card: DeckCard
    let orientation: CardOrientation

    var id: String { card.id }
}

// MARK: - Reading

nonisolated struct ReadingCard: Identifiable, Codable, Hashable, Sendable {
    let cardID: String
    let name: String
    let position: Int
    let positionLabel: String
    let orientation: CardOrientation
    let interpretation: String

    var id: String { "\(cardID)-\(position)" }

    enum CodingKeys: String, CodingKey {
        case cardID = "card_id"
        case name = "card"
        case position
        case positionLabel = "position_label"
        case orientation
        case interpretation
    }
}

nonisolated struct Reading: Identifiable, Codable, Hashable, Sendable {
    let id: UUID
    let spread: Spread
    let question: String?
    let title: String
    let summary: String
    let cards: [ReadingCard]
    let synthesis: String
    let reflectionQuestion: String
    let closing: String
    let creditsCharged: Int
    let createdAt: Date

    enum CodingKeys: String, CodingKey {
        case id
        case spread
        case question
        case title
        case summary
        case cards
        case synthesis
        case reflectionQuestion = "reflection_question"
        case closing
        case creditsCharged = "credits_charged"
        case createdAt = "created_at"
    }

    /// PostgREST `select` matching the coding keys. The server stores no card
    /// name, so `card` is the ID; the UI looks the name up in the deck.
    static let serverColumns = "id,spread,question,title,summary,synthesis,reflection_question,closing,credits_charged,created_at,"
        + "cards:reading_cards(card_id,card:card_id,position,position_label,orientation,interpretation)"

    /// Server history plus readings only this device has (e.g. finished while the fetch ran), newest first.
    static func merge(server: [Reading], local: [Reading]) -> [Reading] {
        let serverIDs = Set(server.map(\.id))
        return (server + local.filter { !serverIDs.contains($0.id) }).sorted { $0.createdAt > $1.createdAt }
    }
}

extension Date {
    /// Calendar day as `yyyy-MM-dd` in an IANA time zone, like the server's `local_date`.
    nonisolated func day(in timezone: String) -> String {
        formatted(Date.ISO8601FormatStyle(timeZone: TimeZone(identifier: timezone) ?? .gmt).year().month().day())
    }
}

// MARK: - Credit pack

struct CreditPack: Identifiable, Hashable {
    let id: String
    let credits: Int
    let nameKey: String
    let tagKey: String?

    static let all: [CreditPack] = [
        CreditPack(id: "credits.small", credits: 10, nameKey: "store.pack.entry", tagKey: nil),
        CreditPack(id: "credits.medium", credits: 30, nameKey: "store.pack.anchor", tagKey: "store.pack.popular"),
        CreditPack(id: "credits.large", credits: 100, nameKey: "store.pack.value", tagKey: "store.pack.best"),
    ]
}
