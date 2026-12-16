import Foundation

/// Client-side Supabase configuration.
///
/// The publishable key is public by design and safe to embed in the app. Values
/// can be overridden via Info.plist keys (`SupabaseURL`, `SupabasePublishableKey`)
/// for per-environment builds; otherwise the linked production project is used.
enum AppConfig {
    static let supabaseURL: String =
        Bundle.main.object(forInfoDictionaryKey: "SupabaseURL") as? String
        ?? "https://kjznzfxosaeihbgkiudc.supabase.co"

    static let supabasePublishableKey: String =
        Bundle.main.object(forInfoDictionaryKey: "SupabasePublishableKey") as? String
        ?? "sb_publishable_PBuOEnwXFl0r0P2X4ond0w_oX5lDjV6"

    static var isConfigured: Bool {
        !supabaseURL.isEmpty && !supabasePublishableKey.isEmpty
    }
}
