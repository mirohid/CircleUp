import SwiftUI

/// Liquid Glass where available (iOS 26+), material fallback before that.
/// Use sparingly: floating controls, overlays, bars — not every card.
extension View {
    @ViewBuilder
    func appGlass<S: Shape>(in shape: S, interactive: Bool = false) -> some View {
        if #available(iOS 26.0, *) {
            self.glassEffect(interactive ? .regular.interactive() : .regular, in: shape)
        } else {
            self.background(.ultraThinMaterial, in: shape)
                .overlay(shape.stroke(AppColors.border.opacity(0.6), lineWidth: 0.5))
        }
    }
}
