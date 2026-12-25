import Foundation
import Testing
@testable import CircleUp

/// Wraps the mock so tests can count calls and switch failures on and off.
actor ScriptedActivityRepository: ActivityRepository {
    let base = MockActivityRepository(latency: .zero)
    private(set) var feedRadii: [Double] = []
    private(set) var searchOffsets: [Int] = []
    private var failFeed = false, failSearch = false, failNextPage = false
    private var suggestionDelay: Duration = .zero

    func fail(feed: Bool = false, search: Bool = false, nextPage: Bool = false) { failFeed = feed; failSearch = search; failNextPage = nextPage }
    func slowSuggestions(_ d: Duration) { suggestionDelay = d }

    func discoverFeed(near place: DiscoveryPlace, radiusKm: Double) async throws -> DiscoverFeed {
        feedRadii.append(radiusKm)
        if failFeed { throw AppError.network(.offline) }
        return try await base.discoverFeed(near: place, radiusKm: radiusKm)
    }
    func search(_ f: ActivityFilter, near p: DiscoveryPlace, offset: Int, limit: Int) async throws -> Page<Activity> {
        searchOffsets.append(offset)
        if failSearch || (failNextPage && offset > 0) { throw AppError.network(.timeout) }
        return try await base.search(f, near: p, offset: offset, limit: limit)
    }
    func suggestions(for prefix: String) async throws -> [String] {
        try await Task.sleep(for: suggestionDelay)
        return try await base.suggestions(for: prefix)
    }
    func activity(id: String) async throws -> Activity { try await base.activity(id: id) }
    func setSaved(_ saved: Bool, activityID: String) async throws -> Bool { try await base.setSaved(saved, activityID: activityID) }
    func savedActivities() async throws -> [Activity] { try await base.savedActivities() }
    func categoryCounts(near place: DiscoveryPlace, radiusKm: Double) async throws -> [ActivityCategory: Int] { try await base.categoryCounts(near: place, radiusKm: radiusKm) }
}

@MainActor private struct DiscoverEnv {
    let repo = ScriptedActivityRepository()
    let prefs = AppPreferences(defaults: UserDefaults(suiteName: "discover.\(UUID())")!)
    let location = LocationSelection(places: PlaceUseCases(repository: MockPlaceRepository()))
    func home() -> DiscoverHomeViewModel { DiscoverHomeViewModel(getFeed: .init(repository: repo), setSaved: .init(repository: repo), location: location, preferences: prefs) }
    func list(_ filter: ActivityFilter = ActivityFilter(), baseline: Double = ActivityFilter.defaultDistanceKm) -> ActivityListViewModel {
        ActivityListViewModel(title: "T", filter: filter, search: .init(repository: repo), setSaved: .init(repository: repo),
                              history: .init(repository: MockSearchHistoryRepository()), location: location, baselineDistanceKm: baseline)
    }
    func place(_ id: String) -> DiscoveryPlace { MockPlaceRepository.places.first { $0.id == id }! }
}

@MainActor struct DiscoverHomeBehaviourTests {
    @Test func feedReloadsOnlyWhenPlaceOrRadiusChanges() async {
        let e = DiscoverEnv(); let vm = e.home()
        await vm.loadIfNeeded(); await vm.loadIfNeeded()
        #expect(await e.repo.feedRadii == [25])                                  // returning to the tab doesn't refetch

        var d = e.prefs.discovery; d.radiusKm = 60; e.prefs.discovery = d
        await vm.loadIfNeeded()
        #expect(await e.repo.feedRadii == [25, 60])                              // a new radius from Preferences is honoured

        await e.location.select(e.place("lon"))
        await vm.loadIfNeeded(); await vm.loadIfNeeded()
        #expect(vm.state.isEmpty)
        #expect(await e.repo.feedRadii.count == 3)                               // an empty city isn't refetched on every appearance
    }

    @Test func aFailedRefreshKeepsTheFeedAndClearsOnceItWorks() async {
        let e = DiscoverEnv(); let vm = e.home()
        await vm.loadIfNeeded()
        let before = vm.state.value?.trending.map(\.id)
        #expect(before?.isEmpty == false)
        await e.repo.fail(feed: true)
        await vm.refresh()
        #expect(vm.state.value?.trending.map(\.id) == before && vm.transientError == .network(.offline) && !vm.isRefreshing)
        await e.repo.fail()
        await vm.refresh()
        #expect(vm.transientError == nil && vm.state.value != nil)
    }

