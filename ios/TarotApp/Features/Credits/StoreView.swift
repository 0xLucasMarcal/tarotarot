import SwiftUI

struct StoreView: View {
    @Environment(AppState.self) private var app
    @State private var showSuccess = false
    @State private var successCredits = 0
    @State private var showSignIn = false

    var body: some View {
        Group {
            if app.isGuest {
                EmptyState(
                    icon: "creditcard",
                    titleKey: "store.signIn",
                    actionKey: "common.signIn",
                    action: { showSignIn = true }
                )
            } else {
                storeContent
            }
        }
        .background(Theme.background.ignoresSafeArea())
        .navigationTitle(Text("store.title"))
        .sheet(isPresented: $showSignIn) { SignInSheet() }
    }

    private var storeContent: some View {
        ScrollView {
            VStack(spacing: 20) {
                balanceCard

                #if DEBUG
                // Hidden from users until StoreKit purchases are real (M5).
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(CreditPack.all) { pack in
                        packRow(pack)
                    }
                }
                #endif

                Text("store.note")
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)

                #if DEBUG
                Button("store.sync") {}
                    .font(.subheadline)
                #endif
            }
            .padding(20)
        }
        .alert("store.mock.success", isPresented: $showSuccess) {
            Button("common.done", role: .cancel) {}
        } message: {
            Text("+\(successCredits)")
        }
    }

    private var balanceCard: some View {
        CardSurface {
            VStack(spacing: 8) {
                Text("store.balance")
                    .font(.subheadline)
                    .foregroundStyle(Theme.textSecondary)
                Text("\(app.balance)")
                    .font(.system(size: 44, weight: .bold))
                    .foregroundStyle(app.balance < 0 ? Color.red : Theme.gold)
                    .contentTransition(.numericText())
                Text("home.balance.unit")
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
            }
            .frame(maxWidth: .infinity)
        }
    }

    private func packRow(_ pack: CreditPack) -> some View {
        CardSurface {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 8) {
                        Text(LocalizedStringKey(pack.nameKey)).font(.headline)
                        if let tag = pack.tagKey {
                            Text(LocalizedStringKey(tag))
                                .font(.caption2.weight(.semibold))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(Capsule().fill(Theme.accent.opacity(0.2)))
                                .foregroundStyle(Theme.accent)
                        }
                    }
                    Text("\(pack.credits) \(String(localized: "home.balance.unit"))")
                        .font(.subheadline)
                        .foregroundStyle(Theme.gold)
                }
                Spacer()
                Button("store.buy") {
                    app.purchase(pack)
                    successCredits = pack.credits
                    showSuccess = true
                }
                .buttonStyle(.borderedProminent)
                .tint(Theme.accent)
            }
        }
    }
}

#Preview {
    NavigationStack { StoreView() }
        .environment(AppState.preview(authState: .signedIn))
}
