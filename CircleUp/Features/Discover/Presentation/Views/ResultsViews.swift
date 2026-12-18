import SwiftUI
import MapKit

/// DISC-003 Search Results; reused for DISC-004 category results and the See-all lists
/// (DISC-006 Trending, DISC-009 Recommendations, DISC-010 Upcoming, DISC-013 saved-search results).
struct ActivityResultsView: View {
    @Environment(AppContainer.self) private var container
    @Environment(TabRouter.self) private var router
    @State var viewModel: ActivityListViewModel
    @State private var showFilters = false
    @State private var showSort = false
    @State private var showSave = false
    @State private var saveName = ""

    var body: some View {
        ScrollView {
            LazyVStack(spacing: AppSpacing.md) {
                header
                if let e = viewModel.transientError { ErrorBanner(error: e) }
                content
            }
            .padding(AppSpacing.screenPadding).readableWidth()
        }
        .appScreenBackground()
        .refreshable { await viewModel.load() }
        .navigationTitle(viewModel.title).navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button { router.push(.nearbyMap(filter: viewModel.filter)) } label: { Image(systemName: "map") }.accessibilityLabel("Map view")
                Button { showFilters = true } label: {
                    Image(systemName: viewModel.filter.activeCount > 0 ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle")
                }
                .accessibilityLabel("Filters").accessibilityValue("\(viewModel.filter.activeCount) active")
                .accessibilityIdentifier("results.filters")
            }
        }
        .sheet(isPresented: $showFilters) {
            ActivityFiltersView(filter: viewModel.filter) { f in Task { await viewModel.apply(f) } }
        }
        .sheet(isPresented: $showSort) {
            SortOptionsView(selected: viewModel.filter.sort) { s in var f = viewModel.filter; f.sort = s; Task { await viewModel.apply(f) } }
        }
        .alert("Save this search", isPresented: $showSave) {
            TextField("Name", text: $saveName)
            Button("Save") { Task { await saveSearch() } }
            Button("Cancel", role: .cancel) {}
        }
        .task { if case .idle = viewModel.state { await viewModel.load() } }
    }

    private var header: some View {
        HStack {
            Button { showSort = true } label: { Label(viewModel.filter.sort.name, systemImage: "arrow.up.arrow.down").font(AppTypography.subheadline).frame(minHeight: 44) }
                .accessibilityIdentifier("results.sort")
            Spacer()
            Button { saveName = viewModel.filter.query; showSave = true } label: { Label("Save search", systemImage: "bookmark").font(AppTypography.subheadline) }
        }
    }

    @ViewBuilder private var content: some View {
        switch viewModel.state {
        case .idle, .loading: ForEach(0..<3, id: \.self) { _ in ActivityCardSkeleton() }
        case .failed(let e): ErrorBanner(error: e) { Task { await viewModel.load() } }
        case .empty:
            EmptyStateView(icon: AppIcons.search, title: "No activities found", message: "Try removing filters or widening the distance.",
                           actionTitle: viewModel.filter.activeCount > 0 ? "Clear filters" : nil) {
                var f = viewModel.filter; f.categories = []; f.dateRange = .anytime; f.freeOnly = false; f.maxDistanceKm = 25
                Task { await viewModel.apply(f) }
            }
        case .loaded(let items):
            ForEach(items) { a in
                ActivityCardLink(activity: a) { Task { await viewModel.toggleSave(a.id) } }
                .task { await viewModel.loadMoreIfNeeded(current: a) }
            }
            if viewModel.isLoadingMore { ProgressView().padding() }
            if viewModel.loadMoreFailed {
                Button("Couldn't load more. Tap to retry") { if let last = items.last { Task { await viewModel.loadMoreIfNeeded(current: last) } } }
                    .font(AppTypography.subheadline)
            }
        }
    }

    private func saveSearch() async {
        do { try await container.history.save(name: saveName, filter: viewModel.filter) }
        catch { viewModel.transientError = AppError.from(error) }
    }
}

