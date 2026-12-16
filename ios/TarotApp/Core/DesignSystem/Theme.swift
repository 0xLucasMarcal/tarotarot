import SwiftUI

extension Color {
    /// Builds a color that adapts to the active color scheme.
    init(light: Color, dark: Color) {
        self.init(UIColor { trait in
            trait.userInterfaceStyle == .dark ? UIColor(dark) : UIColor(light)
        })
    }
}

enum Theme {
    static let accent = Color(red: 0.64, green: 0.49, blue: 0.89)   // mystic violet
    static let gold = Color(red: 0.85, green: 0.71, blue: 0.44)

    static let background = Color(
        light: Color(red: 0.97, green: 0.95, blue: 0.93),
        dark: Color(red: 0.07, green: 0.06, blue: 0.09)
    )

    static let surface = Color(
        light: .white,
        dark: Color(red: 0.12, green: 0.11, blue: 0.16)
    )

    static let surfaceElevated = Color(
        light: Color(red: 0.96, green: 0.94, blue: 0.91),
        dark: Color(red: 0.16, green: 0.14, blue: 0.20)
    )

    static let textPrimary = Color(
        light: Color(red: 0.13, green: 0.11, blue: 0.16),
        dark: Color(red: 0.94, green: 0.92, blue: 0.96)
    )

    static let textSecondary = Color(
        light: Color(red: 0.40, green: 0.37, blue: 0.44),
        dark: Color(red: 0.70, green: 0.67, blue: 0.76)
    )

    static let cardBackTop = Color(red: 0.18, green: 0.13, blue: 0.30)
    static let cardBackBottom = Color(red: 0.09, green: 0.07, blue: 0.16)

    static func spacing(_ multiplier: CGFloat) -> CGFloat { 4 * multiplier }
}
