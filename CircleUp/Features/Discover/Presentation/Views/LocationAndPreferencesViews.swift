import SwiftUI

/// DISC-007 Location Selector (sheet). The search field is always visible and focused, so typing a city is the first thing you can do.
struct LocationSelectorView: View {
    @Environment(AppContainer.self) private var container
    @Environment(\.dismiss) private var dismiss
    @State var viewModel: LocationSelectorViewModel
    @FocusState private var searchFocused: Bool

    var body: some View {
        NavigationStack {
            List {
                if let e = viewModel.error { ErrorBanner(error: e).listRowBackground(Color.clear) }
                if !viewModel.isSearching {
                    Section {
                        Button { Task { if let p = await viewModel.useCurrentLocation() { await choose(p) } } } label: {
                            HStack(spacing: AppSpacing.sm) {
                                Image(systemName: "location.fill").foregroundStyle(AppColors.primary).frame(width: 28)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Use current location").font(AppTypography.headline).foregroundStyle(AppColors.primary)
                                    Text(current.isCurrentLocation ? current.name : String(localized: "Only your approximate area is used"))
                                        .font(AppTypography.caption).foregroundStyle(AppColors.textSecondary)
                                }
                                Spacer(minLength: 0)
                                if viewModel.isLocating { ProgressView() } else if current.isCurrentLocation { Image(systemName: "checkmark").foregroundStyle(AppColors.primary) }
                            }.frame(minHeight: 44)
                        }
                        .accessibilityIdentifier("location.current")
                    }
                }
                Section(viewModel.isSearching ? "Results" : "Popular cities") {
                    switch viewModel.isSearching ? viewModel.results : .loaded(viewModel.popular) {
                    case .idle, .loading: HStack { ProgressView(); Text("Searching…").foregroundStyle(AppColors.textSecondary) }
                    case .failed(let e):
                        VStack(alignment: .leading, spacing: AppSpacing.xs) {
                            Text(e.userMessage).foregroundStyle(AppColors.error)
                            Button("Try again") { Task { await viewModel.search() } }
                        }
                    case .empty:
                        VStack(alignment: .leading, spacing: 2) {
                            Text("No places found").foregroundStyle(AppColors.textPrimary)
                            Text("Check the spelling or try a nearby city.").font(AppTypography.caption).foregroundStyle(AppColors.textSecondary)
                        }
                    case .loaded(let places):
                        ForEach(places) { p in
                            Button { Task { await choose(p) } } label: {
                                HStack(spacing: AppSpacing.sm) {
                                    Image(systemName: "mappin.circle").foregroundStyle(AppColors.textSecondary).frame(width: 28)
                                    Text(p.name).foregroundStyle(AppColors.textPrimary)
                                    Spacer(minLength: 0)
                                    if p.id == current.id { Image(systemName: "checkmark").foregroundStyle(AppColors.primary) }
                                }.frame(minHeight: 44)
                            }
                            .accessibilityIdentifier("location.result.\(p.id)")
                        }
                    }
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .safeAreaInset(edge: .top) { searchField }
            .task(id: viewModel.query) { await viewModel.search() }
            .navigationTitle("Choose location").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
            .navigationDestination(isPresented: $viewModel.permissionDenied) {
                LocationPermissionDeniedView(checkGranted: { await viewModel.isPermissionGranted() }, onGranted: { Task { if let p = await viewModel.useCurrentLocation() { await choose(p) } } })
            }
            .onAppear { searchFocused = true }
        }
    }

    private var current: DiscoveryPlace { container.locationSelection.place }

    private var searchField: some View {
        HStack(spacing: AppSpacing.xs) {
            Image(systemName: AppIcons.search).foregroundStyle(AppColors.textSecondary).accessibilityHidden(true)
            TextField("Search for your city or area", text: $viewModel.query)
                .focused($searchFocused).textInputAutocapitalization(.words).autocorrectionDisabled().submitLabel(.search)
                .accessibilityIdentifier("location.search")
            if !viewModel.query.isEmpty {
                Button { viewModel.query = ""; searchFocused = true } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(AppColors.textSecondary) }
                    .accessibilityLabel("Clear search").frame(minWidth: 44, minHeight: 44)
            }
        }
        .padding(.horizontal, AppSpacing.md).frame(minHeight: AppSpacing.inputHeight)
        .background(AppColors.card, in: RoundedRectangle(cornerRadius: AppRadius.md))
        .overlay(RoundedRectangle(cornerRadius: AppRadius.md).stroke(searchFocused ? AppColors.primary : AppColors.border))
        .padding(.horizontal, AppSpacing.screenPadding).padding(.vertical, AppSpacing.xs)
        .background(.bar)
    }

    private func choose(_ p: DiscoveryPlace) async { await container.locationSelection.select(p); dismiss() }
}

/// DISC-014 Discovery Preferences.
struct DiscoveryPreferencesView: View {
    @State var viewModel: DiscoveryPreferencesViewModel

    var body: some View {
        Form {
            Section("Search radius") {
                Slider(value: $viewModel.preferences.radiusKm, in: 1...100, step: 1) { Text("Radius") }
                Text("Show activities within \(Int(viewModel.preferences.radiusKm)) km").font(AppTypography.caption).foregroundStyle(AppColors.textSecondary)
            }
            Section("Favourite categories") {
                ForEach(ActivityCategory.allCases.filter { $0 != .other }) { c in
                    Button { viewModel.toggle(c) } label: {
                        HStack { Label(c.name, systemImage: c.symbol).foregroundStyle(AppColors.textPrimary); Spacer()
                            if viewModel.preferences.favoriteCategories.contains(c) { Image(systemName: "checkmark").foregroundStyle(AppColors.primary) } }
                    }
                }
            }
            Section { Toggle("Hide past activities", isOn: $viewModel.preferences.hidePastActivities) }
        }
        .scrollContentBackground(.hidden).appScreenBackground()
        .navigationTitle("Discovery Preferences").navigationBarTitleDisplayMode(.inline)
    }
}
