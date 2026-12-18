import SwiftUI

/// Layout rules that let one codebase run from iPhone SE (375×667) through Pro Max, landscape,
/// large Dynamic Type sizes and wider canvases such as a foldable inner display or iPad.
enum AppLayout {
    /// Readable column width on wide canvases. Phones are narrower than this, so they are unaffected.
    static let maxContentWidth: CGFloat = 700
    /// Narrowest width we design for (iPhone SE).
    static let minSupportedWidth: CGFloat = 320
}

extension View {
    /// Centres content in a readable column when the canvas is wider than `AppLayout.maxContentWidth`.
    func readableWidth() -> some View {
        frame(maxWidth: AppLayout.maxContentWidth).frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// Lays children out side by side when they fit, and stacks them when space is tight
/// (small phones, landscape split, large Dynamic Type).
struct AdaptiveRow<Content: View>: View {
    var spacing: CGFloat = AppSpacing.sm
    @ViewBuilder var content: Content
    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: spacing) { content }
            VStack(spacing: spacing) { content }
        }
    }
}

/// Grid whose column count follows the available width instead of the device model.
struct AdaptiveGrid<Content: View>: View {
    var minimum: CGFloat = 150
    var spacing: CGFloat = AppSpacing.sm
    @ViewBuilder var content: Content
    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: minimum), spacing: spacing, alignment: .top)], spacing: spacing) { content }
    }
}

/// Side-by-side at normal text sizes; stacks vertically at accessibility sizes so text keeps the full width.
struct AdaptiveHStack<Content: View>: View {
    var alignment: VerticalAlignment = .center
    var spacing: CGFloat = AppSpacing.md
    @Environment(\.dynamicTypeSize) private var typeSize
    @ViewBuilder var content: Content
    var body: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: spacing))
            : AnyLayout(HStackLayout(alignment: alignment, spacing: spacing))
        layout { content }
    }
}
