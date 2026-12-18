import SwiftUI

/// Typography built on system text styles so everything scales with Dynamic Type.
enum AppTypography {
    static let largeTitle = Font.largeTitle.weight(.bold)
    static let title = Font.title2.weight(.bold)
    static let headline = Font.headline
    static let body = Font.body
    static let callout = Font.callout
    static let subheadline = Font.subheadline
    static let caption = Font.caption
    static let button = Font.body.weight(.semibold)
}
