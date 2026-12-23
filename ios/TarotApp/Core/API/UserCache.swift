import Foundation

/// Non-sensitive snapshot of the signed-in user's display fields and credit
/// balance. Restored on launch so the UI shows instantly, then refreshed from
/// the network in the background. Keyed by user id; cleared on sign-out.
nonisolated struct UserSnapshot: Codable, Sendable, Equatable {
    var displayName: String?
    var locale: String?
    var timezone: String?
    var reversalsEnabled: Bool?
    var balance: Int?
    var lastDailyDate: String?
}

enum UserCache {
    private static let defaults = UserDefaults.standard
    private static func key(_ userID: String) -> String { "userSnapshot.\(userID)" }

    static func load(userID: String) -> UserSnapshot? {
        guard let data = defaults.data(forKey: key(userID)) else { return nil }
        return try? JSONDecoder().decode(UserSnapshot.self, from: data)
    }

    static func save(_ snapshot: UserSnapshot, userID: String) {
        guard let data = try? JSONEncoder().encode(snapshot) else { return }
        defaults.set(data, forKey: key(userID))
    }

    static func clear(userID: String) {
        defaults.removeObject(forKey: key(userID))
    }
}
