import SwiftUI

struct RootView: View {
    @Environment(AppState.self) private var app
    @AppStorage("appLanguage") private var language = "en"

    var body: some View {
        Group {
            switch app.authState {
            case .signedOut: OnboardingView()
            case .guest, .signedIn: MainTabView()
            }
        }
        .environment(\.locale, Locale(identifier: language == "pt-BR" ? "pt-BR" : "en"))
        .task {
            await app.restoreSessionIfNeeded() // first, so the two never refresh the token at once
            await app.observePurchases()
        }
    }
}