/// DISC-005 Activity Filters (sheet). Edits a copy; applies only on "Show results".
struct ActivityFiltersView: View {
    @Environment(\.dismiss) private var dismiss
    @State var filter: ActivityFilter
    var onApply: (ActivityFilter) -> Void

    init(filter: ActivityFilter, onApply: @escaping (ActivityFilter) -> Void) { _filter = State(initialValue: filter); self.onApply = onApply }

    var body: some View {
        NavigationStack {
            Form {
                Section("Categories") {
                    ForEach(ActivityCategory.allCases) { c in
                        Toggle(isOn: Binding(get: { filter.categories.contains(c) }, set: { on in
                            if on { filter.categories.insert(c) } else { filter.categories.remove(c) } })) {
                            Label(c.name, systemImage: c.symbol)
                        }
                    }
                }
                Section("When") {
                    Picker("Date", selection: $filter.dateRange) { ForEach(DateRange.allCases) { Text($0.name).tag($0) } }
                }
                Section("Distance") {
                    Slider(value: $filter.maxDistanceKm, in: 1...100, step: 1) { Text("Distance") }
                    Text("Within \(Int(filter.maxDistanceKm)) km").font(AppTypography.caption).foregroundStyle(AppColors.textSecondary)
                }
                Section { Toggle("Free activities only", isOn: $filter.freeOnly) }
            }
            .navigationTitle("Filters").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Reset") { filter = ActivityFilter(query: filter.query, sort: filter.sort) } }
                ToolbarItem(placement: .confirmationAction) { Button("Show results") { onApply(filter); dismiss() }.accessibilityIdentifier("filters.apply") }
            }
        }
        .presentationDetents([.large])
    }
}

/// DISC-008 Nearby Map Discovery with map/list switching.
struct NearbyMapView: View {
    @Environment(TabRouter.self) private var router
    @State var viewModel: ActivityListViewModel
    @State private var selectedID: String?
    @State private var camera: MapCameraPosition = .automatic

    var body: some View {
        Map(position: $camera, selection: $selectedID) {
            ForEach(viewModel.items) { a in
                Marker(a.title, systemImage: a.category.symbol, coordinate: CLLocationCoordinate2D(latitude: a.coordinate.latitude, longitude: a.coordinate.longitude))
                    .tint(AppColors.primary).tag(a.id)
            }
        }
        .mapControls { MapCompass(); MapScaleView() }
        .overlay(alignment: .center) {
            if viewModel.state.isLoading { ProgressView().padding().appGlass(in: RoundedRectangle(cornerRadius: AppRadius.md)) }
            if case .failed(let e) = viewModel.state { ErrorBanner(error: e) { Task { await viewModel.load() } }.padding() }
            if case .empty = viewModel.state { EmptyStateView(icon: "map", title: "Nothing on the map", message: "No activities match here.").appGlass(in: RoundedRectangle(cornerRadius: AppRadius.lg)).padding() }
        }
        .safeAreaInset(edge: .bottom) {
            if let a = viewModel.items.first(where: { $0.id == selectedID }) {
                Button { router.push(.activity(id: a.id)) } label: {
                    ActivityCardView(model: ActivityCardModel(a)) { Task { await viewModel.toggleSave(a.id) } }
                }
                .buttonStyle(.plain).padding(AppSpacing.md)
            }
        }
        .navigationTitle("Nearby").navigationBarTitleDisplayMode(.inline)
        .toolbar { Button { router.push(.results(title: viewModel.title, filter: viewModel.filter)) } label: { Image(systemName: "list.bullet") }.accessibilityLabel("List view") }
        .task { await viewModel.load(); recenter() }
    }

    private func recenter() {
        let c = viewModel.place.coordinate
        camera = .region(MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: c.latitude, longitude: c.longitude),
                                            span: MKCoordinateSpan(latitudeDelta: 0.15, longitudeDelta: 0.15)))
    }
}
