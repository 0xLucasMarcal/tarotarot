import SwiftUI

struct MainTabView: View {
    var body: some View {
        TabView {
            NavigationStack { HomeView() }
                .tabItem { Label("tab.home", systemImage: "sparkles") }

            NavigationStack { HistoryView() }
                .tabItem { Label("tab.history", systemImage: "clock.arrow.circlepath") }

            NavigationStack { StoreView() }
                .tabItem { Label("tab.store", systemImage: "creditcard") }

            NavigationStack { SettingsView() }
                .tabItem { Label("tab.settings", systemImage: "gearshape") }
        }
    }
}

#Preview {
    MainTabView()
        .environment(AppState.preview(authState: .signedIn))
}
