import SwiftUI

/// DISC-015 All Categories — every category with how much is on nearby, plus a favourite toggle.
struct AllCategoriesView: View {
    @Environment(TabRouter.self) private var router
    @State var viewModel: AllCategoriesViewModel
    var body: some View {
        LoadStateContent(state: viewModel.state, emptyIcon: "square.grid.2x2", emptyTitle: "No categories", emptyMessage: "", retry: { Task { await viewModel.load() } }) { rows in
            ScrollView {
                AdaptiveGrid(minimum: 320, spacing: AppSpacing.sm) {
                    ForEach(rows) { r in
                        HStack(spacing: AppSpacing.sm) {
                            Button { router.push(.results(title: r.category.name, filter: ActivityFilter(categories: [r.category]))) } label: {
                                HStack(spacing: AppSpacing.md) {
                                    Image(systemName: r.category.symbol).font(.title3).foregroundStyle(AppColors.primary).frame(width: 48, height: 48).background(AppColors.primaryLight, in: RoundedRectangle(cornerRadius: AppRadius.md)).accessibilityHidden(true)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(r.category.name).font(AppTypography.headline).foregroundStyle(AppColors.textPrimary)
                                        Text(r.count == 0 ? "Nothing nearby yet" : "\(r.count) upcoming nearby").font(AppTypography.caption).foregroundStyle(AppColors.textSecondary)
                                    }
                                    Spacer(minLength: 0)
                                }.contentShape(Rectangle())
                            }.buttonStyle(.plain).accessibilityIdentifier("allcat.\(r.category.rawValue)")
                            let fav = viewModel.favorites.contains(r.category)
                            Button { viewModel.toggleFavorite(r.category) } label: { Image(systemName: fav ? "star.fill" : "star").foregroundStyle(fav ? AppColors.warning : AppColors.textSecondary).frame(width: 44, height: 44) }
                                .accessibilityLabel(fav ? "Remove \(r.category.name) from favourites" : "Add \(r.category.name) to favourites")
                        }.appCard()
                    }
                }.padding(AppSpacing.screenPadding).readableWidth()
            }
        }
        .appScreenBackground().navigationTitle("All categories").navigationBarTitleDisplayMode(.inline).task { await viewModel.load() }
    }
}

/// DISC-016 Weekend Activities — this weekend near you, grouped by day.
struct WeekendActivitiesView: View {
    @State var viewModel: ActivityListViewModel
    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: AppSpacing.md) {
                Label("This weekend near \(viewModel.place.name)", systemImage: "sun.max").font(AppTypography.subheadline).foregroundStyle(AppColors.textSecondary)
                if let e = viewModel.transientError { ErrorBanner(error: e) }
                switch viewModel.state {
                case .idle, .loading: ForEach(0..<3, id: \.self) { _ in ActivityCardSkeleton() }
                case .failed(let e): ErrorBanner(error: e) { Task { await viewModel.load() } }
                case .empty: EmptyStateView(icon: "sun.max", title: "Quiet weekend nearby", message: "Nothing is scheduled yet. Check back, or host something yourself.")
                case .loaded(let items):
                    ForEach(DayGrouping.group(items), id: \.day) { g in
                        Text(g.day, format: .dateTime.weekday(.wide).month().day()).font(AppTypography.title).foregroundStyle(AppColors.textPrimary).padding(.top, AppSpacing.xs)
                        ForEach(g.items) { a in
                            ActivityCardLink(activity: a) { Task { await viewModel.toggleSave(a.id) } }.task { await viewModel.loadMoreIfNeeded(current: a) }
                        }
                    }
                    if viewModel.isLoadingMore { ProgressView().frame(maxWidth: .infinity) }
                }
            }.padding(AppSpacing.screenPadding).readableWidth()
        }
        .appScreenBackground().refreshable { await viewModel.load() }
        .navigationTitle("This weekend").navigationBarTitleDisplayMode(.inline)
        .task { if case .idle = viewModel.state { await viewModel.load() } }
    }
}

extension SortOption {
    var detail: LocalizedStringKey {
        switch self {
        case .relevance: "A mix of popularity and timing"
        case .soonest: "What starts first"
        case .nearest: "Closest to your chosen place"
        case .popular: "Most people going"
        }
    }
}

/// DISC-017 Sort Options (sheet).
struct SortOptionsView: View {
    @Environment(\.dismiss) private var dismiss
    let selected: SortOption
    var onSelect: (SortOption) -> Void
    var body: some View {
        NavigationStack {
            List(SortOption.allCases) { s in
                Button { onSelect(s); dismiss() } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) { Text(s.name).font(AppTypography.headline).foregroundStyle(AppColors.textPrimary); Text(s.detail).font(AppTypography.caption).foregroundStyle(AppColors.textSecondary) }
                        Spacer(); if s == selected { Image(systemName: "checkmark").foregroundStyle(AppColors.primary) }
                    }.frame(minHeight: 52)
                }.accessibilityAddTraits(s == selected ? .isSelected : []).accessibilityIdentifier("sort.\(s.rawValue)")
            }
            .navigationTitle("Sort by").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
        }
        .presentationDetents([.medium])
    }
}

/// DISC-018 Location Permission Denied.
struct LocationPermissionDeniedView: View {
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dismiss) private var dismiss
    var checkGranted: () async -> Bool = { false }
    var onGranted: () -> Void = {}
    var body: some View {
        ScrollView {
            VStack(spacing: AppSpacing.lg) {
                Image(systemName: "location.slash.fill").font(.system(size: 56)).foregroundStyle(AppColors.primary).padding(.top, AppSpacing.xl).accessibilityHidden(true)
                Text("Location is turned off").font(AppTypography.largeTitle).multilineTextAlignment(.center).foregroundStyle(AppColors.textPrimary)
                Text("CircleUp uses your approximate location to show activities near you. You can turn it on in Settings, or just pick a city instead.")
                    .font(AppTypography.body).foregroundStyle(AppColors.textSecondary).multilineTextAlignment(.center)
                VStack(alignment: .leading, spacing: AppSpacing.xs) {
                    Label("Only your approximate area is used", systemImage: "checkmark.shield")
                    Label("Your exact location is never shown to others", systemImage: "eye.slash")
                }.font(AppTypography.subheadline).foregroundStyle(AppColors.textPrimary).appCard()
                Button("Open Settings") { if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) } }.buttonStyle(.appPrimary).accessibilityIdentifier("locationDenied.settings")
                Button("Choose a city instead") { dismiss() }.buttonStyle(.appOutline).accessibilityIdentifier("locationDenied.choose")
            }.padding(AppSpacing.screenPadding).readableWidth()
        }
        .appScreenBackground().navigationTitle("Location").navigationBarTitleDisplayMode(.inline)
        .onChange(of: scenePhase) { _, p in if p == .active { Task { if await checkGranted() { onGranted(); dismiss() } } } }   // came back from Settings with access on
    }
}
