import SwiftUI

/// DISC-002 Global Search, with DISC-012 Search Suggestions inline.
struct GlobalSearchView: View {
    @Environment(TabRouter.self) private var router
    @State var viewModel: SearchViewModel
    @FocusState private var focused: Bool

    var body: some View {
        List {
            if viewModel.isTyping {
                Section("Suggestions") {
                    ForEach(viewModel.suggestions, id: \.self) { s in
                        Button { run(s) } label: { Label(s, systemImage: AppIcons.search).foregroundStyle(AppColors.textPrimary) }
                    }
                    Button { run(viewModel.query) } label: { Label("Search “\(viewModel.query)”", systemImage: "arrow.right.circle").foregroundStyle(AppColors.primary) }
                }
            } else {
                if !viewModel.recents.isEmpty {
                    Section {
                        ForEach(viewModel.recents.prefix(4), id: \.self) { q in
                            Button { run(q) } label: { Label(q, systemImage: "clock.arrow.circlepath").foregroundStyle(AppColors.textPrimary) }
                        }
                    } header: {
                        HStack { Text("Recent"); Spacer(); Button("See all") { router.push(.recentSearches) }.textCase(nil) }
                    }
                }
                if !viewModel.saved.isEmpty {
                    Section {
                        ForEach(viewModel.saved.prefix(3)) { s in
                            Button { router.push(.results(title: s.name, filter: s.filter)) } label: { Label(s.name, systemImage: "bookmark").foregroundStyle(AppColors.textPrimary) }
                        }
                    } header: {
                        HStack { Text("Saved searches"); Spacer(); Button("See all") { router.push(.savedSearches) }.textCase(nil) }
                    }
                }
                Section("Browse categories") {
                    Button { router.push(.categories) } label: { Label("All categories", systemImage: "square.grid.2x2") }
                }
            }
        }
        .scrollContentBackground(.hidden).appScreenBackground()
        .navigationTitle("Search").navigationBarTitleDisplayMode(.inline)
        .searchable(text: $viewModel.query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Activities, places, people")
        .onSubmit(of: .search) { run(viewModel.query) }
        .task { await viewModel.loadHistory() }
        .task(id: viewModel.query) { await viewModel.updateSuggestions() }
    }

    private func run(_ q: String) {
        let text = q.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        router.push(.results(title: text, filter: ActivityFilter(query: text)))
    }
}

/// DISC-011 Recent Searches.
struct RecentSearchesView: View {
    @Environment(TabRouter.self) private var router
    @State var viewModel: SearchViewModel

    var body: some View {
        List {
            ForEach(viewModel.recents, id: \.self) { q in
                Button { router.push(.results(title: q, filter: ActivityFilter(query: q))) } label: {
                    Label(q, systemImage: "clock.arrow.circlepath").foregroundStyle(AppColors.textPrimary)
                }
                .swipeActions { Button("Delete", role: .destructive) { Task { await viewModel.removeRecent(q) } } }
            }
        }
        .overlay { if viewModel.recents.isEmpty { EmptyStateView(icon: "clock", title: "No recent searches", message: "What you search for will show up here.") } }
        .scrollContentBackground(.hidden).appScreenBackground()
        .navigationTitle("Recent Searches").navigationBarTitleDisplayMode(.inline)
        .toolbar { if !viewModel.recents.isEmpty { Button("Clear all", role: .destructive) { Task { await viewModel.clearRecents() } } } }
        .task { await viewModel.loadHistory() }
    }
}

/// DISC-013 Saved Searches.
struct SavedSearchesView: View {
    @Environment(TabRouter.self) private var router
    @State var viewModel: SearchViewModel

    var body: some View {
        List {
            ForEach(viewModel.saved) { s in
                Button { router.push(.results(title: s.name, filter: s.filter)) } label: {
                    VStack(alignment: .leading) {
                        Text(s.name).foregroundStyle(AppColors.textPrimary)
                        Text(Self.summary(s.filter)).font(AppTypography.caption).foregroundStyle(AppColors.textSecondary)
                    }
                }
                .swipeActions { Button("Delete", role: .destructive) { Task { await viewModel.deleteSaved(s.id) } } }
            }
        }
        .overlay { if viewModel.saved.isEmpty { EmptyStateView(icon: "bookmark", title: "No saved searches", message: "Save a search from the results screen to reuse it later.") } }
        .scrollContentBackground(.hidden).appScreenBackground()
        .navigationTitle("Saved Searches").navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) { if let e = viewModel.error { ErrorBanner(error: e).padding() } }
        .task { await viewModel.loadHistory() }
    }

    static func summary(_ f: ActivityFilter) -> String {
        var parts: [String] = []
        if !f.query.isEmpty { parts.append("“\(f.query)”") }
        parts += f.categories.map(\.name).sorted()
        if f.dateRange != .anytime { parts.append(f.dateRange.name) }
        if f.freeOnly { parts.append(String(localized: "Free")) }
        return parts.isEmpty ? String(localized: "All activities") : parts.joined(separator: " · ")
    }
}

/// DISC-004 Category Discovery.
struct CategoriesView: View {
    @Environment(TabRouter.self) private var router
    private let columns = [GridItem(.adaptive(minimum: 150), spacing: AppSpacing.sm)]

    var body: some View {
        ScrollView {
            LazyVGrid(columns: columns, spacing: AppSpacing.sm) {
                ForEach(ActivityCategory.allCases) { c in
                    Button { router.push(.results(title: c.name, filter: ActivityFilter(categories: [c]))) } label: {
                        VStack(spacing: AppSpacing.xs) {
                            Image(systemName: c.symbol).font(.title).foregroundStyle(AppColors.primary)
                            Text(c.name).font(AppTypography.subheadline.weight(.semibold)).foregroundStyle(AppColors.textPrimary)
                        }
                        .frame(maxWidth: .infinity, minHeight: 96).appCard()
                    }
                    .accessibilityIdentifier("category.\(c.rawValue)")
                }
            }
            .padding(AppSpacing.screenPadding)
        }
        .appScreenBackground().navigationTitle("Categories").navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .topBarTrailing) { Button { router.push(.allCategories) } label: { Image(systemName: "list.bullet") }.accessibilityLabel("Show as list").accessibilityIdentifier("categories.list") } }
    }
}
