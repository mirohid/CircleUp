import SwiftUI

struct ActivityCardView: View {
    let model: ActivityCardModel
    var onSave: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ZStack(alignment: .topTrailing) {
                LinearGradient(colors: [AppColors.primary.opacity(0.9), AppColors.primaryDark], startPoint: .topLeading, endPoint: .bottomTrailing)
                    .frame(height: 96)
                    .overlay(alignment: .bottomLeading) {
                        Label(model.categoryName, systemImage: model.symbol)
                            .font(AppTypography.caption.weight(.semibold)).foregroundStyle(AppColors.onPrimary).padding(AppSpacing.sm)
                    }
                Button(action: onSave) {
                    Image(systemName: model.isSaved ? "heart.fill" : "heart")
                        .foregroundStyle(model.isSaved ? AppColors.error : AppColors.textPrimary)
                        .frame(width: 44, height: 44).appGlass(in: Circle(), interactive: true)
                }
                .padding(AppSpacing.xxs)
                .accessibilityLabel(model.isSaved ? "Remove from saved" : "Save activity")
            }
            VStack(alignment: .leading, spacing: AppSpacing.xxs) {
                Text(model.title).font(AppTypography.headline).foregroundStyle(AppColors.textPrimary).lineLimit(2)
                Label(model.dateText, systemImage: "calendar").font(AppTypography.subheadline).foregroundStyle(AppColors.textSecondary)
                Label([model.locationText, model.distanceText].compactMap { $0 }.joined(separator: " · "), systemImage: AppIcons.location)
                    .font(AppTypography.subheadline).foregroundStyle(AppColors.textSecondary).lineLimit(1)
                HStack {
                    Text(model.spotsText).foregroundStyle(model.isFull ? AppColors.warning : AppColors.success)
                    Spacer()
                    Text(model.priceText).foregroundStyle(AppColors.textPrimary)
                }
                .font(AppTypography.caption.weight(.semibold)).padding(.top, AppSpacing.xxs)
            }
            .padding(AppSpacing.md)
        }
        .background(AppColors.card)
        .clipShape(RoundedRectangle(cornerRadius: AppRadius.lg))
        .overlay(RoundedRectangle(cornerRadius: AppRadius.lg).stroke(AppColors.border))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("activity.card.\(model.id)")
    }
}

struct ActivityCardSkeleton: View {
    var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            SkeletonBlock(height: 96); SkeletonBlock(height: 18); SkeletonBlock(height: 14); SkeletonBlock(height: 14)
        }
        .padding(AppSpacing.xs).appCard()
    }
}
