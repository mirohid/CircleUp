import SwiftUI

struct PrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(AppTypography.button)
            .foregroundStyle(AppColors.onPrimary)
            .frame(maxWidth: .infinity, minHeight: AppSpacing.buttonHeight)
            .background(AppColors.primary.opacity(isEnabled ? 1 : 0.4), in: RoundedRectangle(cornerRadius: AppRadius.lg))
            .opacity(configuration.isPressed ? 0.85 : 1)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
    }
}

struct DestructiveButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(AppTypography.button)
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, minHeight: AppSpacing.buttonHeight)
            .background(AppColors.error.opacity(isEnabled ? 1 : 0.4), in: RoundedRectangle(cornerRadius: AppRadius.lg))
            .opacity(configuration.isPressed ? 0.85 : 1)
    }
}

struct SecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(AppTypography.button)
            .foregroundStyle(AppColors.primary)
            .frame(maxWidth: .infinity, minHeight: AppSpacing.buttonHeight)
            .background(AppColors.primaryLight, in: RoundedRectangle(cornerRadius: AppRadius.lg))
            .opacity(configuration.isPressed ? 0.85 : 1)
    }
}

struct OutlineButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(AppTypography.button)
            .foregroundStyle(AppColors.textPrimary)
            .frame(maxWidth: .infinity, minHeight: AppSpacing.buttonHeight)
            .overlay(RoundedRectangle(cornerRadius: AppRadius.lg).stroke(AppColors.border, lineWidth: 1))
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

extension ButtonStyle where Self == PrimaryButtonStyle { static var appPrimary: PrimaryButtonStyle { .init() } }
extension ButtonStyle where Self == DestructiveButtonStyle { static var appDestructive: DestructiveButtonStyle { .init() } }
extension ButtonStyle where Self == SecondaryButtonStyle { static var appSecondary: SecondaryButtonStyle { .init() } }
extension ButtonStyle where Self == OutlineButtonStyle { static var appOutline: OutlineButtonStyle { .init() } }

/// Button with built-in loading state. Prevents duplicate taps while `isLoading`.
struct LoadingButton: View {
    let title: LocalizedStringKey
    var isLoading: Bool
    var destructive = false
    var action: () -> Void

    var body: some View {
        Group {
            if destructive { button.buttonStyle(.appDestructive) } else { button.buttonStyle(.appPrimary) }
        }
        .disabled(isLoading)
        .accessibilityValue(isLoading ? Text("Loading") : Text(""))
    }

    private var button: some View {
        Button(action: action) {
            ZStack {
                Text(title).opacity(isLoading ? 0 : 1)
                if isLoading { ProgressView().tint(AppColors.onPrimary) }
            }
        }
    }
}
