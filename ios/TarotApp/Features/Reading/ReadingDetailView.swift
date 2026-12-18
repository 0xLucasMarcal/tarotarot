import SwiftUI

struct ReadingDetailView: View {
    let reading: Reading

    @AppStorage("appLanguage") private var language = "en"

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(reading.title).font(.title2.bold())
                    Text(reading.createdAt.formatted(date: .abbreviated, time: .omitted))
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                }

                HStack(spacing: 12) {
                    ForEach(reading.cards) { card in
                        TarotCardFace(cardID: card.cardID, orientation: card.orientation, faceUp: true)
                            .frame(maxWidth: .infinity)
                    }
                }

                if let question = reading.question {
                    section("reading.result.question", question)
                }

                section("reading.result.overview", reading.summary)

                ForEach(reading.cards) { card in
                    VStack(alignment: .leading, spacing: 4) {
                        Text("\(localizedName(for: card)) — \(card.positionLabel)")
                            .font(.subheadline.weight(.semibold))
                        Text(card.interpretation)
                    }
                }

                section("reading.result.synthesis", reading.synthesis)

                VStack(alignment: .leading, spacing: 6) {
                    Text("reading.result.reflection")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.accent)
                    Text(reading.reflectionQuestion).italic()
                }

                section("reading.result.closing", reading.closing)

                Divider()

                HStack(spacing: 4) {
                    Text("reading.result.saved")
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                    Spacer()
                    if reading.creditsCharged == 0 {
                        Text("home.free")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Theme.gold)
                    } else {
                        Text("\(reading.creditsCharged)")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Theme.gold)
                        Text("reading.result.creditsUsed")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Theme.gold)
                    }
                }

                Text("reading.result.disclaimer")
                    .font(.caption2)
                    .foregroundStyle(Theme.textSecondary)
            }
        }
    }

    /// Prefers the current-language deck name for the card; falls back to the
    /// name stored with the reading (e.g. for historical/unknown IDs).
    private func localizedName(for card: ReadingCard) -> String {
        Deck.card(id: card.cardID)?.name(in: AppLanguage(storedValue: language)) ?? card.name
    }

    private func section(_ titleKey: LocalizedStringKey, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(titleKey)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.textSecondary)
            Text(text)
        }
    }
}

#Preview {
    ReadingDetailView(reading: MockAPIClient.history[0])
}
