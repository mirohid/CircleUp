import Foundation
import Observation

/// App-wide selected discovery place, shared by every Discover screen.
@MainActor @Observable
final class LocationSelection {
    private(set) var place = DiscoveryPlace(id: "sf", name: "San Francisco, CA", coordinate: Coordinate(latitude: 37.7749, longitude: -122.4194))
    /// True while the device location is being looked up (the header shows "Locating…").
    private(set) var isLocating = false
    private let places: PlaceUseCases
    private let permission: LocationPermissionService?
    private var lastDetection: Date?
    init(places: PlaceUseCases, permission: LocationPermissionService? = nil) { self.places = places; self.permission = permission }

    func load() async { place = await places.selected() }
    func select(_ p: DiscoveryPlace) async { place = p; await places.select(p) }

    /// Called when the app opens or returns to the foreground. Shows the device's area automatically,
    /// asking for permission the first time. A city the person picked themselves is never replaced.
    func detectIfNeeded(now: Date = Date(), minimumInterval: TimeInterval = 600) async {
        guard let permission, !isLocating else { return }
        if lastDetection == nil { await load() }
        if await places.hasManualSelection() { return }
        if let last = lastDetection, now.timeIntervalSince(last) < minimumInterval { return }
        isLocating = true
        defer { isLocating = false }
        var status = await permission.status()
        if status == .notDetermined { status = await permission.requestWhenInUse() }
        guard status == .granted else { return }   // no access: keep the current city, the selector explains how to turn it on
        lastDetection = now
        if let found = try? await places.current() { await select(found) }
    }

    /// Sign out: forget the remembered place so the next person doesn't see it.
    func reset() async { await places.reset(); lastDetection = nil; await load() }
}
