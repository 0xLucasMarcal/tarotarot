import SwiftUI
import UIKit

// MARK: - Button style

struct PrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Theme.accent)
                    .opacity(configuration.isPressed ? 0.75 : 1)
            )
    }
}

// MARK: - Credit pill

struct CreditPill: View {
    let balance: Int

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "moon.stars.fill")
                .font(.caption)
            Text("\(balance)")
                .font(.subheadline.weight(.semibold))
                .contentTransition(.numericText())
            Text("home.balance.unit")
                .font(.caption)
        }
        .foregroundStyle(balance < 0 ? AnyShapeStyle(Color.red) : AnyShapeStyle(Theme.gold))
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(Capsule().fill(Theme.surfaceElevated))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "\(String(localized: "store.balance")): \(balance)"))
    }
}

// MARK: - Tarot card face

struct TarotCardFace: View {
    /// Stable card ID (e.g. `major-09-hermit`). Real art is looked up as
    /// `card_<cardID>` in the asset catalog; a styled placeholder renders when
    /// the asset is absent.
    let cardID: String?
    let orientation: CardOrientation?
    let faceUp: Bool

    @AppStorage("appLanguage") private var language = "en"

    var body: some View {
        let card = faceUp ? cardID.flatMap { Deck.card(id: $0) } : nil
        return ZStack {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(cardBackGradient)
            if let card {
                face(card)
            } else {
                Image(systemName: "moon.stars")
                    .font(.title2)
                    .foregroundStyle(Theme.gold.opacity(0.85))
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Theme.gold.opacity(0.35), lineWidth: 1)
        }
        .aspectRatio(0.68, contentMode: .fit)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel(for: card))
    }

    @ViewBuilder
    private func face(_ card: DeckCard) -> some View {
        if let ui = UIImage(named: "card_\(card.id)") {
            Image(uiImage: ui)
                .resizable()
                .scaledToFill()
                .rotationEffect(.degrees(orientation == .reversed ? 180 : 0))
        } else {
            VStack(spacing: 6) {
                Text(card.symbol)
                    .font(.system(size: 34))
                    .foregroundStyle(Theme.gold)
                Text(card.name(in: AppLanguage(storedValue: language)))
                    .font(.footnote.weight(.semibold))
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.white) // the card is dark in both color schemes
                    .minimumScaleFactor(0.6)
                    .lineLimit(3)
            }
            .padding(8)
            .rotationEffect(.degrees(orientation == .reversed ? 180 : 0))
        }
    }

    private var cardBackGradient: LinearGradient {
        LinearGradient(
            colors: [Theme.cardBackTop, Theme.cardBackBottom],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    private func accessibilityLabel(for card: DeckCard?) -> String {
        guard let card else { return String(localized: "reading.draw.cardBack") }
        let name = card.name(in: AppLanguage(storedValue: language))
        if orientation == .reversed {
            return "\(name), \(String(localized: "reading.result.reversed"))"
        }
        return "\(name), \(String(localized: "reading.result.upright"))"
    }
}

// MARK: - Empty state

struct EmptyState: View {
    let icon: String
    let titleKey: LocalizedStringKey
    let actionKey: LocalizedStringKey
    var action: (() -> Void)?

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: icon)
                .font(.largeTitle)
                .foregroundStyle(Theme.textSecondary)
            Text(titleKey)
                .foregroundStyle(Theme.textSecondary)
                .multilineTextAlignment(.center)
            if let action {
                Button(actionKey, action: action)
                    .buttonStyle(PrimaryButtonStyle())
                    .frame(maxWidth: 260)
            }
        }
        .padding(40)
    }
}

// MARK: - Section card

struct CardSurface<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(16)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.surface))
            .overlay {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(Theme.textSecondary.opacity(0.12), lineWidth: 1)
            }
    }
}
