import Testing
import Foundation
import CoreLocation
@testable import CircleUp

private struct FakeProvider: DeviceLocationProvider {
    var result: Result<DiscoveryPlace, AppError>
    func currentPlace() async throws -> DiscoveryPlace { try result.get() }
}
@MainActor private final class FakePermission: LocationPermissionService {
    var current: PermissionStatus; var afterRequest: PermissionStatus; var requests = 0
    init(_ c: PermissionStatus, afterRequest: PermissionStatus = .granted) { current = c; self.afterRequest = afterRequest }
    func status() async -> PermissionStatus { current }
    func requestWhenInUse() async -> PermissionStatus { requests += 1; current = afterRequest; return current }
}

@MainActor @Suite struct LocationTests {
    let here = DiscoveryPlace(id: "here:12.93,77.62", name: "Koramangala, Bengaluru", coordinate: Coordinate(latitude: 12.93, longitude: 77.62), isCurrentLocation: true)
    func defaults() -> String { "loc-\(UUID().uuidString)" }
    func stored(_ suite: String) -> Data? { UserDefaults(suiteName: suite)!.data(forKey: "cu.selectedPlace") }
    func repo(_ r: Result<DiscoveryPlace, AppError>, _ d: String) -> DevicePlaceRepository {
        DevicePlaceRepository(base: MockPlaceRepository(), provider: FakeProvider(result: r), suiteName: d)
    }

    @Test func coordinatesAreRoundedToAboutAKilometre() {
        let c = ApproximateLocation.round(CLLocationCoordinate2D(latitude: 12.935192, longitude: 77.624481))
        #expect(c == Coordinate(latitude: 12.94, longitude: 77.62))
    }

    @Test func placeNamePrefersAreaAndCity() {
        #expect(ApproximateLocation.name(subLocality: "Koramangala", locality: "Bengaluru", administrativeArea: "KA", country: "India") == "Koramangala, Bengaluru")
        #expect(ApproximateLocation.name(subLocality: nil, locality: "Pune", administrativeArea: "MH", country: "India") == "Pune, MH")
        #expect(ApproximateLocation.name(subLocality: nil, locality: nil, administrativeArea: nil, country: nil) == nil)
    }

    @Test func searchResultsAreCityLevelNamedAndDeduplicated() {
        let found = PlaceSearchMapper.places(from: [
            PlaceCandidate(locality: "Pune", administrativeArea: "MH", country: "India", latitude: 18.52043, longitude: 73.85674),
            PlaceCandidate(locality: "Pune", administrativeArea: "MH", country: "India", latitude: 18.53, longitude: 73.86),
            PlaceCandidate(subLocality: "Baner", locality: "Pune", administrativeArea: "MH", country: "India", latitude: 18.559, longitude: 73.779),
            PlaceCandidate(administrativeArea: "MH", country: "India", latitude: 19, longitude: 75),
        ])
        #expect(found.map(\.name) == ["Pune, MH", "Baner, Pune"])
        #expect(found[0].coordinate == Coordinate(latitude: 18.52, longitude: 73.86))
        #expect(found.allSatisfy { !$0.isCurrentLocation })
    }

    @Test func repositoryUsesTheSearchProviderWhenPresent() async throws {
        struct Fixed: PlaceSearchProvider { func search(_ q: String) async throws -> [DiscoveryPlace] { [DiscoveryPlace(id: "x", name: q, coordinate: Coordinate(latitude: 1, longitude: 2))] } }
        let r = DevicePlaceRepository(base: MockPlaceRepository(), provider: FakeProvider(result: .success(here)), search: Fixed(), suiteName: defaults())
        let names = try await r.searchPlaces(matching: "Pune").map(\.name)
        #expect(names == ["Pune"])
    }

    @Test func firstOpenAsksPermissionAndShowsCurrentPlace() async {
        let permission = FakePermission(.notDetermined)
        let selection = LocationSelection(places: PlaceUseCases(repository: repo(.success(here), defaults())), permission: permission)
        await selection.detectIfNeeded()
        #expect(permission.requests == 1)
        #expect(selection.place == here)
        #expect(!selection.isLocating)
    }

    @Test func deniedPermissionKeepsTheDefaultCity() async {
        let selection = LocationSelection(places: PlaceUseCases(repository: repo(.success(here), defaults())), permission: FakePermission(.denied))
        await selection.detectIfNeeded()
        #expect(selection.place.id == "sf")
    }

    @Test func aCityPickedByHandIsNotReplaced() async {
        let d = defaults()
        let selection = LocationSelection(places: PlaceUseCases(repository: repo(.success(here), d)), permission: FakePermission(.granted))
        await selection.select(MockPlaceRepository.places[4])
        await selection.detectIfNeeded()
        #expect(selection.place.id == "lon")
    }

    @Test func choiceSurvivesRelaunchAndIsForgottenOnSignOut() async {
        let d = defaults()
        let first = LocationSelection(places: PlaceUseCases(repository: repo(.success(here), d)), permission: FakePermission(.granted))
        await first.detectIfNeeded()
        let relaunched = LocationSelection(places: PlaceUseCases(repository: repo(.failure(.unknown), d)), permission: FakePermission(.granted))
        await relaunched.detectIfNeeded()          // lookup fails: keeps the remembered place
        #expect(relaunched.place == here)
        await relaunched.reset()
        #expect(relaunched.place.id == "sf")
        #expect(stored(d) == nil)
    }

    @Test func detectionIsThrottled() async {
        let d = defaults()
        let selection = LocationSelection(places: PlaceUseCases(repository: repo(.success(here), d)), permission: FakePermission(.granted))
        let t = Date()
        await selection.detectIfNeeded(now: t)
        UserDefaults(suiteName: d)!.removeObject(forKey: "cu.selectedPlace")   // if it ran again it would re-store the place
        await selection.detectIfNeeded(now: t.addingTimeInterval(60))
        #expect(stored(d) == nil)
        await selection.detectIfNeeded(now: t.addingTimeInterval(700))
        #expect(stored(d) != nil)
    }
}
