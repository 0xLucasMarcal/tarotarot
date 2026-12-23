import Foundation

enum SupabaseError: Error, LocalizedError {
    case notConfigured
    case http(status: Int, message: String)
    case missingProfile

    var errorDescription: String? {
        switch self {
        case .notConfigured: return "Supabase is not configured."
        case .http(let status, let message): return "HTTP \(status): \(message)"
        case .missingProfile: return "Profile not found."
        }
    }
}

nonisolated struct GenerateReadingResponse: Codable, Sendable {
    let reading: Reading
    let balance: Int
    let replayed: Bool
}

extension JSONDecoder {
    /// Decodes Supabase/PostgREST timestamps (ISO-8601 with up to 6 fractional seconds).
    static var supabase: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { d in
            let container = try d.singleValueContainer()
            let string = try container.decode(String.self)
            if let date = Self.parseISO8601(string) { return date }
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Invalid date: \(string)")
        }
        return decoder
    }

    private static func parseISO8601(_ string: String) -> Date? {
        let isoFrac = ISO8601DateFormatter()
        isoFrac.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = isoFrac.date(from: string) { return date }
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime]
        if let date = iso.date(from: string) { return date }
        // Postgres microseconds → trim to 3 fractional digits.
        let trimmed = string.replacingOccurrences(
            of: #"(\.\d{3})\d+(?=[+-]|Z|$)"#,
            with: "$1",
            options: .regularExpression
        )
        return isoFrac.date(from: trimmed)
    }
}

/// Thin, dependency-free Supabase client over URLSession (per the plan's
/// "URLSession or a thin typed client" guidance). Covers the M2 surface:
/// Sign in with Apple (id_token grant), token refresh, profile CRUD, and the
/// `apple-credential` / `delete-account` Edge Functions.
struct SupabaseClient {
    let baseURL: URL
    let publishableKey: String

    init(url: String, publishableKey: String) {
        self.baseURL = URL(string: url.hasSuffix("/") ? String(url.dropLast()) : url)!
        self.publishableKey = publishableKey
    }

    // MARK: - Auth

    func signInWithApple(idToken: String, nonce: String) async throws -> StoredSession {
        let body = try Self.json(["provider": "apple", "id_token": idToken, "nonce": nonce])
        let data = try await send(
            "auth/v1/token",
            method: "POST",
            query: [URLQueryItem(name: "grant_type", value: "id_token")],
            body: body
        )
        return try Self.decode(StoredSession.self, from: data)
    }

    func signInAnonymously() async throws -> StoredSession {
        let data = try await send("auth/v1/signup", method: "POST", body: Data("{}".utf8))
        return try Self.decode(StoredSession.self, from: data)
    }

    func refreshToken(_ refreshToken: String) async throws -> StoredSession {
        let body = try Self.json(["refresh_token": refreshToken])
        let data = try await send(
            "auth/v1/token",
            method: "POST",
            query: [URLQueryItem(name: "grant_type", value: "refresh_token")],
            body: body
        )
        return try Self.decode(StoredSession.self, from: data)
    }

    func logout(accessToken: String) async {
        _ = try? await send("auth/v1/logout", method: "POST", body: Data("{}".utf8), accessToken: accessToken)
    }

    // MARK: - Profile (PostgREST)

    func fetchProfile(userID: String, accessToken: String) async throws -> ProfileRow {
        let data = try await send(
            "rest/v1/profiles",
            method: "GET",
            query: [
                URLQueryItem(name: "id", value: "eq.\(userID)"),
                URLQueryItem(name: "select", value: "id,display_name,locale,timezone,reversals_enabled,created_at,deleted_daily_date"),
            ],
            accessToken: accessToken
        )
        let rows = try Self.decode([ProfileRow].self, from: data)
        guard let row = rows.first else { throw SupabaseError.missingProfile }
        return row
    }

    func fetchBalance(userID: String, accessToken: String) async throws -> Int {
        struct Row: Decodable { let balance: Int }
        let data = try await send(
            "rest/v1/credit_balances",
            method: "GET",
            query: [
                URLQueryItem(name: "user_id", value: "eq.\(userID)"),
                URLQueryItem(name: "select", value: "balance"),
            ],
            accessToken: accessToken
        )
        return try Self.decode([Row].self, from: data).first?.balance ?? 0
    }

