import Foundation

/// In-memory activity catalogue. Dates are relative to "now" so the mock never goes stale.
actor MockActivityRepository: ActivityRepository {
    private var activities: [Activity]
    private let latency: Duration
    private let now: @Sendable () -> Date

    init(latency: Duration = .milliseconds(500), now: @escaping @Sendable () -> Date = { Date() }) {
        self.latency = latency; self.now = now
        let base = now()
        func a(_ id: String, _ title: String, _ cat: ActivityCategory, hours: Double, _ loc: String, _ lat: Double, _ lon: Double,
               host: String, going: Int, cap: Int?, price: String? = nil, saved: Bool = false) -> Activity {
            Activity(id: id, title: title, summary: "\(title) — everyone welcome. Bring a friend or come solo and meet people.",
                     category: cat, startsAt: base.addingTimeInterval(hours * 3600), locationName: loc,
                     coordinate: Coordinate(latitude: lat, longitude: lon), hostName: host, attendeeCount: going,
                     capacity: cap, priceText: price, isSaved: saved, distanceKm: nil)
        }
        activities = [
            a("a1", "Sunrise Hike at Twin Peaks", .outdoors, hours: 20, "Twin Peaks, San Francisco", 37.7544, -122.4477, host: "Maya", going: 14, cap: 20),
            a("a2", "5K Social Run", .fitness, hours: 6, "Embarcadero, San Francisco", 37.7955, -122.3937, host: "Leo", going: 31, cap: 40),
            a("a3", "Board Game Night", .games, hours: 30, "Mission District, San Francisco", 37.7599, -122.4148, host: "Priya", going: 8, cap: 8),
            a("a4", "Open Mic & Acoustic Jam", .music, hours: 52, "The Haight, San Francisco", 37.7692, -122.4481, host: "Sam", going: 22, cap: nil, price: "$5"),
            a("a5", "Street Food Crawl", .food, hours: 75, "Chinatown, San Francisco", 37.7941, -122.4078, host: "Linh", going: 12, cap: 16, price: "$20"),
            a("a6", "Beginner Watercolour Workshop", .arts, hours: 100, "Oakland Art Studio", 37.8044, -122.2712, host: "Dana", going: 9, cap: 12, price: "$15"),
            a("a7", "Sunset Yoga in the Park", .fitness, hours: 3, "Dolores Park, San Francisco", 37.7596, -122.4269, host: "Ava", going: 27, cap: 50),
            a("a8", "Tech Founders Coffee", .learning, hours: 26, "SoMa, San Francisco", 37.7785, -122.4056, host: "Ravi", going: 18, cap: 25),
            a("a9", "Kayaking on the Bay", .outdoors, hours: 120, "Berkeley Marina", 37.8661, -122.3148, host: "Jo", going: 6, cap: 10, price: "$30"),
            a("a10", "Language Exchange Brunch", .social, hours: 48, "Hayes Valley, San Francisco", 37.7765, -122.4241, host: "Elena", going: 15, cap: 30, saved: true),
            a("a11", "Central Park Pickup Soccer", .fitness, hours: 10, "Central Park, New York", 40.7829, -73.9654, host: "Marco", going: 16, cap: 22),
            a("a12", "Brooklyn Bookshop Crawl", .learning, hours: 40, "Williamsburg, New York", 40.7081, -73.9571, host: "Zoe", going: 10, cap: 14),
            a("a13", "Rooftop Jazz Evening", .music, hours: 60, "Lower East Side, New York", 40.7150, -73.9843, host: "Ty", going: 40, cap: 60, price: "$12"),
            a("a15", "Farmers Market Walk", .social, hours: -5, "Ferry Building, San Francisco", 37.7956, -122.3935, host: "Noor", going: 11, cap: 20),
            a("a16", "Lunchtime Table Tennis", .games, hours: 0.4, "SoMa Rec Centre, San Francisco", 37.7786, -122.4059, host: "Ken", going: 7, cap: 12),
            a("a17", "Pottery Night", .arts, hours: 28, "Mission District, San Francisco", 37.7601, -122.4152, host: "Iris", going: 6, cap: 6, price: "$25"),
            a("a14", "Dog Walkers Meetup", .social, hours: 8, "Golden Gate Park, San Francisco", 37.7694, -122.4862, host: "Cam", going: 19, cap: nil),
        ]
    }

    private func withDistance(_ place: DiscoveryPlace) -> [Activity] {
        activities.map { var x = $0; x.distanceKm = GeoMath.distanceKm(place.coordinate, $0.coordinate); return x }
    }

    func discoverFeed(near place: DiscoveryPlace, radiusKm: Double) async throws -> DiscoverFeed {
        try await Task.sleep(for: latency)
        let nearby = withDistance(place).filter { ($0.distanceKm ?? .infinity) <= radiusKm && $0.startsAt > now() }
        return DiscoverFeed(
            trending: Array(nearby.sorted { $0.attendeeCount > $1.attendeeCount }.prefix(5)),
            upcoming: Array(nearby.sorted { $0.startsAt < $1.startsAt }.prefix(5)),
            recommended: Array(nearby.sorted { ($0.spotsLeft ?? 99) > ($1.spotsLeft ?? 99) }.prefix(5)))
    }

    func search(_ f: ActivityFilter, near place: DiscoveryPlace, offset: Int, limit: Int) async throws -> Page<Activity> {
        try await Task.sleep(for: latency)
        let cal = Calendar.current, current = now()
        var items = withDistance(place).filter { act in
            guard act.startsAt > current, (act.distanceKm ?? .infinity) <= f.maxDistanceKm else { return false }
            if !f.categories.isEmpty, !f.categories.contains(act.category) { return false }
            if f.freeOnly, act.priceText != nil { return false }
            if !f.query.isEmpty, ![act.title, act.locationName, act.category.name].contains(where: { $0.localizedCaseInsensitiveContains(f.query) }) { return false }
            switch f.dateRange {
            case .anytime: return true
            case .today: return cal.isDate(act.startsAt, inSameDayAs: current)
            case .thisWeek: return act.startsAt < current.addingTimeInterval(7 * 86400)
            case .thisWeekend: return cal.isDateInWeekend(act.startsAt) && act.startsAt < current.addingTimeInterval(7 * 86400)
            }
        }
        switch f.sort {
        case .relevance: items.sort { ($0.attendeeCount, $1.startsAt) > ($1.attendeeCount, $0.startsAt) }
        case .soonest: items.sort { $0.startsAt < $1.startsAt }
        case .nearest: items.sort { ($0.distanceKm ?? 0) < ($1.distanceKm ?? 0) }
        case .popular: items.sort { $0.attendeeCount > $1.attendeeCount }
        }
        let slice = Array(items.dropFirst(offset).prefix(limit))
        return Page(items: slice, nextOffset: offset + limit < items.count ? offset + limit : nil)
    }

    func suggestions(for prefix: String) async throws -> [String] {
        let words = Set(activities.flatMap { $0.title.split(separator: " ").map(String.init) } + ActivityCategory.allCases.map(\.name))
        return Array(words.filter { $0.localizedCaseInsensitiveContains(prefix) }.sorted().prefix(6))
            + activities.map(\.title).filter { $0.localizedCaseInsensitiveContains(prefix) }.prefix(4)
    }

    func insert(_ a: Activity) { activities.insert(a, at: 0) }

    func update(id: String, _ transform: (Activity) -> Activity) throws {
        guard let i = activities.firstIndex(where: { $0.id == id }) else { throw AppError.data(.notFound) }
        activities[i] = transform(activities[i])
    }

    func activity(id: String) async throws -> Activity {
        try await Task.sleep(for: latency)
        guard let a = activities.first(where: { $0.id == id }) else { throw AppError.data(.notFound) }
        return a
    }

    func setSaved(_ saved: Bool, activityID: String) async throws -> Bool {
        try await Task.sleep(for: .milliseconds(150))
        guard let i = activities.firstIndex(where: { $0.id == activityID }) else { throw AppError.data(.notFound) }
        activities[i].isSaved = saved
        return saved
    }

    func savedActivities() async throws -> [Activity] {
        try await Task.sleep(for: latency)
        return activities.filter(\.isSaved)
    }

    func categoryCounts(near place: DiscoveryPlace, radiusKm: Double) async throws -> [ActivityCategory: Int] {
        try await Task.sleep(for: latency)
        let current = now()
        var counts: [ActivityCategory: Int] = [:]
        for a in activities where a.startsAt > current && GeoMath.distanceKm(place.coordinate, a.coordinate) <= radiusKm { counts[a.category, default: 0] += 1 }
        return counts
    }

    /// Test hook: marks an activity saved again.
    func restoreSaved(_ id: String) { if let i = activities.firstIndex(where: { $0.id == id }) { activities[i].isSaved = true } }

    /// Lookup without simulated latency, for sibling mocks.
    func peek(id: String) -> Activity? { activities.first { $0.id == id } }
}

