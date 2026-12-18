import SwiftUI

/// Standard screen scaffold: background + screen padding. Keeps screens consistent.
struct ScreenScaffold<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AppSpacing.lg) { content }
                .padding(AppSpacing.screenPadding)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollDismissesKeyboard(.interactively)
        .appScreenBackground()
    }
}
