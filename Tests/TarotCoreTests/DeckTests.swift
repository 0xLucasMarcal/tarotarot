import Foundation
import Testing
@testable import TarotCore

@Suite("Deck")
struct DeckTests {
    private let cards: [DeckCard]

    init() throws {
        cards = try Deck.loadCards(from: Self.deckURL())
    }

    /// Locates the bundled deck fixture relative to this source file
    /// (robust regardless of the process working directory).
    private static func deckURL() -> URL {
        let thisFile = URL(fileURLWithPath: #filePath) // <repo>/Tests/TarotCoreTests/DeckTests.swift
        let repoRoot = thisFile
            .deletingLastPathComponent() // TarotCoreTests
            .deletingLastPathComponent() // Tests
            .deletingLastPathComponent() // repo root
        return repoRoot.appendingPathComponent("ios/TarotApp/Resources/deck.json")
    }

    // MARK: - Integrity

    @Test("Loads all 78 cards")
    func has78Cards() {
        #expect(cards.count == 78)
    }

    @Test("Has 22 major and 56 minor arcana")
    func arcanaCounts() {
        #expect(cards.filter { $0.arcana == .major }.count == 22)
        #expect(cards.filter { $0.arcana == .minor }.count == 56)
    }

    @Test("Each suit has 14 cards")
    func suitCounts() {
        for suit in Suit.allCases {
            #expect(cards.filter { $0.suit == suit }.count == 14, "\(suit.rawValue) should have 14 cards")
        }
    }

    @Test("Card IDs are unique")
    func uniqueIDs() {
        #expect(Set(cards.map(\.id)).count == 78)
    }

    @Test("Passes the deck validator")
    func validatorPasses() {
        #expect(Deck.validate(cards).isEmpty)
    }

    @Test("Names are non-empty")
    func namesNonEmpty() {
        for card in cards {
            #expect(!card.nameEN.isEmpty)
            #expect(!card.namePT.isEmpty)
        }
    }

    @Test("Portuguese names keep diacritics")
    func portugueseDiacritics() {
        func name(_ id: String) -> String { cards.first { $0.id == id }!.namePT }
        #expect(name("major-11-justice") == "A Justiça")
        #expect(name("major-14-temperance") == "A Temperança")
        #expect(name("wands-01-ace") == "Ás de Paus")
        #expect(name("swords-03-three") == "Três de Espadas")
    }

    // MARK: - Draw logic

    @Test("Draw returns the requested count")
    func drawCount() {
        #expect(Deck.draw(from: cards, count: 1, reversalsEnabled: false).count == 1)
        #expect(Deck.draw(from: cards, count: 3, reversalsEnabled: false).count == 3)
    }

    @Test("Draw without replacement")
    func drawNoReplacement() {
        let drawn = Deck.draw(from: cards, count: 78, reversalsEnabled: false)
        #expect(Set(drawn.map(\.card.id)).count == 78)
    }

    @Test("Reversals disabled → all upright")
    func reversalsDisabled() {
        let drawn = Deck.draw(from: cards, count: 30, reversalsEnabled: false)
        #expect(drawn.allSatisfy { $0.orientation == .upright })
    }

    @Test("Reversals enabled → both orientations appear")
    func reversalsEnabled() {
        var upright = false
        var reversed = false
        for _ in 0..<300 {
            let card = Deck.draw(from: cards, count: 1, reversalsEnabled: true).first!
            if card.orientation == .upright { upright = true }
            if card.orientation == .reversed { reversed = true }
        }
        #expect(upright)
        #expect(reversed)
    }

    // MARK: - Localization & spreads

    @Test("Card names localize")
    func localization() {
        let fool = cards.first { $0.id == "major-00-fool" }!
        #expect(fool.name(in: .en) == "The Fool")
        #expect(fool.name(in: .ptBR) == "O Louco")
    }

    @Test("Spread costs")
    func spreadCosts() {
        #expect(Spread.daily.creditCost == 0)
        #expect(Spread.oneCard.creditCost == 1)
        #expect(Spread.threeCard.creditCost == 2)
    }

    @Test("Spread card counts")
    func spreadCardCounts() {
        #expect(Spread.daily.cardCount == 1)
        #expect(Spread.oneCard.cardCount == 1)
        #expect(Spread.threeCard.cardCount == 3)
    }
}