    func updateProfile(userID: String, accessToken: String, patch: ProfilePatch) async throws -> ProfileRow {
        let body = try Self.json(patch.dictionary)
        let data = try await send(
            "rest/v1/profiles",
            method: "PATCH",
            query: [URLQueryItem(name: "id", value: "eq.\(userID)")],
            body: body,
            accessToken: accessToken,
            extraHeaders: ["Prefer": "return=representation"]
        )
        let rows = try Self.decode([ProfileRow].self, from: data)
        guard let row = rows.first else { throw SupabaseError.missingProfile }
        return row
    }

    // MARK: - Edge Functions

    func storeAppleCredential(code: String, accessToken: String) async throws {
        let body = try Self.json(["authorization_code": code])
        _ = try await send("functions/v1/apple-credential", method: "POST", body: body, accessToken: accessToken)
    }

    func deleteAccount(accessToken: String) async throws {
        let body = try Self.json(["confirm": "DELETE"])
        _ = try await send("functions/v1/delete-account", method: "POST", body: body, accessToken: accessToken)
    }

    // MARK: - Readings

    func generateReading(
        requestID: String,
        spread: String,
        question: String?,
        locale: String,
        cards: [[String: Any]],
        accessToken: String
    ) async throws -> GenerateReadingResponse {
        var body: [String: Any] = [
            "request_id": requestID,
            "spread": spread,
            "locale": locale,
            "cards": cards,
        ]
        body["question"] = question ?? NSNull()
        let data = try Self.json(body)
        let responseData = try await send(
            "functions/v1/generate-reading",
            method: "POST",
            body: data,
            accessToken: accessToken,
            timeout: 150
        )
        return try Self.decode(GenerateReadingResponse.self, from: responseData)
    }

    /// shortcut: one request, so at most 1000 readings (Supabase's default row cap); page with `Range` if anyone gets near it.
    func fetchReadings(userID: String, accessToken: String) async throws -> [Reading] {
        let data = try await send(
            "rest/v1/readings",
            method: "GET",
            query: [
                URLQueryItem(name: "user_id", value: "eq.\(userID)"),
                URLQueryItem(name: "status", value: "eq.completed"),
                URLQueryItem(name: "select", value: Reading.serverColumns),
                URLQueryItem(name: "order", value: "created_at.desc"),
                URLQueryItem(name: "cards.order", value: "position"),
            ],
            accessToken: accessToken
        )
        return try Self.decode([Reading].self, from: data)
    }

    func deleteReading(id: UUID, accessToken: String) async throws {
        _ = try await send(
            "rest/v1/readings",
            method: "DELETE",
            query: [URLQueryItem(name: "id", value: "eq.\(id.uuidString)")],
            accessToken: accessToken
        )
    }

    // MARK: - Purchases

    /// The server checks the transaction with Apple and returns the new balance. Safe to repeat.
    func verifyPurchase(transactionID: UInt64, accessToken: String) async throws -> Int {
        struct Response: Decodable { let balance: Int }
        let data = try await send(
            "functions/v1/verify-purchase",
            method: "POST",
            body: Self.json(["transaction_id": String(transactionID)]),
            accessToken: accessToken
        )
        return try Self.decode(Response.self, from: data).balance
    }

    // MARK: - Helpers

    private func send(
        _ path: String,
        method: String,
        query: [URLQueryItem] = [],
        body: Data? = nil,
        accessToken: String? = nil,
        extraHeaders: [String: String] = [:],
        timeout: TimeInterval? = nil
    ) async throws -> Data {
        guard var comps = URLComponents(url: baseURL.appendingPathComponent(path), resolvingAgainstBaseURL: false) else {
            throw SupabaseError.notConfigured
        }
        if !query.isEmpty { comps.queryItems = query }
        guard let url = comps.url else { throw SupabaseError.notConfigured }

        var request = URLRequest(url: url)
        request.httpMethod = method
        if let timeout { request.timeoutInterval = timeout }
        request.setValue(publishableKey, forHTTPHeaderField: "apikey")
        if let accessToken {
            request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        }
        for (key, value) in extraHeaders {
            request.setValue(value, forHTTPHeaderField: key)
        }
        if let body {
            request.httpBody = body
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw SupabaseError.http(status: -1, message: "No HTTP response")
        }
        guard (200..<300).contains(http.statusCode) else {
            let message = String(data: data, encoding: .utf8) ?? ""
            throw SupabaseError.http(status: http.statusCode, message: message)
        }
        return data
    }

    private static func json(_ object: [String: Any]) throws -> Data {
        try JSONSerialization.data(withJSONObject: object)
    }

    private static func decode<T: Decodable>(_ type: T.Type, from data: Data) throws -> T {
        try JSONDecoder.supabase.decode(T.self, from: data)
    }
}
