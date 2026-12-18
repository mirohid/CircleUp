import SwiftUI

/// DISC-001 Discover Home (also hosts DISC-006 Trending, DISC-009 Recommendations, DISC-010 Upcoming as sections).
struct DiscoverHomeView: View {
    @Environment(AppContainer.self) private var container
    @Environment(TabRouter.self) private var router
    @State var viewModel: DiscoverHomeViewModel
    @State private var showLocation = false
    @State private var unread = 0
    private func locationViewModel() -> LocationSelectorViewModel {
        let vm = container.makeLocationSelectorViewModel()
        #if DEBUG
        let args = ProcessInfo.processInfo.arguments   // `-CULocationSheet <query>` prefills the search
        if let i = args.firstIndex(of: "-CULocationSheet"), i + 1 < args.count, !args[i + 1].hasPrefix("-") { vm.query = args[i + 1] }
        #endif
        return vm
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: AppSpacing.lg) {
                searchBar
                categoryChips
                if let e = viewModel.transientError { ErrorBanner(error: e) }
                content
            }
            .padding(AppSpacing.screenPadding).readableWidth()
        }
        .appScreenBackground()
        .refreshable { await viewModel.refresh() }
        .navigationTitle("Discover")
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button { showLocation = true } label: {
                    HStack(spacing: 4) { Image(systemName: AppIcons.location); Text(container.locationSelection.isLocating ? String(localized: "Locating…") : viewModel.place.name).lineLimit(1) }
                        .font(AppTypography.subheadline.weight(.semibold))
                }
                .accessibilityLabel("Location: \(viewModel.place.name)")
                    .accessibilityIdentifier("discover.location")
            }
            // Plain buttons in one group: system chrome (including the Duo's side rail) places these reliably.
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button { router.push(.notifications) } label: { Image(systemName: unread > 0 ? "bell.badge.fill" : "bell") }
                    .accessibilityLabel(unread > 0 ? "Notifications, \(unread) unread" : "Notifications").accessibilityIdentifier("discover.bell")
                Button { router.push(.nearbyMap(filter: ActivityFilter())) } label: { Image(systemName: "map") }
                    .accessibilityLabel("Map view").accessibilityIdentifier("discover.map")
            }
        }
        .sheet(isPresented: $showLocation) { LocationSelectorView(viewModel: locationViewModel()) }
        #if DEBUG
        .task { if ProcessInfo.processInfo.arguments.contains("-CULocationSheet") { try? await Task.sleep(for: .seconds(2)); showLocation = true } }   // dev hook for screenshots
        #endif
        .task(id: viewModel.place.id) { await viewModel.loadIfNeeded() }
        .task(id: router.path.count) { unread = await container.notifications.totalUnread() }      // refreshed when returning from the notification screens
    }

    private var searchBar: some View {
        Button { router.push(.search) } label: {
            HStack { Image(systemName: AppIcons.search); Text("Search activities, places, people"); Spacer() }
                .font(AppTypography.body).foregroundStyle(AppColors.textSecondary)
                .padding(.horizontal, AppSpacing.md).frame(minHeight: AppSpacing.inputHeight)
                .background(AppColors.card, in: RoundedRectangle(cornerRadius: AppRadius.pill))
                .overlay(RoundedRectangle(cornerRadius: AppRadius.pill).stroke(AppColors.border))
        }
        .accessibilityIdentifier("discover.search")
    }

    private var categoryChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: AppSpacing.xs) {
                Button { router.push(.weekendActivities) } label: {
                    Label("This weekend", systemImage: "sun.max").font(AppTypography.subheadline.weight(.medium))
                        .padding(.horizontal, AppSpacing.md).frame(minHeight: 44)
                        .background(AppColors.primary, in: Capsule()).foregroundStyle(AppColors.onPrimary)
                }.accessibilityIdentifier("discover.weekend")
                ForEach(ActivityCategory.allCases.filter { $0 != .other }) { c in
                    Button { router.push(.results(title: c.name, filter: ActivityFilter(categories: [c]))) } label: {
                        Label(c.name, systemImage: c.symbol).font(AppTypography.subheadline.weight(.medium))
                            .padding(.horizontal, AppSpacing.md).frame(minHeight: 44)
                            .background(AppColors.primaryLight, in: Capsule()).foregroundStyle(AppColors.primary)
                    }
                }
                Button("All") { router.push(.categories) }.font(AppTypography.subheadline.weight(.semibold)).padding(.horizontal, AppSpacing.sm)
            }
        }
    }

    @ViewBuilder private var content: some View {
        switch viewModel.state {
        case .idle, .loading:
            ForEach(0..<3, id: \.self) { _ in ActivityCardSkeleton() }
        case .failed(let e): ErrorBanner(error: e) { Task { await viewModel.refresh() } }
        case .empty:
            EmptyStateView(icon: "map", title: "Nothing nearby yet", message: "Try a bigger radius or another city.",
                           actionTitle: "Change location") { showLocation = true }
        case .loaded(let feed):
            section(String(localized: "Recommended for you"), feed.recommended, filter: ActivityFilter(sort: .relevance))
            section(String(localized: "Trending near you"), feed.trending, filter: ActivityFilter(sort: .popular))
            section(String(localized: "Coming up"), feed.upcoming, filter: ActivityFilter(sort: .soonest))
        }
    }

    @ViewBuilder private func section(_ title: String, _ items: [Activity], filter: ActivityFilter) -> some View {
        if !items.isEmpty {
            HStack {
                Text(title).font(AppTypography.title).foregroundStyle(AppColors.textPrimary)
                Spacer()
                Button("See all") { router.push(.results(title: title, filter: filter)) }
                    .font(AppTypography.subheadline.weight(.semibold))
            }
            ForEach(items) { a in
                ActivityCardLink(activity: a) { Task { await viewModel.toggleSave(a.id) } }
            }
        }
    }
}
