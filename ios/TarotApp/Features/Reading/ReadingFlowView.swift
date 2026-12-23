import SwiftUI

struct ReadingFlowView: View {
    @Environment(AppState.self) private var app

    let spread: Spread

    @State private var stage: Stage
    @State private var question = ""
    @State private var drawn: [DrawnCard] = []
    @State private var reading: Reading?
    @State private var showInsufficient = false
    @State private var generationFailed = false
    @State private var dailyAlreadyClaimed = false
    @State private var genericError = false
    @State private var hasGenerated = false
    @State private var revealAngle: Double = 0

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("appLanguage") private var language = "en"

    enum Stage {
        case question, draw, generating, result
    }

    init(spread: Spread) {
        self.spread = spread
        _stage = State(initialValue: spread == .daily ? .draw : .question)
    }

    var body: some View {
        Group {
            switch stage {
            case .question: questionView
            case .draw: drawView
            case .generating: generatingView
            case .result: resultView
            }
        }
        .navigationTitle(Text(spread.titleKey))
        .navigationBarTitleDisplayMode(.inline)
        .background(Theme.background.ignoresSafeArea())
        .alert("store.mock.insufficient", isPresented: $showInsufficient) {
            Button("common.ok", role: .cancel) {}
        }
        .alert("reading.error.generation", isPresented: $generationFailed) {
            Button("common.ok", role: .cancel) {}
        }
        .alert("home.daily.drawnToday", isPresented: $dailyAlreadyClaimed) {
            Button("common.ok", role: .cancel) {}
        }
        .alert("reading.error.generic", isPresented: $genericError) {
            Button("common.ok", role: .cancel) {}
        }
    }

    // MARK: - Question

    private var questionView: some View {
        VStack(spacing: 20) {
            VStack(alignment: .leading, spacing: 12) {
                Text("reading.question.title").font(.headline)
                TextField("reading.question.placeholder", text: $question, axis: .vertical)
                    .lineLimit(3...6)
                    .padding(14)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(Theme.surface)
                    )
                Text("reading.question.optional")
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
                Text(spread.costKey)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.gold)
            }
            Spacer()
            Button("reading.draw.cta") {
                stage = .draw
            }
            .buttonStyle(PrimaryButtonStyle())
        }
        .padding(20)
    }

    // MARK: - Draw

    private var drawView: some View {
        VStack(spacing: 24) {
            Spacer()

            HStack(spacing: 12) {
                ForEach(0..<spread.cardCount, id: \.self) { index in
                    if index < drawn.count {
                        TarotCardFace(cardID: drawn[index].card.id, orientation: drawn[index].orientation, faceUp: true)
                            .frame(maxWidth: spread.cardCount == 1 ? 180 : .infinity)
                            .rotation3DEffect(.degrees(revealAngle), axis: (x: 0, y: 1, z: 0))
                    } else {
                        TarotCardFace(cardID: nil, orientation: nil, faceUp: false)
                            .frame(maxWidth: spread.cardCount == 1 ? 180 : .infinity)
                    }
                }
            }
            .padding(.horizontal, 20)

            if drawn.isEmpty {
                Button("reading.draw.action") { draw() }
                    .buttonStyle(PrimaryButtonStyle())
            } else {
                HStack {
                    Text(app.reversalsEnabled ? "reading.draw.reversalsOn" : "reading.draw.reversalsOff")
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                    Spacer()
                    Button("reading.draw.redraw") { draw() }
                        .font(.subheadline)
                }
                Button("reading.draw.reveal") { startGenerating() }
                    .buttonStyle(PrimaryButtonStyle())
            }

            Spacer()
        }
        .padding(20)
    }

    // MARK: - Generating

    private var generatingView: some View {
        VStack(spacing: 16) {
            Spacer()
            ProgressView()
                .controlSize(.large)
                .tint(Theme.accent)
            Text("reading.generating").font(.headline)
            Text("reading.generating.hint")
                .font(.subheadline)
                .foregroundStyle(Theme.textSecondary)
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .task {
            guard !hasGenerated else { return }
            hasGenerated = true
            let trimmed = question.trimmingCharacters(in: .whitespacesAndNewlines)
            do {
                let result = try await app.generateReading(
                    spread: spread,
                    question: trimmed.isEmpty ? nil : trimmed,
                    cards: drawn,
                    locale: AppLanguage(storedValue: language).rawValue
                )
                reading = result
                stage = .result
            } catch ReadingError.insufficientCredits {
                showInsufficient = true
                stage = .draw
            } catch ReadingError.generationFailed {
                generationFailed = true
                stage = .draw
            } catch ReadingError.dailyAlreadyClaimed {
                dailyAlreadyClaimed = true
                stage = .draw
            } catch {
                genericError = true
                stage = .draw
            }
        }
    }

    // MARK: - Result

    private var resultView: some View {
        ScrollView {
            VStack(spacing: 20) {
                if let reading {
                    ReadingDetailView(reading: reading)
                }
                if spread != .daily { // one per day
                    Button("reading.result.newReading") { restart() }
                        .buttonStyle(PrimaryButtonStyle())
                }
            }
            .padding(20)
        }
    }

    // MARK: - Actions

    private func draw() {
        revealAngle = reduceMotion ? 0 : 90
        drawn = Deck.draw(count: spread.cardCount, reversalsEnabled: app.reversalsEnabled)
        guard !reduceMotion else { return }
        withAnimation(.spring(response: 0.5, dampingFraction: 0.72)) {
            revealAngle = 0
        }
    }

    private func startGenerating() {
        stage = .generating
        hasGenerated = false
    }

    private func restart() {
        reading = nil
        drawn = []
        question = ""
        hasGenerated = false
        revealAngle = 0
        stage = .question
    }
}

#Preview("One card") {
    NavigationStack { ReadingFlowView(spread: .oneCard) }
        .environment(AppState.preview(authState: .signedIn))
}

#Preview("Three card") {
    NavigationStack { ReadingFlowView(spread: .threeCard) }
        .environment(AppState.preview(authState: .signedIn))
}
