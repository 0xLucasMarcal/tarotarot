import SwiftUI

/// Reusable native Sign in with Apple button (uses `AppState.signInWithApple()`).
struct AppleSignInButton: View {
    @Environment(AppState.self) private var app

    var body: some View {
        Button {
            Task { await app.signInWithApple() }
        } label: {
            Label("common.signIn", systemImage: "apple.logo")
        }
        .buttonStyle(PrimaryButtonStyle())
    }
}

/// Contextual sign-in sheet for guests who tap a gated action.
struct SignInSheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 20) {
            Image(systemName: "moon.stars.fill")
                .font(.largeTitle)
                .foregroundStyle(Theme.gold)
            Text("onboarding.title1")
                .font(.title2.bold())
                .multilineTextAlignment(.center)
            Text("onboarding.signInPrompt")
                .foregroundStyle(Theme.textSecondary)
                .multilineTextAlignment(.center)
            AppleSignInButton()
            Button("common.cancel") { dismiss() }
                .font(.subheadline)
        }
        .padding(24)
        .presentationDetents([.medium])
    }
}

#Preview("Button") {
    AppleSignInButton()
        .environment(AppState.preview())
}

#Preview("Sheet") {
    SignInSheet()
        .environment(AppState.preview())
}
