import Foundation

struct GetDiscoverFeedUseCase: Sendable {
    let repository: ActivityRepository
    func callAsFunction(near place: DiscoveryPlace, radiusKm: Double) async throws -> DiscoverFeed {
        try await repository.discoverFeed(near: place, radiusKm: radiusKm)
    }
}

struct SearchActivitiesUseCase: Sendable {
    static let pageSize = 8
    let repository: ActivityRepository
    func callAsFunction(_ filter: ActivityFilter, near place: DiscoveryPlace, offset: Int = 0) async throws -> Page<Activity> {
        var f = filter
        f.query = filter.query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard f.query.count <= 100 else { throw AppError.validation(String(localized: "That search is too long.")) }
        return try await repository.search(f, near: place, offset: offset, limit: Self.pageSize)
    }
}

struct SetActivitySavedUseCase: Sendable {
    let repository: ActivityRepository
    func callAsFunction(_ saved: Bool, activityID: String) async throws -> Bool { try await repository.setSaved(saved, activityID: activityID) }
}

struct GetSearchSuggestionsUseCase: Sendable {
    let repository: ActivityRepository
    func callAsFunction(prefix: String) async throws -> [String] {
        let p = prefix.trimmingCharacters(in: .whitespaces)
        return p.count < 2 ? [] : try await repository.suggestions(for: p)
    }
}

struct SearchHistoryUseCases: Sendable {
    let repository: SearchHistoryRepository
    func recents() async -> [String] { await repository.recentSearches() }
    func record(_ query: String) async {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if !q.isEmpty { await repository.addRecent(q) }
    }
    func remove(_ q: String) async { await repository.removeRecent(q) }
    func clear() async { await repository.clearRecents() }
    func saved() async -> [SavedSearch] { await repository.savedSearches() }
    func save(name: String, filter: ActivityFilter) async throws {
        let n = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !n.isEmpty else { throw AppError.validation(String(localized: "Give this search a name.")) }
        try await repository.save(SavedSearch(id: UUID().uuidString, name: n, filter: filter))
    }
    func deleteSaved(id: String) async throws { try await repository.deleteSavedSearch(id: id) }
}

struct PlaceUseCases: Sendable {
    let repository: PlaceRepository
    func selected() async -> DiscoveryPlace { await repository.selectedPlace() }
    func select(_ p: DiscoveryPlace) async { await repository.select(p) }
    func popular() async -> [DiscoveryPlace] { await repository.popularPlaces() }
    func search(_ q: String) async throws -> [DiscoveryPlace] { try await repository.searchPlaces(matching: q) }
    func current() async throws -> DiscoveryPlace { try await repository.currentPlace() }
    func hasManualSelection() async -> Bool { await repository.hasManualSelection() }
    func reset() async { await repository.resetSelection() }
}

struct GetCirclesUseCase: Sendable {
    let repository: CircleRepository
    func callAsFunction() async throws -> [CircleSummary] { try await repository.circles() }
}
