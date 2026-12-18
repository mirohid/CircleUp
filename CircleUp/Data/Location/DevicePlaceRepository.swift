import Foundation

/// Real device location on top of another repository's city list and search.
/// Remembers the chosen place on this device (approximate coordinate only) until sign out.
actor DevicePlaceRepository: PlaceRepository {
    private struct Stored: Codable { let id: String; let name: String; let latitude: Double; let longitude: Double; let isCurrent: Bool }
    private static let key = "cu.selectedPlace"
    private let base: PlaceRepository
    private let provider: DeviceLocationProvider
    private let search: PlaceSearchProvider?
    private let defaults: UserDefaults

    /// `suiteName` selects a separate store (tests); nil uses the app's standard defaults.
    init(base: PlaceRepository, provider: DeviceLocationProvider, search: PlaceSearchProvider? = nil, suiteName: String? = nil) {
        self.base = base; self.provider = provider; self.search = search
        defaults = suiteName.flatMap { UserDefaults(suiteName: $0) } ?? .standard
    }

    private func stored() -> DiscoveryPlace? {
        guard let data = defaults.data(forKey: Self.key), let s = try? JSONDecoder().decode(Stored.self, from: data) else { return nil }
        return DiscoveryPlace(id: s.id, name: s.name, coordinate: Coordinate(latitude: s.latitude, longitude: s.longitude), isCurrentLocation: s.isCurrent)
    }

    func selectedPlace() async -> DiscoveryPlace { if let s = stored() { return s }; return await base.selectedPlace() }
    func hasManualSelection() async -> Bool { stored().map { !$0.isCurrentLocation } ?? false }
    func select(_ place: DiscoveryPlace) async {
        let s = Stored(id: place.id, name: place.name, latitude: place.coordinate.latitude, longitude: place.coordinate.longitude, isCurrent: place.isCurrentLocation)
        if let data = try? JSONEncoder().encode(s) { defaults.set(data, forKey: Self.key) }
        await base.select(place)
    }
    func resetSelection() async { defaults.removeObject(forKey: Self.key); await base.resetSelection() }
    func popularPlaces() async -> [DiscoveryPlace] { await base.popularPlaces() }
    func searchPlaces(matching query: String) async throws -> [DiscoveryPlace] {
        guard let search else { return try await base.searchPlaces(matching: query) }
        return try await search.search(query)
    }
    func currentPlace() async throws -> DiscoveryPlace { try await provider.currentPlace() }
}
