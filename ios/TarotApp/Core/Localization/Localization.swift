import SwiftUI

/// Maps domain values to localized string keys. Actual prose localization (AI
/// output) is handled by the backend in M4; these keys cover static UI chrome.
extension Spread {
    var titleKey: LocalizedStringKey {
        switch self {
        case .daily: return "home.daily.title"
        case .oneCard: return "home.oneCard.title"
        case .threeCard: return "home.threeCard.title"
        }
    }

    var costKey: LocalizedStringKey {
        switch self {
        case .daily: return "home.free"
        case .oneCard: return "home.credit.1"
        case .threeCard: return "home.credit.2"
        }
    }
}
