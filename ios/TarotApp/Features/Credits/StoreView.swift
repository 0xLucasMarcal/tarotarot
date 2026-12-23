import StoreKit
import SwiftUI

struct StoreView: View {
    @Environment(AppState.self) private var app
    /// Nil while loading, empty if loading failed.
    @State private var products: [Product]?
    @State private var isBusy = false
    @State private var alertKey: LocalizedStringKey?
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
                packs

                Text("store.note")
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)

                Button("store.sync") {
                    Task {
                        isBusy = true
                        await app.syncPurchases()
                        isBusy = false
                    }
                }
                .font(.subheadline)
                .disabled(isBusy)
            }
            .padding(20)
        }
        .task {
            await loadProducts()
            await app.syncPurchases()
        }
        .alert(alertKey ?? "", isPresented: Binding(get: { alertKey != nil }, set: { if !$0 { alertKey = nil } })) {
            Button("common.ok", role: .cancel) {}
        }
    }

    @ViewBuilder
    private var packs: some View {
        if let products, !products.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                ForEach(CreditPack.all) { pack in
                    if let product = products.first(where: { $0.id == pack.id }) {
                        packRow(pack, product)
                    }
                }
            }
        } else if products == nil {
            ProgressView()
        } else {
            EmptyState(
                icon: "wifi.exclamationmark",
                titleKey: "store.load.error",
                actionKey: "common.retry",
                action: { Task { await loadProducts() } }
            )
        }
    }

    private func loadProducts() async {
        products = nil
        products = (try? await Product.products(for: CreditPack.all.map(\.id))) ?? []
    }

    private func buy(_ product: Product) async {
        isBusy = true
        defer { isBusy = false }
        do {
            switch try await app.purchase(product) {
            case .credited: alertKey = "store.success"
            case .pending: alertKey = "store.pending"
            case .waitingForCredits: alertKey = "store.waiting"
            case .cancelled: break
            }
        } catch {
            alertKey = "store.error"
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

    private func packRow(_ pack: CreditPack, _ product: Product) -> some View {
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
                Button(product.displayPrice) { Task { await buy(product) } }
                    .buttonStyle(.borderedProminent)
                    .tint(Theme.accent)
                    .disabled(isBusy)
                    .accessibilityLabel(Text(verbatim: "\(String(localized: "store.buy")) \(pack.credits), \(product.displayPrice)"))
            }
        }
    }
}

#Preview {
    NavigationStack { StoreView() }
        .environment(AppState.preview(authState: .signedIn))
}
