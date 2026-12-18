import CoreLocation

/// Finds the device's approximate place (area + city). Implementations must never expose precise coordinates.
protocol DeviceLocationProvider: Sendable {
    func currentPlace() async throws -> DiscoveryPlace
}

enum ApproximateLocation {
    /// Rounds to two decimals (about 1 km) so discovery never carries a precise position.
    static func round(_ c: CLLocationCoordinate2D) -> Coordinate {
        Coordinate(latitude: (c.latitude * 100).rounded() / 100, longitude: (c.longitude * 100).rounded() / 100)
    }
    /// "Area, City" when the area is known, otherwise "City, Region".
    static func name(subLocality: String?, locality: String?, administrativeArea: String?, country: String?) -> String? {
        let parts: [String?] = if let subLocality, let locality, subLocality != locality { [subLocality, locality] }
            else if let locality { [locality, administrativeArea ?? country] }
            else { [administrativeArea, country] }
        let joined = parts.compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ", ")
        return joined.isEmpty ? nil : joined
    }
}

/// CoreLocation-backed provider. Asks for a single kilometre-accuracy fix, then reverse-geocodes it.
/// The position is never logged and only the rounded coordinate leaves this type.
@MainActor
final class CoreLocationProvider: NSObject, DeviceLocationProvider, CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    private var continuation: CheckedContinuation<CLLocation, Error>?
    private var timeout: Task<Void, Never>?
    private static let unavailable = AppError.validation(String(localized: "We couldn't find your location. Try again or pick a city."))

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyKilometer
    }

    func currentPlace() async throws -> DiscoveryPlace {
        let location = try await requestFix()
        let coordinate = ApproximateLocation.round(location.coordinate)
        // Geocode the rounded position, so even the lookup doesn't carry the precise one.
        let rounded = CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude)
        let mark = try? await CLGeocoder().reverseGeocodeLocation(rounded).first
        let name = ApproximateLocation.name(subLocality: mark?.subLocality, locality: mark?.locality, administrativeArea: mark?.administrativeArea, country: mark?.country)
            ?? String(localized: "Current location")
        return DiscoveryPlace(id: "here:\(coordinate.latitude),\(coordinate.longitude)", name: name, coordinate: coordinate, isCurrentLocation: true)
    }

    private func requestFix() async throws -> CLLocation {
        switch manager.authorizationStatus {
        case .authorizedWhenInUse, .authorizedAlways: break
        default: throw AppError.business(.permissionDenied)
        }
        // A fix from the last few minutes is good enough for city-level discovery and is instant.
        if let cached = manager.location, cached.timestamp.timeIntervalSinceNow > -300 { return cached }
        if continuation != nil { throw Self.unavailable }   // one request at a time
        return try await withCheckedThrowingContinuation { cont in
            continuation = cont
            manager.requestLocation()
            timeout = Task { [weak self] in
                try? await Task.sleep(for: .seconds(15))
                if !Task.isCancelled { self?.finish(.failure(Self.unavailable)) }
            }
        }
    }

    private func finish(_ result: Result<CLLocation, Error>) {
        guard let cont = continuation else { return }
        continuation = nil; timeout?.cancel(); timeout = nil
        cont.resume(with: result)
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let last = locations.last else { return }
        Task { @MainActor in self.finish(.success(last)) }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        let denied = (error as? CLError)?.code == .denied
        Task { @MainActor in self.finish(.failure(denied ? AppError.business(.permissionDenied) : Self.unavailable)) }
    }
}
