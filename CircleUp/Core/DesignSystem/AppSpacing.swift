import SwiftUI

/// 8-point spacing grid.
enum AppSpacing {
    static let xxs: CGFloat = 4
    static let xs: CGFloat = 8
    static let sm: CGFloat = 12
    static let md: CGFloat = 16
    static let lg: CGFloat = 24
    static let xl: CGFloat = 32
    static let xxl: CGFloat = 48
    static let screenPadding: CGFloat = 20
    static let buttonHeight: CGFloat = 52
    static let inputHeight: CGFloat = 52
}

enum AppRadius {
    static let sm: CGFloat = 8
    static let md: CGFloat = 12
    static let lg: CGFloat = 16
    static let xl: CGFloat = 24
    static let pill: CGFloat = 999
}

enum AppShadows {
    struct Shadow { let radius: CGFloat; let y: CGFloat; let opacity: Double }
    static let card = Shadow(radius: 12, y: 4, opacity: 0.06)
    static let floating = Shadow(radius: 20, y: 8, opacity: 0.14)
}
