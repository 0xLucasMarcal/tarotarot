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
                URLQueryItem(name: "select", value: "id,display_name,locale,timezone,reversals_enabled,created_at"),
            ],
            accessToken: accessToken
        )
        let rows = try Self.decode([ProfileRow].self, from: data)
        guard let row = rows.first else { throw SupabaseError.missingProfile }
        return row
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

    // MARK: - Helpers

    private func send(
        _ path: String,
        method: String,
        query: [URLQueryItem] = [],
        body: Data? = nil,
        accessToken: String? = nil,
        extraHeaders: [String: String] = [:]
    ) async throws -> Data {
        guard var comps = URLComponents(url: baseURL.appendingPathComponent(path), resolvingAgainstBaseURL: false) else {
            throw SupabaseError.notConfigured
        }
        if !query.isEmpty { comps.queryItems = query }
        guard let url = comps.url else { throw SupabaseError.notConfigured }

        var request = URLRequest(url: url)
        request.httpMethod = method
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
        try JSONDecoder().decode(T.self, from: data)
    }
}
