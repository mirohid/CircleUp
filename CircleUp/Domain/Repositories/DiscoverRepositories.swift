import Foundation

protocol ActivityRepository: Sendable {
    func discoverFeed(near place: DiscoveryPlace, radiusKm: Double) async throws -> DiscoverFeed
    func search(_ filter: ActivityFilter, near place: DiscoveryPlace, offset: Int, limit: Int) async throws -> Page<Activity>
    func suggestions(for prefix: String) async throws -> [String]
    func activity(id: String) async throws -> Activity
    /// Returns the new saved state.
    func setSaved(_ saved: Bool, activityID: String) async throws -> Bool
    func savedActivities() async throws -> [Activity]
    /// Upcoming activities per category near a place (for category browsing).
    func categoryCounts(near place: DiscoveryPlace, radiusKm: Double) async throws -> [ActivityCategory: Int]
}

protocol SearchHistoryRepository: Sendable {
    func recentSearches() async -> [String]
    func addRecent(_ query: String) async
    func removeRecent(_ query: String) async
    func clearRecents() async
    func savedSearches() async -> [SavedSearch]
    func save(_ search: SavedSearch) async throws
    func deleteSavedSearch(id: String) async throws
}

protocol PlaceRepository: Sendable {
    func selectedPlace() async -> DiscoveryPlace
    func select(_ place: DiscoveryPlace) async
    func popularPlaces() async -> [DiscoveryPlace]
    func searchPlaces(matching query: String) async throws -> [DiscoveryPlace]
    /// Approximate location of the device; throws if unavailable.
    func currentPlace() async throws -> DiscoveryPlace
    /// True when the person picked a city themselves, so it must not be replaced by the device location.
    func hasManualSelection() async -> Bool
    /// Forgets the remembered place (sign out).
    func resetSelection() async
}

protocol CircleRepository: Sendable {
    func circles() async throws -> [CircleSummary]
}