    @Test func aFailedFirstLoadShowsTheErrorAndCanRecover() async {
        let e = DiscoverEnv(); let vm = e.home()
        await e.repo.fail(feed: true)
        await vm.loadIfNeeded()
        #expect(vm.state.error == .network(.offline))
        await e.repo.fail()
        await vm.loadIfNeeded()
        #expect(vm.state.value != nil)
    }

    @Test func savingFromTheFeedUpdatesEverySectionTheActivityAppearsIn() async throws {
        let e = DiscoverEnv(); let vm = e.home()
        await vm.loadIfNeeded()
        let feed = try #require(vm.state.value)
        let target = try #require((feed.trending + feed.upcoming + feed.recommended).first)
        await vm.toggleSave(target.id)
        let after = try #require(vm.state.value)
        for a in (after.trending + after.upcoming + after.recommended) where a.id == target.id { #expect(a.isSaved == !target.isSaved) }
        await vm.toggleSave("does-not-exist")
        #expect(vm.transientError == nil)
    }
}

@MainActor struct ActivityListBehaviourTests {
    @Test func pullToRefreshKeepsResultsWhenItFails() async {
        let e = DiscoverEnv(); let vm = e.list()
        await vm.load()
        let before = vm.items.map(\.id)
        #expect(!before.isEmpty)
        await e.repo.fail(search: true)
        await vm.refresh()
        #expect(vm.items.map(\.id) == before && vm.transientError == .network(.timeout))
        await e.repo.fail()
        await vm.refresh()
        #expect(vm.items.map(\.id) == before && vm.transientError == nil)
    }

    @Test func aFreshSearchThatFailsShowsTheError() async {
        let e = DiscoverEnv(); let vm = e.list()
        await e.repo.fail(search: true)
        await vm.load()
        #expect(vm.state.error == .network(.timeout) && vm.items.isEmpty && !vm.canLoadMore)
        await vm.refresh()                                                       // nothing to keep: behaves like a normal load
        #expect(vm.state.error == .network(.timeout))
    }

    @Test func aFailedNextPageCanBeRetried() async {
        var f = ActivityFilter(); f.maxDistanceKm = 100
        let e = DiscoverEnv(); let vm = e.list(f)
        await vm.load()
        let firstPage = vm.items.count
        #expect(vm.canLoadMore)
        await e.repo.fail(nextPage: true)
        await vm.retryLoadMore()
        #expect(vm.loadMoreFailed && vm.items.count == firstPage && !vm.isLoadingMore && vm.canLoadMore)
        await e.repo.fail()
        await vm.retryLoadMore()
        #expect(!vm.loadMoreFailed && vm.items.count > firstPage && Set(vm.items.map(\.id)).count == vm.items.count)
    }

    @Test func loadMoreOnlyFiresForTheLastRow() async {
        var f = ActivityFilter(); f.maxDistanceKm = 100
        let e = DiscoverEnv(); let vm = e.list(f)
        await vm.load()
        await vm.loadMoreIfNeeded(current: vm.items[0])
        #expect(await e.repo.searchOffsets == [0])
    }

    @Test func filterBadgeAndClearUseThePreferredRadius() async {
        let e = DiscoverEnv()
        var f = ActivityFilter(query: "run"); f.maxDistanceKm = 40; f.sort = .soonest
        let vm = e.list(f, baseline: 40)
        #expect(vm.activeFilterCount == 0 && vm.filter.activeCount == 1)          // 40 km is this person's normal, not a filter
        var narrowed = vm.filter; narrowed.maxDistanceKm = 25; narrowed.categories = [.fitness]; narrowed.freeOnly = true; narrowed.dateRange = .thisWeekend
        await vm.apply(narrowed)
        #expect(vm.activeFilterCount == 4)                                        // choosing 25 km on purpose counts
        await vm.clearFilters()
        #expect(vm.activeFilterCount == 0 && vm.filter.maxDistanceKm == 40)
        #expect(vm.filter.query == "run" && vm.filter.sort == .soonest)           // what was typed and the sort order survive
        #expect(vm.filter.categories.isEmpty && !vm.filter.freeOnly && vm.filter.dateRange == .anytime)
    }

