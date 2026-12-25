import SwiftUI

/// Shared surface and text treatments. Screens use these instead of repeating colour/shape chains,
/// so a visual change happens in one place.
extension View {
    /// Flat card used to group rows or form controls: card fill + hairline border, no shadow.
    /// Pass `padding` when the content needs inner spacing; rows that bring their own padding use 0.
    func appGroupedCard(padding: CGFloat = 0, radius: CGFloat = AppRadius.lg) -> some View {
        self.padding(padding)
            .background(AppColors.card, in: RoundedRectangle(cornerRadius: radius))
            .overlay(RoundedRectangle(cornerRadius: radius).stroke(AppColors.border, lineWidth: 1))
    }

    /// Text-input chrome: card fill with a border that reflects focus and validation state.
    func appInputBox(isError: Bool = false, isFocused: Bool = false) -> some View {
        background(AppColors.card, in: RoundedRectangle(cornerRadius: AppRadius.md))
            .overlay(RoundedRectangle(cornerRadius: AppRadius.md)
                .stroke(isError ? AppColors.error : (isFocused ? AppColors.primary : AppColors.border), lineWidth: 1))
    }

    /// Tinted banner background (error, warning and info callouts).
    func appTintedBanner(_ tint: Color) -> some View {
        frame(maxWidth: .infinity, alignment: .leading)
            .padding(AppSpacing.md)
            .background(tint.opacity(0.12), in: RoundedRectangle(cornerRadius: AppRadius.md))
    }

    // MARK: Text roles

    /// Large heading at the top of a screen.
    func appScreenTitle() -> some View {
        font(AppTypography.largeTitle).foregroundStyle(AppColors.textPrimary).accessibilityAddTraits(.isHeader)
    }
    /// Heading for a section or a result screen.
    func appSectionTitle() -> some View {
        font(AppTypography.title).foregroundStyle(AppColors.textPrimary).accessibilityAddTraits(.isHeader)
    }
    /// Smaller heading inside a card or list.
    func appHeadline() -> some View { font(AppTypography.headline).foregroundStyle(AppColors.textPrimary) }
    /// Supporting paragraph text.
    func appBodySecondary() -> some View { font(AppTypography.body).foregroundStyle(AppColors.textSecondary) }
    /// Secondary line under a title.
    func appSubheadSecondary() -> some View { font(AppTypography.subheadline).foregroundStyle(AppColors.textSecondary) }
    /// Metadata, hints and counters.
    func appCaption() -> some View { font(AppTypography.caption).foregroundStyle(AppColors.textSecondary) }
    /// Label above a form control.
    func appFieldLabel() -> some View { font(AppTypography.subheadline.weight(.medium)).foregroundStyle(AppColors.textPrimary) }
}

/// The brand gradient used for covers and heroes until real images are loaded.
struct BrandGradient: View {
    var symbol: String? = nil
    var symbolSize: CGFloat = 44
    var body: some View {
        LinearGradient(colors: [AppColors.primary, AppColors.primaryDark], startPoint: .topLeading, endPoint: .bottomTrailing)
            .overlay { if let symbol { Image(systemName: symbol).font(.system(size: symbolSize)).foregroundStyle(AppColors.onPrimary.opacity(0.9)) } }
            .accessibilityHidden(true)
    }
}

/// Plain list whose background and rows use the app colours, so lists match every other screen in light and dark mode.
/// Rows can still override their own background with `listRowBackground`.
struct AppList<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        List { Group { content }.listRowBackground(AppColors.background) }
            .listStyle(.plain).scrollContentBackground(.hidden).background(AppColors.background)
    }
}

extension AppList {
    /// Mirrors `List(data) { row }`.
    init<Data: RandomAccessCollection, Row: View>(_ data: Data, @ViewBuilder row: @escaping (Data.Element) -> Row)
    where Data.Element: Identifiable, Content == ForEach<Data, Data.Element.ID, Row> {
        self.init { ForEach(data, content: row) }
    }
}
