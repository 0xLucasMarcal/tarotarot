import SwiftUI

struct HomeView: View {
    @Environment(AppState.self) private var app
    @State private var showSignIn = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                header
                if app.isGuest {
                    guestBanner
                }
                dailyCard
                spreadSection
                if app.isSignedIn {
                    recentSection
                }
                #if DEBUG
                referralBanner // Hidden from users until referrals are real (M5.5).
                #endif
            }
            .padding(20)
        }
        .background(Theme.background.ignoresSafeArea())
        .navigationTitle(Text("home.title"))
        .sheet(isPresented: $showSignIn) { SignInSheet() }
    }

    // MARK: - Header

    private var header: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 4) {
                Text("home.greeting")
                    .font(.subheadline)
                    .foregroundStyle(Theme.textSecondary)
                Text(app.isGuest ? "home.guest.name" : app.displayName)
                    .font(.title2.bold())
            }
            Spacer()
            if app.isSignedIn {
                NavigationLink {
                    StoreView()
                } label: {
                    CreditPill(balance: app.balance)
                }
                .buttonStyle(.plain)
            } else {
                Button { showSignIn = true } label: {
                    Text("common.signIn")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.accent)
                }
            }
        }
    }

    private var guestBanner: some View {
        CardSurface {
            HStack(spacing: 12) {
                Image(systemName: "sparkles")
                    .foregroundStyle(Theme.gold)
                Text("home.signIn.banner")
                    .font(.subheadline)
                Spacer()
                Button("common.signIn") { showSignIn = true }
                    .font(.subheadline.weight(.semibold))
            }
        }
    }

    // MARK: - Daily card

    private var dailyCard: some View {
        TimelineView(.everyMinute) { _ in // so the card comes back when the day changes
            if let reading = app.todaysDaily {
                NavigationLink {
                    ReadingDetailView(reading: reading)
                        .padding(.horizontal, 20)
                        .navigationTitle(Text("home.daily.title"))
                } label: {
                    dailyLabel(reading)
                }
                .buttonStyle(.plain)
            } else if app.dailyUsedToday {
                CardSurface {
                    HStack(spacing: 12) {
                        Image(systemName: "checkmark.seal.fill")
                            .foregroundStyle(Theme.gold)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("home.daily.title").font(.headline)
                            Text("home.daily.drawnToday")
                                .font(.subheadline)
                                .foregroundStyle(Theme.textSecondary)
                        }
                    }
                }
            } else if app.isGuest {
                Button { showSignIn = true } label: { dailyLabel() }
                    .buttonStyle(.plain)
            } else {
                NavigationLink {
                    ReadingFlowView(spread: .daily)
                } label: {
                    dailyLabel()
                }
                .buttonStyle(.plain)
            }
        }
    }

    /// Shows today's card once drawn, otherwise a face-down card.
    private func dailyLabel(_ reading: Reading? = nil) -> some View {
        CardSurface {
            HStack(spacing: 16) {
                TarotCardFace(cardID: reading?.cards.first?.cardID, orientation: reading?.cards.first?.orientation, faceUp: reading != nil)
                    .frame(width: 72)
                VStack(alignment: .leading, spacing: 6) {
                    Text("home.daily.title").font(.headline)
                    Group {
                        if let reading { Text(reading.title) } else { Text("home.daily.subtitle") }
                    }
                    .font(.subheadline)
                    .foregroundStyle(Theme.textSecondary)
                    if reading == nil {
                        Text("home.free")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Theme.gold)
                    }
                }
                Spacer()
                Image(systemName: "arrow.right")
                    .foregroundStyle(Theme.textSecondary)
            }
        }
    }

    // MARK: - Spreads

    private var spreadSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("home.choose").font(.headline)

            ForEach([Spread.oneCard, Spread.threeCard], id: \.self) { spread in
                if app.isGuest {
                    Button { showSignIn = true } label: { spreadLabel(spread) }
                        .buttonStyle(.plain)
                } else {
                    NavigationLink {
                        ReadingFlowView(spread: spread)
                    } label: {
                        spreadLabel(spread)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func spreadLabel(_ spread: Spread) -> some View {
        CardSurface {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(spread.titleKey).font(.headline)
                    Text(spread.costKey)
                        .font(.subheadline)
                        .foregroundStyle(Theme.gold)
                }
                Spacer()
                Text("home.start")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.accent)
            }
        }
    }

    // MARK: - Recent reading

    private var recentSection: some View {
        Group {
            if let first = app.readings.first {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text("home.recent").font(.headline)
                        Spacer()
                        NavigationLink {
                            HistoryView()
                        } label: {
                            Text("home.seeAll")
                                .font(.subheadline)
                                .foregroundStyle(Theme.accent)
                        }
                    }
                    NavigationLink {
                        ReadingDetailView(reading: first)
                            .padding(.horizontal, 20)
                            .navigationTitle(Text("history.detail"))
                    } label: {
                        CardSurface {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(first.spread.titleKey)
                                    .font(.caption)
                                    .foregroundStyle(Theme.textSecondary)
                                Text(first.title).font(.headline)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    // MARK: - Referral banner

    private var referralBanner: some View {
        Group {
            if app.isGuest {
                Button { showSignIn = true } label: { referralLabel }
                    .buttonStyle(.plain)
            } else {
                NavigationLink {
                    ReferralsView()
                } label: {
                    referralLabel
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var referralLabel: some View {
        CardSurface {
            HStack(spacing: 12) {
                Image(systemName: "gift.fill")
                    .foregroundStyle(Theme.gold)
                Text("home.referral.banner")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
            }
        }
    }
}

#Preview("Signed in") {
    NavigationStack { HomeView() }
        .environment(AppState.preview(authState: .signedIn))
}

#Preview("Guest") {
    NavigationStack { HomeView() }
        .environment(AppState.preview(authState: .guest))
}
