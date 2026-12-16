import SwiftUI
import Foundation

@main
struct TarotApp: App {
    @State private var appState: AppState

    init() {
        #if DEBUG
        let deckIssues = Deck.validate(Deck.cards)
        assert(deckIssues.isEmpty, "Deck validation failed: \(deckIssues)")
        #endif

        let state = AppState(api: MockAPIClient())
        // UI-test hooks: launch with "-uiTestSignedIn" or "-uiTestGuest" to skip onboarding.
        let arguments = ProcessInfo.processInfo.arguments
        if arguments.contains("-uiTestSignedIn") {
            state.mockSignIn()
        } else if arguments.contains("-uiTestGuest") {
            state.signInAsGuest()
        }
        _appState = State(initialValue: state)
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(appState)
                .tint(Theme.accent)
        }
    }
}
