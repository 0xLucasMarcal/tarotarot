import Foundation
import Observation
import StoreKit

enum AuthState {
    case signedOut
    case guest
    case signedIn
}

enum ReadingError: Error {
    case insufficientCredits(required: Int, balance: Int)
    case generationFailed
    case dailyAlreadyClaimed
    case other(String)
}

enum PurchaseOutcome {
    case credited, pending, cancelled
    /// Apple took the payment, but the server hasn't added the credits yet.
    case waitingForCredits
}

/// App-wide state. Backed by Supabase, with a mock fallback for readings and
/// sign-in when Supabase isn't configured.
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

    // MARK: Credits / readings
    var balance = 0
    /// Latest day (`yyyy-MM-dd`, profile time zone) a daily card was used, even if that reading was deleted.
    private var lastDailyDate: String?
    var dailyUsedToday: Bool { lastDailyDate == Date().day(in: timezone) }
    /// Today's daily reading; nil if not drawn yet or deleted.
    var todaysDaily: Reading? {
        let today = Date().day(in: timezone)
        return readings.first { $0.spread == .daily && $0.createdAt.day(in: timezone) == today }
    }
    var referralCode = "LUNA7K"
    var rewardedReferralsThisMonth = 2
    var readings: [Reading] = []
    var isLoadingReadings = false
    var readingsLoadFailed = false
    var readingDeleteFailed = false
    /// Mock/guest readings with no server row; they stay in the list after sign-in.
    private var localReadingIDs: Set<UUID> = []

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
        self.supabase = AppConfig.isConfigured
            ? SupabaseClient(url: AppConfig.supabaseURL, publishableKey: AppConfig.supabasePublishableKey)
            : nil

        // Restore a persisted session across launches/reinstalls.
        if let stored = try? Keychain.read(StoredSession.self, service: Keychain.service, account: Keychain.account) {
            self.session = stored
            self.authState = .signedIn
            // Show cached name/credits instantly; the network refresh happens in `restoreSessionIfNeeded`.
            applySnapshot(UserCache.load(userID: stored.user.id))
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
            await syncPurchases()
            saveSnapshot()
            await loadReadings()
        } catch AppleSignInError.cancelled {
            // User cancelled; keep current state.
        } catch {
            authError = error.localizedDescription
        }
    }

    /// Debug/testing: sign in with a real anonymous Supabase session (no Apple).
    func signInAnonymously() async {
        guard let supabase else {
            mockSignIn()
            return
        }
        authError = nil
        do {
            let stored = try await supabase.signInAnonymously()
            try Keychain.save(stored, service: Keychain.service, account: Keychain.account)
            session = stored
            authState = .signedIn
            if let row = try? await supabase.fetchProfile(userID: stored.user.id, accessToken: stored.access_token) {
                applyProfile(row)
            }
            balance = 2 // welcome bonus (server-authoritative ledger, displayed client-side)
            await syncPurchases()
            saveSnapshot()
            await loadReadings()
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
        isLoadingReadings = true // so History doesn't look empty while the token refreshes
        if let token = await validAccessToken() {
            if let row = try? await supabase.fetchProfile(userID: session.user.id, accessToken: token) {
                applyProfile(row)
            }
            await loadReadings() // after the profile: daily-card days depend on its time zone
            await syncPurchases()
            saveSnapshot()
        } else {
            // Refresh failed (revoked/expired) — drop to signed-out.
            clearSession()
        }
    }

    private func clearSession() {
        if let userID = session?.user.id {
            UserCache.clear(userID: userID)
        }
        Keychain.delete(service: Keychain.service, account: Keychain.account)
        session = nil
        displayName = ""
        locale = "en"
        timezone = TimeZone.current.identifier
        reversalsEnabled = true
        balance = 0
        lastDailyDate = nil
        readings = []
        isLoadingReadings = false
        readingsLoadFailed = false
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
            saveSnapshot()
        }
    }

    private func applyProfile(_ row: ProfileRow) {
        if let name = row.display_name, !name.isEmpty { displayName = name }
        if let l = row.locale { locale = l }
        if let tz = row.timezone { timezone = tz }
        if let r = row.reversals_enabled { reversalsEnabled = r }
        noteDailyUsed(on: row.deleted_daily_date)
    }

    private func applySnapshot(_ snapshot: UserSnapshot?) {
        guard let snapshot else { return }
        if let name = snapshot.displayName, !name.isEmpty { displayName = name }
        if let l = snapshot.locale { locale = l }
        if let tz = snapshot.timezone { timezone = tz }
        if let r = snapshot.reversalsEnabled { reversalsEnabled = r }
        if let b = snapshot.balance { balance = b }
        lastDailyDate = snapshot.lastDailyDate
    }

    private func saveSnapshot() {
        guard let session else { return }
        UserCache.save(
            UserSnapshot(
                displayName: displayName.isEmpty ? nil : displayName,
                locale: locale,
                timezone: timezone,
                reversalsEnabled: reversalsEnabled,
                balance: balance,
                lastDailyDate: lastDailyDate
            ),
            userID: session.user.id
        )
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

    private func syncBalance() async {
        guard let supabase, let session, let token = await validAccessToken() else { return }
        if let serverBalance = try? await supabase.fetchBalance(userID: session.user.id, accessToken: token) {
            balance = serverBalance
        }
    }

    // MARK: - Readings

    private func noteDailyUsed(on day: String?) {
        lastDailyDate = [lastDailyDate, day].compactMap { $0 }.max()
    }

    func loadReadings() async {
        guard let supabase, let userID = session?.user.id else { return }
        isLoadingReadings = true
        readingsLoadFailed = false
        var fetched: [Reading]?
        if let token = await validAccessToken() {
            fetched = try? await supabase.fetchReadings(userID: userID, accessToken: token)
        }
        // Signed out or switched accounts meanwhile: don't leak readings into the new list.
        guard session?.user.id == userID else { return }
        if let fetched {
            readings = Reading.merge(server: fetched, local: readings)
            noteDailyUsed(on: fetched.first { $0.spread == .daily }?.createdAt.day(in: timezone))
        }
        readingsLoadFailed = fetched == nil
        isLoadingReadings = false
    }

    func generateReading(spread: Spread, question: String?, cards: [DrawnCard], locale: String) async throws -> Reading {
        if let supabase, let session, authState == .signedIn {
            return try await generateReadingRemote(spread: spread, question: question, cards: cards, locale: locale, client: supabase, session: session)
        }
        return try await generateReadingMock(spread: spread, question: question, cards: cards)
    }

    private func generateReadingMock(spread: Spread, question: String?, cards: [DrawnCard]) async throws -> Reading {
        let cost = spread.creditCost
        guard cost == 0 || balance >= cost else {
            throw ReadingError.insufficientCredits(required: cost, balance: balance)
        }
        let reading = await api.generateReading(spread: spread, question: question, cards: cards)
        if cost > 0 { balance -= cost }
        localReadingIDs.insert(reading.id)
        readings.insert(reading, at: 0)
        if spread == .daily { noteDailyUsed(on: Date().day(in: timezone)) }
        return reading
    }

    private func generateReadingRemote(spread: Spread, question: String?, cards: [DrawnCard], locale: String, client: SupabaseClient, session: StoredSession) async throws -> Reading {
        let requestID = UUID().uuidString
        let cardDicts: [[String: Any]] = cards.enumerated().map { index, drawn in
            ["position": index, "card_id": drawn.card.id, "orientation": drawn.orientation.rawValue]
        }
        guard let token = await validAccessToken() else {
            throw ReadingError.other("Session expired")
        }
        var retries = 0
        while true {
            do {
                let response = try await client.generateReading(
                    requestID: requestID,
                    spread: spread.rawValue,
                    question: question,
                    locale: locale,
                    cards: cardDicts,
                    accessToken: token
                )
                balance = response.balance
                readings.insert(response.reading, at: 0)
                if spread == .daily { noteDailyUsed(on: Date().day(in: timezone)) }
                return response.reading
            } catch SupabaseError.http(let status, let message) {
                // Same request_id still generating server-side: wait and replay it.
                if status == 409, message.contains("request_in_progress"), retries < 4 {
                    retries += 1
                    try? await Task.sleep(for: .seconds(3))
                    continue
                }
                if status == 409, message.contains("daily_already_claimed") {
                    noteDailyUsed(on: Date().day(in: timezone))
                    await loadReadings()
                    if let todaysDaily { return todaysDaily } // e.g. drawn on another device
                    throw ReadingError.dailyAlreadyClaimed
                } else if status == 402 {
                    await syncBalance()
                    throw ReadingError.insufficientCredits(required: spread.creditCost, balance: balance)
                } else if status == 502 {
                    throw ReadingError.generationFailed
                }
                throw ReadingError.other(message)
            } catch let error as URLError where retries < 2 && [.timedOut, .networkConnectionLost].contains(error.code) {
                // A timed-out request may still finish server-side; replay with the same request_id (no second charge).
                retries += 1
                try? await Task.sleep(for: .seconds(2))
                continue
            } catch {
                throw ReadingError.other(error.localizedDescription)
            }
        }
    }

    func deleteReading(at offsets: IndexSet) {
        // Resolve IDs first: each delete shifts the remaining offsets.
        for id in offsets.map({ readings[$0].id }) {
            deleteReading(id: id)
        }
    }

    /// Removes the reading immediately and puts it back if the server delete fails.
    func deleteReading(id: UUID) {
        guard let index = readings.firstIndex(where: { $0.id == id }) else { return }
        let reading = readings.remove(at: index)
        guard !localReadingIDs.contains(id), let supabase, let userID = session?.user.id else { return }
        Task {
            do {
                guard let token = await validAccessToken() else { throw ReadingError.other("Session expired") }
                try await supabase.deleteReading(id: id, accessToken: token)
            } catch {
                // Signed out or switched accounts meanwhile: don't leak the reading into the new list.
                guard session?.user.id == userID else { return }
                let position = readings.firstIndex { $0.createdAt < reading.createdAt } ?? readings.endIndex
                readings.insert(reading, at: position)
                readingDeleteFailed = true
            }
        }
    }

    // MARK: - Purchases

    func purchase(_ product: Product) async throws -> PurchaseOutcome {
        // The token ties the purchase to this account; the server rejects any other.
        guard let userID = session.flatMap({ UUID(uuidString: $0.user.id) }) else {
            throw ReadingError.other("Not signed in")
        }
        switch try await product.purchase(options: [.appAccountToken(userID)]) {
        case .success(let result):
            return await redeem(result) ? .credited : .waitingForCredits
        case .pending:
            return .pending
        case .userCancelled:
            return .cancelled
        @unknown default:
            return .cancelled
        }
    }

    /// Purchases that finish outside `purchase`: approved by a parent, interrupted, or refunded.
    func observePurchases() async {
        for await result in Transaction.updates { _ = await redeem(result) }
    }

    /// Retries paid purchases the server hasn't confirmed, then refreshes the balance.
    func syncPurchases() async {
        for await result in Transaction.unfinished { _ = await redeem(result) }
        await syncBalance()
    }

    /// Finishes the transaction only once the server has it, so Apple keeps offering it until then.
    private func redeem(_ result: VerificationResult<Transaction>) async -> Bool {
        guard case .verified(let transaction) = result,
              let supabase, let userID = session?.user.id,
              transaction.appAccountToken == UUID(uuidString: userID),
              let token = await validAccessToken(),
              let newBalance = try? await supabase.verifyPurchase(transactionID: transaction.id, accessToken: token)
        else { return false }
        await transaction.finish()
        if session?.user.id == userID {
            balance = newBalance
            saveSnapshot()
        }
        return true
    }
}

// MARK: - Preview

extension AppState {
    /// Fixed-state instance for SwiftUI previews. Seeding via `mockSignIn()` /
    /// `signInAsGuest()` keeps previews off Keychain and the network.
    static func preview(authState: AuthState = .signedOut) -> AppState {
        let state = AppState(api: MockAPIClient())
        state.readings = MockAPIClient.history
        switch authState {
        case .signedOut: break
        case .guest: state.signInAsGuest()
        case .signedIn: state.mockSignIn()
        }
        return state
    }
}
