import SwiftUI
import UIKit

/// Semantic colour tokens. Every token resolves dynamically for light/dark mode.
enum AppColors {
    static let primary = dynamic(light: 0x7655D9, dark: 0xA78BFA)
    static let primaryDark = dynamic(light: 0x5B3DB8, dark: 0x8B6CF0)
    static let primaryLight = dynamic(light: 0xF1EDFF, dark: 0x2D2745)
    static let background = dynamic(light: 0xFAF9FD, dark: 0x14131B)
    static let card = dynamic(light: 0xFFFFFF, dark: 0x201E29)
    static let elevated = dynamic(light: 0xFFFFFF, dark: 0x292635)
    static let textPrimary = dynamic(light: 0x242136, dark: 0xF7F5FC)
    static let textSecondary = dynamic(light: 0x777487, dark: 0xAAA5BA)
    static let border = dynamic(light: 0xECEAF2, dark: 0x373342)
    static let success = dynamic(light: 0x2E9D70, dark: 0x55C99A)
    static let warning = dynamic(light: 0xE5A443, dark: 0xF0B85C)
    static let error = dynamic(light: 0xE35D69, dark: 0xF17C88)
    /// Text/icon colour placed on top of `primary` fills.
    static let onPrimary = Color.white

    private static func dynamic(light: UInt32, dark: UInt32) -> Color {
        Color(uiColor: UIColor { traits in
            UIColor(hex: traits.userInterfaceStyle == .dark ? dark : light)
        })
    }
}

extension UIColor {
    convenience init(hex: UInt32) {
        self.init(
            red: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: 1
        )
    }
}
