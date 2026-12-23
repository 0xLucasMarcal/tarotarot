import SwiftUI

struct SettingsView: View {
    @Environment(AppState.self) private var app
    @AppStorage("appLanguage") private var language = "en"
    @State private var showDelete = false
    @State private var showSignIn = false

    var body: some View {
        @Bindable var app = app

        List {
            if app.isGuest {
                Section {
                    Button("common.signIn") { showSignIn = true }
                        .foregroundStyle(Theme.accent)
                }
            } else {
                Section {
                    NavigationLink {
                        ProfileEditorView()
                    } label: {
                        HStack(spacing: 12) {
                            avatar
                            VStack(alignment: .leading, spacing: 2) {
                                Text(app.displayName.isEmpty ? "settings.profile" : app.displayName).font(.headline)
                                Text("settings.signedInAs")
                                    .font(.caption)
                                    .foregroundStyle(Theme.textSecondary)
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }
            }

            Section {
                Picker("settings.language", selection: $language) {
                    Text("settings.language.en").tag("en")
                    Text("settings.language.pt").tag("pt-BR")
                }
                .onChange(of: language) { _, newValue in
                    Task { await app.updateProfile(locale: newValue) }
                }
                Toggle("settings.reversals", isOn: $app.reversalsEnabled)
                    .onChange(of: app.reversalsEnabled) { _, newValue in
                        Task { await app.updateProfile(reversalsEnabled: newValue) }
                    }
            } header: {
                Text("settings.readings")
            }

            Section {
                Toggle("settings.daily", isOn: $app.dailyNotificationsEnabled)
                Toggle("settings.reminder", isOn: $app.reminderNotificationsEnabled)
                #if DEBUG
                Toggle("settings.referralRewards", isOn: $app.referralRewardsNotificationsEnabled)
                #endif
            } header: {
                Text("settings.notifications")
            }

            Section {
                #if DEBUG
                if app.isSignedIn {
                    NavigationLink { ReferralsView() } label: { Text("settings.referrals") }
                }
                #endif
                Link("settings.privacy", destination: URL(string: "https://tarot.velocitytools.ai/privacy")!)
                Link("settings.terms", destination: URL(string: "https://tarot.velocitytools.ai/terms")!)
                Link("settings.support", destination: URL(string: "https://tarot.velocitytools.ai/support")!)
            } header: {
                Text("settings.about")
            }

            if app.isSignedIn {
                Section {
                    Button("settings.signOut", role: .destructive) { app.signOut() }
                    Button("settings.delete", role: .destructive) { showDelete = true }
                }
            }
        }
        .navigationTitle(Text("settings.title"))
        .sheet(isPresented: $showSignIn) { SignInSheet() }
        .confirmationDialog(
            "settings.delete.title",
            isPresented: $showDelete,
            titleVisibility: .visible
        ) {
            Button("settings.delete", role: .destructive) { Task { await app.deleteAccount() } }
            Button("common.cancel", role: .cancel) {}
        } message: {
            Text("settings.delete.message")
        }
    }

    private var avatar: some View {
        ZStack {
            Circle().fill(Theme.accent.opacity(0.2))
            Text(String(app.displayName.prefix(1)).uppercased())
                .font(.headline)
                .foregroundStyle(Theme.accent)
        }
        .frame(width: 44, height: 44)
    }
}

#Preview {
    NavigationStack { SettingsView() }
        .environment(AppState.preview(authState: .signedIn))
}
