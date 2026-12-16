import Foundation

/// Client-side API surface. V1 ships a mock implementation; the Supabase-backed
/// client (M2) will conform to this same protocol so feature code does not change.
protocol APIClient {
    func generateReading(spread: Spread, question: String?, cards: [DrawnCard]) async -> Reading
}

enum APIError: Error {
    case insufficientCredits(required: Int, balance: Int)
    case serviceUnavailable
}

struct MockAPIClient: APIClient {
    func generateReading(spread: Spread, question: String?, cards: [DrawnCard]) async -> Reading {
        // Simulate network + model latency.
        try? await Task.sleep(for: .seconds(1.2))

        let readingCards: [ReadingCard] = cards.enumerated().map { index, drawn in
            ReadingCard(
                cardID: drawn.card.id,
                name: drawn.card.nameEN,
                position: index,
                positionLabel: spread.positions[index],
                orientation: drawn.orientation,
                interpretation: Self.interpretation(for: drawn, spread: spread, question: question)
            )
        }

        let title = Self.title(for: cards, spread: spread)
        return Reading(
            id: UUID(),
            spread: spread,
            question: question,
            title: title,
            summary: Self.summary(for: cards, spread: spread),
            cards: readingCards,
            synthesis: Self.synthesis(for: cards, spread: spread, question: question),
            reflectionQuestion: "What would change if you gave yourself permission to move at your own pace?",
            closing: "The cards are a mirror, not a forecast. Return to what felt true, and let the rest be a question you keep close.",
            creditsCharged: spread.creditCost,
            createdAt: Date()
        )
    }
}

// MARK: - Mock prose templates

private extension MockAPIClient {
    static func title(for cards: [DrawnCard], spread: Spread) -> String {
        switch spread {
        case .daily: return "A note for today"
        case .oneCard: return "A single thread to follow"
        case .threeCard: return "A gentler way through change"
        }
    }

    static func summary(for cards: [DrawnCard], spread: Spread) -> String {
        let first = cards.first?.card.nameEN ?? "this card"
        return "This reading centers on \(first), inviting you to notice what is ready to shift and what asks for patience."
    }

    static func interpretation(for drawn: DrawnCard, spread: Spread, question: String?) -> String {
        let orientationNote = drawn.orientation == .reversed
            ? "Reversed, \(drawn.card.nameEN) softens its outward energy and turns the invitation inward."
            : "Upright, \(drawn.card.nameEN) speaks to clarity, movement and a quality coming into focus."
        let questionNote = question.map { _ in "Holding your question in mind, this card suggests reflecting on how it mirrors your situation." } ?? "Let this card's imagery linger and see what it surfaces."
        return "\(orientationNote) \(questionNote) It appears in the \(spread.positions.first ?? "reading") position of this spread, offering a gentle lens rather than a verdict."
    }

    static func synthesis(for cards: [DrawnCard], spread: Spread, question: String?) -> String {
        let names = cards.map(\.card.nameEN).joined(separator: ", ")
        let questionLine = question.map { "Your question about \"\($0)\" finds company in \(names)." } ?? "Together, \(names) describe a passage worth noticing."
        return "\(questionLine) Notice where the cards agree and where they pull in different directions — that tension is often where the most honest reflection begins. None of it is a command; it is an invitation to choose with more awareness."
    }
}

// MARK: - Seed history for the mock client

extension MockAPIClient {
    static let history: [Reading] = [
        Reading(
            id: UUID(),
            spread: .threeCard,
            question: "What can help me approach this transition with more balance?",
            title: "A gentler way through change",
            summary: "Three cards describe a passage from solitude through disruption toward renewed hope.",
            cards: [
                ReadingCard(cardID: "major-09-hermit", name: "The Hermit", position: 0, positionLabel: "Past", orientation: .upright, interpretation: "A season of turning inward has taught you how to listen. What you gathered in quiet is now ready to be carried forward."),
                ReadingCard(cardID: "major-16-tower", name: "The Tower", position: 1, positionLabel: "Present", orientation: .reversed, interpretation: "Change is here, but it need not be violent. Reversed, the tower suggests the collapse you fear may be smaller than it looks."),
                ReadingCard(cardID: "major-17-star", name: "The Star", position: 2, positionLabel: "Future", orientation: .upright, interpretation: "After the dust settles, hope returns. Tend to it gently and let it guide the next small step."),
            ],
            synthesis: "Your past has prepared you; your present feels unstable; your future holds renewal. The invitation is to trust the quiet you already built rather than the noise of the moment.",
            reflectionQuestion: "What would change if you gave yourself permission to move at your own pace?",
            closing: "The cards are a mirror, not a forecast. Return to what felt true, and let the rest be a question you keep close.",
            creditsCharged: 2,
            createdAt: Date().addingTimeInterval(-86_400)
        ),
        Reading(
            id: UUID(),
            spread: .daily,
            question: nil,
            title: "A note for today",
            summary: "A single card, drawn for the day ahead.",
            cards: [
                ReadingCard(cardID: "major-17-star", name: "The Star", position: 0, positionLabel: "Today", orientation: .upright, interpretation: "Today favors honesty and hope. Let yourself name one thing you genuinely want, without apology."),
            ],
            synthesis: "Hope is not naive; it is a direction. Point yourself toward what replenishes rather than what merely distracts.",
            reflectionQuestion: "What is one small thing that would feel like replenishment today?",
            closing: "Carry this lightly. Reflection works best when it feels spacious.",
            creditsCharged: 0,
            createdAt: Date().addingTimeInterval(-172_800)
        ),
    ]
}