actor MockSearchHistoryRepository: SearchHistoryRepository {
    private var recents: [String] = ["Yoga", "Board games"]
    private var saved: [SavedSearch] = [SavedSearch(id: "s1", name: "Free weekend fun",
        filter: ActivityFilter(dateRange: .thisWeekend, freeOnly: true))]

    func recentSearches() -> [String] { recents }
    func addRecent(_ q: String) { recents.removeAll { $0.caseInsensitiveCompare(q) == .orderedSame }; recents.insert(q, at: 0); recents = Array(recents.prefix(10)) }
    func removeRecent(_ q: String) { recents.removeAll { $0 == q } }
    func clearRecents() { recents = [] }
    func savedSearches() -> [SavedSearch] { saved }
    func save(_ s: SavedSearch) throws { saved.insert(s, at: 0) }
    func deleteSavedSearch(id: String) throws { saved.removeAll { $0.id == id } }
}

actor MockPlaceRepository: PlaceRepository {
    static let places = [
        DiscoveryPlace(id: "sf", name: "San Francisco, CA", coordinate: Coordinate(latitude: 37.7749, longitude: -122.4194)),
        DiscoveryPlace(id: "oak", name: "Oakland, CA", coordinate: Coordinate(latitude: 37.8044, longitude: -122.2712)),
        DiscoveryPlace(id: "ber", name: "Berkeley, CA", coordinate: Coordinate(latitude: 37.8715, longitude: -122.2730)),
        DiscoveryPlace(id: "nyc", name: "New York, NY", coordinate: Coordinate(latitude: 40.7128, longitude: -74.0060)),
        DiscoveryPlace(id: "lon", name: "London, UK", coordinate: Coordinate(latitude: 51.5072, longitude: -0.1276)),
    ]
    private var current = places[0]
    private var manual = false
    func hasManualSelection() -> Bool { manual }
    func resetSelection() { current = Self.places[0]; manual = false }

    func popularPlaces() -> [DiscoveryPlace] { Self.places }
    func selectedPlace() -> DiscoveryPlace { current }
    func select(_ place: DiscoveryPlace) { current = place; manual = !place.isCurrentLocation }
    func searchPlaces(matching q: String) async throws -> [DiscoveryPlace] {
        try await Task.sleep(for: .milliseconds(200))
        return Self.places.filter { $0.name.localizedCaseInsensitiveContains(q) }
    }
    /// Mock only (tests): the app wraps this in `DevicePlaceRepository`, which uses CoreLocation.
    func currentPlace() async throws -> DiscoveryPlace {
        try await Task.sleep(for: .milliseconds(300))
        return DiscoveryPlace(id: "here", name: String(localized: "Current location"), coordinate: Self.places[0].coordinate, isCurrentLocation: true)
    }
}

