import Foundation

// MARK: - Card orientation

enum CardOrientation: String, Hashable, CaseIterable {
    case upright
    case reversed
}

// MARK: - Spread

enum Spread: String, CaseIterable, Identifiable, Hashable {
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

struct ReadingCard: Identifiable, Hashable {
    let cardID: String
    let name: String
    let position: Int
    let positionLabel: String
    let orientation: CardOrientation
    let interpretation: String

    var id: String { "\(cardID)-\(position)" }
}

struct Reading: Identifiable, Hashable {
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
