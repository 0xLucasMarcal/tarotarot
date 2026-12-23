import Foundation

/// Wire models for Supabase Auth (GoTrue) and PostgREST. Marked `nonisolated`
/// so `Codable` synthesis stays nonisolated under the project's MainActor
/// default isolation. Keys match GoTrue/PostgREST snake_case responses.

nonisolated struct SessionUser: Codable, Sendable, Equatable {
    let id: String
}

nonisolated struct StoredSession: Codable, Sendable, Equatable {
    let access_token: String
    let refresh_token: String
    let expires_at: Double
    let user: SessionUser
}

nonisolated struct ProfileRow: Codable, Sendable {
    var id: String?
    var display_name: String?
    var locale: String?
    var timezone: String?
    var reversals_enabled: Bool?
    var created_at: String?
    var deleted_daily_date: String?
}

nonisolated struct ProfilePatch {
    var display_name: String?
    var locale: String?
    var timezone: String?
    var reversals_enabled: Bool?

    var dictionary: [String: Any] {
        var d: [String: Any] = [:]
        if let display_name { d["display_name"] = display_name }
        if let locale { d["locale"] = locale }
        if let timezone { d["timezone"] = timezone }
        if let reversals_enabled { d["reversals_enabled"] = reversals_enabled }
        return d
    }
}
