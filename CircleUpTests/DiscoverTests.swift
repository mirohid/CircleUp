import Foundation
import Testing
@testable import CircleUp

@MainActor
struct DiscoverTests {
    private func make(filter: ActivityFilter = ActivityFilter()) -> (ActivityListViewModel, LocationSelection, MockActivityRepository) {
        let repo = MockActivityRepository(latency: .zero)
        let places = PlaceUseCases(repository: MockPlaceRepository())
        let loc = LocationSelection(places: places)
        let vm = ActivityListViewModel(title: "T", filter: filter, search: .init(repository: repo), setSaved: .init(repository: repo),
                                       history: .init(repository: MockSearchHistoryRepository()), location: loc)
        return (vm, loc, repo)
    }

    @Test func searchFiltersByCategoryAndDistance() async {
        let (vm, _, _) = make(filter: ActivityFilter(categories: [.fitness]))
        await vm.load()
        #expect(!vm.items.isEmpty)
        #expect(vm.items.allSatisfy { $0.category == .fitness })
        #expect(vm.items.allSatisfy { ($0.distanceKm ?? 999) <= 25 })   // New York soccer must be excluded from SF
    }

    @Test func paginationLoadsAllPagesWithoutDuplicates() async {
        var f = ActivityFilter(); f.maxDistanceKm = 100
        let (vm, _, _) = make(filter: f)
        await vm.load()
        #expect(vm.items.count == SearchActivitiesUseCase.pageSize)
        #expect(vm.canLoadMore)
        await vm.loadMoreIfNeeded(current: vm.items.last!)
        #expect(Set(vm.items.map(\.id)).count == vm.items.count)
        #expect(!vm.canLoadMore)
    }

    @Test func emptyStateWhenNothingMatches() async {
        let (vm, _, _) = make(filter: ActivityFilter(query: "zzzzzz"))
        await vm.load()
        if case .empty = vm.state {} else { Issue.record("expected .empty, got \(vm.state)") }
    }

    @Test func changingPlaceChangesResults() async {
        let (vm, loc, _) = make()
        await vm.load(); let sf = vm.items.map(\.id)
        await loc.select(MockPlaceRepository.places.first { $0.id == "nyc" }!)
        await vm.load()
        #expect(Set(vm.items.map(\.id)).isDisjoint(with: sf))
        #expect(!vm.items.isEmpty)
    }

    @Test func toggleSaveIsOptimisticAndPersists() async {
        let (vm, _, repo) = make()
        await vm.load()
        let id = vm.items[0].id, was = vm.items[0].isSaved
        await vm.toggleSave(id)
        #expect(vm.items.first { $0.id == id }?.isSaved == !was)
        let page = try? await repo.search(ActivityFilter(), near: MockPlaceRepository.places[0], offset: 0, limit: 50)
        #expect(page?.items.first { $0.id == id }?.isSaved == !was)
    }

    @Test func toggleSaveRollsBackOnFailure() async {
        let real = MockActivityRepository(latency: .zero)
        let failing = FailingSaveRepository(base: real)
        let loc = LocationSelection(places: PlaceUseCases(repository: MockPlaceRepository()))
        let vm = ActivityListViewModel(title: "T", filter: ActivityFilter(), search: .init(repository: failing), setSaved: .init(repository: failing),
                                       history: .init(repository: MockSearchHistoryRepository()), location: loc)
        await vm.load()
        let id = vm.items[0].id, was = vm.items[0].isSaved
        await vm.toggleSave(id)
        #expect(vm.items.first { $0.id == id }?.isSaved == was)      // rolled back
        #expect(vm.transientError == .network(.offline))              // surfaced, not swallowed
    }

    @Test func overlongQueryIsRejectedByUseCase() async {
        let uc = SearchActivitiesUseCase(repository: MockActivityRepository(latency: .zero))
        await #expect(throws: AppError.self) { _ = try await uc(ActivityFilter(query: String(repeating: "a", count: 101)), near: MockPlaceRepository.places[0]) }
    }

    @Test func recentSearchesAreDedupedAndRecorded() async {
        let h = SearchHistoryUseCases(repository: MockSearchHistoryRepository())
        await h.record("yoga"); await h.record("  ")
        let r = await h.recents()
        #expect(r.first == "yoga")
        #expect(r.filter { $0.lowercased() == "yoga" }.count == 1)
    }

    @Test func unknownCategoryFallsBackToOther() {
        #expect(ActivityCategory(serverValue: "hologram-raves") == .other)
    }

    @Test func discoveryPreferencesPersist() {
        let defaults = UserDefaults(suiteName: "test.\(UUID())")!
        let store = AppPreferences(defaults: defaults)
        let vm = DiscoveryPreferencesViewModel(store: store)
        vm.preferences.radiusKm = 40; vm.toggle(.music)
        let reloaded = AppPreferences(defaults: defaults).discovery
        #expect(reloaded.radiusKm == 40)
        #expect(reloaded.favoriteCategories == [.music])
    }

    @Test func homeFeedLoadsAndEmptyWhenFarAway() async {
        let repo = MockActivityRepository(latency: .zero)
        let loc = LocationSelection(places: PlaceUseCases(repository: MockPlaceRepository()))
        let vm = DiscoverHomeViewModel(getFeed: .init(repository: repo), setSaved: .init(repository: repo), location: loc,
                                       preferences: AppPreferences(defaults: UserDefaults(suiteName: "t.\(UUID())")!))
        await vm.loadIfNeeded()
        #expect(vm.state.value?.trending.isEmpty == false)
        await loc.select(MockPlaceRepository.places.first { $0.id == "lon" }!)
        await vm.loadIfNeeded()
        if case .empty = vm.state {} else { Issue.record("expected .empty in London") }
    }

    @Test func cardModelFormatsSpotsAndFree() {
        let a = Activity(id: "x", title: "t", summary: "", category: .music, startsAt: .now, locationName: "L", coordinate: .init(latitude: 0, longitude: 0), hostName: "", attendeeCount: 8, capacity: 8, priceText: nil, isSaved: false, distanceKm: 1.5)
        let m = ActivityCardModel(a)
        #expect(m.isFull); #expect(m.spotsText == "Full"); #expect(m.priceText == "Free"); #expect(m.distanceText != nil)
    }
}

struct FailingSaveRepository: ActivityRepository {
    let base: MockActivityRepository
    func discoverFeed(near place: DiscoveryPlace, radiusKm: Double) async throws -> DiscoverFeed { try await base.discoverFeed(near: place, radiusKm: radiusKm) }
    func search(_ f: ActivityFilter, near p: DiscoveryPlace, offset: Int, limit: Int) async throws -> Page<Activity> { try await base.search(f, near: p, offset: offset, limit: limit) }
    func suggestions(for prefix: String) async throws -> [String] { [] }
    func activity(id: String) async throws -> Activity { try await base.activity(id: id) }
    func setSaved(_ saved: Bool, activityID: String) async throws -> Bool { throw AppError.network(.offline) }
    func savedActivities() async throws -> [Activity] { try await base.savedActivities() }
    func categoryCounts(near place: DiscoveryPlace, radiusKm: Double) async throws -> [ActivityCategory: Int] { try await base.categoryCounts(near: place, radiusKm: radiusKm) }
}
