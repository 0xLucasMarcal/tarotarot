import Foundation
import Observation

enum AuthState {
    case signedOut
    case guest
    case signedIn
}

/// App-wide state. Reads/credits are still mock (M3/M4/M5); auth + profile are
/// real from M2 (Supabase) with a mock fallback when Supabase isn't configured.
@Observable
final class AppState {
    // MARK: Auth / session
    var authState: AuthState = .signedOut
    var session: StoredSession?
    var authError: String?

    // MARK: Profile (mirrored for easy binding; synced to backend)
    var displayName = ""
    var locale = "en"
    var timezone = TimeZone.current.identifier
    var reversalsEnabled = true

    // MARK: Credits / readings (mock until M4/M5)
    var balance = 0
    var dailyUsedToday = false
    var referralCode = "LUNA7K"
    var rewardedReferralsThisMonth = 2
    var readings: [Reading]

    // MARK: Notification preferences (local; synced in M6)
    var dailyNotificationsEnabled = false
    var reminderNotificationsEnabled = false
    var referralRewardsNotificationsEnabled = true

    var isSignedIn: Bool { authState == .signedIn }
    var isGuest: Bool { authState == .guest }

    private let api: APIClient
    private let supabase: SupabaseClient?
    private let appleSignIn = AppleSignInService()

    init(api: APIClient) {
        self.api = api
        self.readings = MockAPIClient.history
        self.supabase = AppConfig.isConfigured
            ? SupabaseClient(url: AppConfig.supabaseURL, publishableKey: AppConfig.supabasePublishableKey)
            : nil

        // Restore a persisted session across launches/reinstalls.
        if let stored = try? Keychain.read(StoredSession.self, service: Keychain.service, account: Keychain.account) {
            self.session = stored
            self.authState = .signedIn
        }
    }

    // MARK: - Auth actions

    func signInAsGuest() {
        authState = .guest
    }

    func mockSignIn() {
        authState = .signedIn
        displayName = "Luna"
        balance = 2
        referralCode = "LUNA7K"
    }

    func signInWithApple() async {
        guard let supabase else {
            mockSignIn()
            return
        }
        authError = nil
        do {
            let result = try await appleSignIn.signIn()
            let stored = try await supabase.signInWithApple(idToken: result.idToken, nonce: result.rawNonce)
            try Keychain.save(stored, service: Keychain.service, account: Keychain.account)
            session = stored
            authState = .signedIn

            // Best-effort: store the Apple refresh token for account deletion.
            if let code = result.authorizationCode {
                try? await supabase.storeAppleCredential(code: code, accessToken: stored.access_token)
            }

            // Load profile (created by the handle_new_user trigger).
            if let row = try? await supabase.fetchProfile(userID: stored.user.id, accessToken: stored.access_token) {
                applyProfile(row)
            }

            // Fill a missing display name from the first Apple authorization.
            if displayName.isEmpty, let fullName = result.fullName {
                let name = [fullName.givenName, fullName.familyName].compactMap { $0 }.joined(separator: " ")
                if !name.isEmpty {
                    displayName = name
                    await updateProfile(displayName: name)
                }
            }

            balance = 2 // welcome bonus (server-authoritative ledger, displayed client-side)
        } catch AppleSignInError.cancelled {
            // User cancelled; keep current state.
        } catch {
            authError = error.localizedDescription
        }
    }

    func signOut() {
        if let supabase, let session {
            Task { await supabase.logout(accessToken: session.access_token) }
        }
        clearSession()
    }

    func deleteAccount() async {
        guard let supabase, let session else {
            clearSession()
            return
        }
        authError = nil
        do {
            try await supabase.deleteAccount(accessToken: session.access_token)
            clearSession()
        } catch {
            authError = error.localizedDescription
        }
    }

    func restoreSessionIfNeeded() async {
        guard authState == .signedIn, let supabase, let session else { return }
        if let token = await validAccessToken() {
            if let row = try? await supabase.fetchProfile(userID: session.user.id, accessToken: token) {
                applyProfile(row)
            }
        } else {
            // Refresh failed (revoked/expired) — drop to signed-out.
            clearSession()
        }
    }

    private func clearSession() {
        Keychain.delete(service: Keychain.service, account: Keychain.account)
        session = nil
        displayName = ""
        locale = "en"
        timezone = TimeZone.current.identifier
        reversalsEnabled = true
        balance = 0
        dailyUsedToday = false
        readings = MockAPIClient.history
        authState = .signedOut
    }

    // MARK: - Profile sync

    func updateProfile(
        displayName: String? = nil,
        locale: String? = nil,
        timezone: String? = nil,
        reversalsEnabled: Bool? = nil
    ) async {
        guard let supabase, let session else { return }
        var patch = ProfilePatch()
        if let displayName { patch.display_name = displayName }
        if let locale { patch.locale = locale }
        if let timezone { patch.timezone = timezone }
        if let reversalsEnabled { patch.reversals_enabled = reversalsEnabled }
        guard let token = await validAccessToken() else { return }
        if let row = try? await supabase.updateProfile(userID: session.user.id, accessToken: token, patch: patch) {
            applyProfile(row)
        }
    }

    private func applyProfile(_ row: ProfileRow) {
        if let name = row.display_name, !name.isEmpty { displayName = name }
        if let l = row.locale { locale = l }
        if let tz = row.timezone { timezone = tz }
        if let r = row.reversals_enabled { reversalsEnabled = r }
    }

    private func validAccessToken() async -> String? {
        guard var stored = session, let supabase else { return session?.access_token }
        if stored.expires_at - Date().timeIntervalSince1970 < 60 {
            if let refreshed = try? await supabase.refreshToken(stored.refresh_token) {
                stored = refreshed
                session = stored
                try? Keychain.save(stored, service: Keychain.service, account: Keychain.account)
            } else {
                return nil
            }
        }
        return stored.access_token
    }

    // MARK: - Readings (mock until M4)

    func generateReading(spread: Spread, question: String?, cards: [DrawnCard]) async -> Reading? {
        let cost = spread.creditCost
        guard cost == 0 || balance >= cost else { return nil }

        let reading = await api.generateReading(spread: spread, question: question, cards: cards)

        if cost > 0 {
            balance -= cost
        }
        readings.insert(reading, at: 0)
        if spread == .daily {
            dailyUsedToday = true
        }
        return reading
    }

    func deleteReading(at offsets: IndexSet) {
        for index in offsets.sorted(by: >) {
            readings.remove(at: index)
        }
    }

    func deleteReading(id: UUID) {
        readings.removeAll { $0.id == id }
    }

    // MARK: - Credits (mock until M5)

    func purchase(_ pack: CreditPack) {
        balance += pack.credits
    }
}