    @Test func filterDefaultsAndClearing() {
        #expect(ActivityFilter().activeCount == 0 && ActivityFilter().maxDistanceKm == ActivityFilter.defaultDistanceKm)
        let f = ActivityFilter(query: "q", categories: [.music], maxDistanceKm: 5, dateRange: .thisWeekend, freeOnly: true, sort: .popular)
        #expect(f.activeCount == 4 && f.activeCount(baselineDistanceKm: 5) == 3)
        #expect(f.cleared() == ActivityFilter(query: "q", sort: .popular))
    }
}

@MainActor struct SearchBehaviourTests {
    private func make(_ repo: ScriptedActivityRepository = ScriptedActivityRepository()) -> SearchViewModel {
        SearchViewModel(suggest: .init(repository: repo), history: .init(repository: MockSearchHistoryRepository()))
    }

    @Test func suggestionsNeedTwoCharactersAndClearWhenEmptied() async {
        let vm = make()
        vm.query = "y"; await vm.updateSuggestions(); #expect(vm.suggestions.isEmpty && vm.isTyping)
        vm.query = "yo"; await vm.updateSuggestions(); #expect(!vm.suggestions.isEmpty)
        vm.query = "   "; await vm.updateSuggestions(); #expect(vm.suggestions.isEmpty && !vm.isTyping)
    }

    @Test func answersToAnOlderQueryAreDropped() async {
        let repo = ScriptedActivityRepository(); await repo.slowSuggestions(.milliseconds(150))
        let vm = make(repo)
        vm.query = "yo"
        let stale = Task { await vm.updateSuggestions() }
        try? await Task.sleep(for: .milliseconds(320))                           // past the debounce, request in flight
        vm.query = "zzzz-no-match"
        await stale.value
        #expect(vm.suggestions.isEmpty)                                          // "yo" results never appear under the new text
    }

    @Test func recentsCanBeRemovedAndCleared() async {
        let history = SearchHistoryUseCases(repository: MockSearchHistoryRepository())
        let vm = SearchViewModel(suggest: .init(repository: ScriptedActivityRepository()), history: history)
        await vm.clearRecents()                                                  // the mock starts with sample searches
        await history.record("yoga"); await history.record("run club"); await history.record("  "); await history.record("YOGA")
        await vm.loadHistory()
        #expect(vm.recents == ["YOGA", "run club"])                              // newest first, blanks skipped, repeats merged
        await vm.removeRecent("YOGA"); #expect(vm.recents == ["run club"])
        await vm.deleteSaved("s1"); #expect(vm.saved.isEmpty && vm.error == nil)
        await vm.clearRecents(); #expect(vm.recents.isEmpty)
    }
}

@MainActor struct LocationSearchBehaviourTests {
    private final class Permission: LocationPermissionService {
        var current: PermissionStatus
        init(_ c: PermissionStatus) { current = c }
        func status() async -> PermissionStatus { current }
        func requestWhenInUse() async -> PermissionStatus { current }
    }
    private func make(_ status: PermissionStatus = .granted) -> LocationSelectorViewModel {
        LocationSelectorViewModel(places: PlaceUseCases(repository: MockPlaceRepository()), permission: Permission(status))
    }

    @Test func searchFindsCitiesAndReportsNoMatch() async {
        let vm = make()
        await vm.search()
        #expect(!vm.popular.isEmpty && !vm.isSearching)
        if case .idle = vm.results {} else { Issue.record("an empty query should show the popular list") }
        vm.query = "oak"; await vm.search()
        #expect(vm.results.value?.map(\.id) == ["oak"])
        vm.query = "atlantis"; await vm.search()
        #expect(vm.results.isEmpty)
    }

    @Test func resultsForOlderTextNeverReplaceNewerTyping() async {
        let vm = make()
        vm.query = "oak"
        let stale = Task { await vm.search() }
        try? await Task.sleep(for: .milliseconds(300))                           // past the debounce, lookup in flight
        vm.query = "new"
        await stale.value
        #expect(vm.results.value?.contains { $0.id == "oak" } != true)
        await vm.search()
        #expect(vm.results.value?.map(\.id) == ["nyc"])
    }

    @Test func currentLocationFollowsPermission() async {
        let granted = make(.granted)
        #expect(await granted.isPermissionGranted())
        #expect(await granted.useCurrentLocation()?.isCurrentLocation == true && !granted.permissionDenied && granted.error == nil)
        let restricted = make(.restricted)
        #expect(await restricted.useCurrentLocation() == nil && restricted.permissionDenied)
        let undecided = make(.notDetermined)                                     // the prompt was dismissed without an answer
        #expect(await undecided.useCurrentLocation() == nil && !undecided.permissionDenied && undecided.error != nil && !undecided.isLocating)
    }
}
