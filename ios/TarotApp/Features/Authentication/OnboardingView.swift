import SwiftUI

struct OnboardingView: View {
    @Environment(AppState.self) private var app

    var body: some View {
        ScrollView {
            VStack(spacing: 28) {
                Spacer(minLength: 40)

                Image(systemName: "moon.stars.fill")
                    .font(.system(size: 64))
                    .foregroundStyle(Theme.gold)

                VStack(spacing: 8) {
                    Text("onboarding.title1")
                        .font(.largeTitle.bold())
                        .multilineTextAlignment(.center)
                    Text("onboarding.body1")
                        .foregroundStyle(Theme.textSecondary)
                        .multilineTextAlignment(.center)
                }

                VStack(alignment: .leading, spacing: 18) {
                    bullet("sparkles", "onboarding.point1")
                    bullet("globe", "onboarding.point2")
                    bullet("heart.text.square", "onboarding.point3")
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Spacer(minLength: 24)

                AppleSignInButton()

                Button("onboarding.continueAsGuest") {
                    app.signInAsGuest()
                }
                .font(.subheadline)

                #if DEBUG
                // Debug backdoor: sign in locally (mock readings) without Apple.
                Button {
                    app.mockSignIn()
                } label: {
                    Text(verbatim: "Sign in for testing (debug)")
                        .font(.subheadline)
                        .foregroundStyle(Theme.textSecondary)
                }
                // Debug: real anonymous session (hits Supabase + Kimi).
                Button {
                    Task { await app.signInAnonymously() }
                } label: {
                    Text(verbatim: "Sign in anonymously (debug)")
                        .font(.subheadline)
                        .foregroundStyle(Theme.textSecondary)
                }
                #endif

                if let error = app.authError {
                    Text(error)
                        .font(.caption)
                        .foregroundStyle(.red)
                        .multilineTextAlignment(.center)
                }

                Text("onboarding.termsNote")
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
                    .multilineTextAlignment(.center)
            }
            .padding(24)
        }
        .background(Theme.background.ignoresSafeArea())
    }

    private func bullet(_ icon: String, _ key: LocalizedStringKey) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Image(systemName: icon)
                .foregroundStyle(Theme.accent)
                .frame(width: 24)
            Text(key)
        }
    }
}

#Preview {
    OnboardingView()
        .environment(AppState.preview())
}
