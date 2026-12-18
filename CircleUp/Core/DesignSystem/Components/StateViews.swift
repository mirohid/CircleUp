import SwiftUI

struct ErrorBanner: View {
    let error: AppError
    var retry: (() -> Void)? = nil

    var body: some View {
        HStack(alignment: .top, spacing: AppSpacing.sm) {
            Image(systemName: AppIcons.warning).foregroundStyle(AppColors.error).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: AppSpacing.xs) {
                Text(error.userMessage).font(AppTypography.subheadline).foregroundStyle(AppColors.textPrimary)
                if error.isRetryable, let retry { Button("Try again", action: retry).font(AppTypography.subheadline.weight(.semibold)) }
            }
            Spacer(minLength: 0)
        }
        .padding(AppSpacing.md)
        .background(AppColors.error.opacity(0.12), in: RoundedRectangle(cornerRadius: AppRadius.md))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("error.banner")
    }
}

struct EmptyStateView: View {
    let icon: String
    let title: LocalizedStringKey
    let message: LocalizedStringKey
    var actionTitle: LocalizedStringKey? = nil
    var action: (() -> Void)? = nil

    var body: some View {
        VStack(spacing: AppSpacing.md) {
            Image(systemName: icon).font(.system(size: 44)).foregroundStyle(AppColors.primary).accessibilityHidden(true)
            Text(title).font(AppTypography.headline).foregroundStyle(AppColors.textPrimary)
            Text(message).font(AppTypography.subheadline).foregroundStyle(AppColors.textSecondary).multilineTextAlignment(.center)
            if let actionTitle, let action { Button(actionTitle, action: action).buttonStyle(.appSecondary).padding(.top, AppSpacing.xs) }
        }
        .padding(AppSpacing.xl)
        .frame(maxWidth: .infinity)
    }
}

struct OfflineBanner: View {
    var body: some View {
        Label("You're offline", systemImage: AppIcons.wifiOff)
            .font(AppTypography.caption.weight(.semibold))
            .foregroundStyle(AppColors.textPrimary)
            .padding(.horizontal, AppSpacing.md).padding(.vertical, AppSpacing.xs)
            .appGlass(in: Capsule())
            .accessibilityIdentifier("offline.banner")
    }
}

/// Shimmering placeholder block for skeleton screens.
struct SkeletonBlock: View {
    var height: CGFloat = 16
    @State private var phase = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        RoundedRectangle(cornerRadius: AppRadius.sm)
            .fill(AppColors.border)
            .frame(height: height)
            .opacity(phase ? 0.5 : 1)
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) { phase = true }
            }
            .accessibilityHidden(true)
    }
}

struct BrandMark: View {
    var size: CGFloat = 96
    var body: some View {
        Image(systemName: AppIcons.circles)
            .font(.system(size: size * 0.5, weight: .semibold))
            .foregroundStyle(AppColors.onPrimary)
            .frame(width: size, height: size)
            .background(LinearGradient(colors: [AppColors.primary, AppColors.primaryDark], startPoint: .topLeading, endPoint: .bottomTrailing),
                        in: RoundedRectangle(cornerRadius: size * 0.28))
            .accessibilityHidden(true)
    }
}
