import SwiftUI

struct CardModifier: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(AppSpacing.md)
            .background(AppColors.card, in: RoundedRectangle(cornerRadius: AppRadius.lg))
            .overlay(RoundedRectangle(cornerRadius: AppRadius.lg).stroke(AppColors.border, lineWidth: 1))
            .shadow(color: .black.opacity(AppShadows.card.opacity), radius: AppShadows.card.radius, y: AppShadows.card.y)
    }
}

extension View {
    func appCard() -> some View { modifier(CardModifier()) }
    /// Fills the screen, so short content (empty states, results) never leaves the system background showing.
    func appScreenBackground() -> some View {
        frame(maxWidth: .infinity, maxHeight: .infinity).background(AppColors.background.ignoresSafeArea())
    }
}
