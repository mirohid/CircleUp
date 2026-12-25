import Foundation

enum ActivityCategory: String, CaseIterable, Identifiable, Hashable, Sendable {
    case outdoors, fitness, food, music, social, learning, arts, games, other
    var id: String { rawValue }

    /// Unknown server values must never crash the app.
    init(serverValue: String) { self = ActivityCategory(rawValue: serverValue) ?? .other }

    var name: String {
        switch self {
        case .outdoors: String(localized: "Outdoors")
        case .fitness: String(localized: "Fitness")
        case .food: String(localized: "Food & Drink")
        case .music: String(localized: "Music")
        case .social: String(localized: "Social")
        case .learning: String(localized: "Learning")
        case .arts: String(localized: "Arts & Craft")
        case .games: String(localized: "Games")
        case .other: String(localized: "Other")
        }
    }
    var symbol: String {
        switch self {
        case .outdoors: "figure.hiking"
        case .fitness: "figure.run"
        case .food: "fork.knife"
        case .music: "music.note"
        case .social: "person.2"
        case .learning: "book"
        case .arts: "paintpalette"
        case .games: "dice"
        case .other: "sparkles"
        }
    }
}

struct Coordinate: Hashable, Sendable { let latitude: Double; let longitude: Double }

/// A place used for discovery. Public discovery only ever uses approximate coordinates.
struct DiscoveryPlace: Hashable, Identifiable, Sendable {
    let id: String
    let name: String
    let coordinate: Coordinate
    var isCurrentLocation = false
}

struct Activity: Identifiable, Hashable, Sendable {
    let id: String
    let title: String
    let summary: String
    let category: ActivityCategory
    let startsAt: Date
    let locationName: String
    /// Approximate (rounded) coordinate; exact address is only shared with participants.
    let coordinate: Coordinate
    let hostName: String
    let attendeeCount: Int
    let capacity: Int?
    let priceText: String?
    var isSaved: Bool
    /// Filled in by the repository relative to the chosen place.
    var distanceKm: Double?

    var isFull: Bool { capacity.map { attendeeCount >= $0 } ?? false }
    var spotsLeft: Int? { capacity.map { max(0, $0 - attendeeCount) } }
}

enum DateRange: String, CaseIterable, Identifiable, Hashable, Sendable {
    case anytime, today, thisWeek, thisWeekend
    var id: String { rawValue }
    var name: String {
        switch self {
        case .anytime: String(localized: "Anytime")
        case .today: String(localized: "Today")
        case .thisWeek: String(localized: "This week")
        case .thisWeekend: String(localized: "This weekend")
        }
    }
}

enum SortOption: String, CaseIterable, Identifiable, Hashable, Sendable {
    case relevance, soonest, nearest, popular
    var id: String { rawValue }
    var name: String {
        switch self {
        case .relevance: String(localized: "Best match")
        case .soonest: String(localized: "Soonest")
        case .nearest: String(localized: "Nearest")
        case .popular: String(localized: "Most popular")
        }
    }
}

struct ActivityFilter: Hashable, Sendable {
    var query = ""
    var categories: Set<ActivityCategory> = []
    var maxDistanceKm: Double = ActivityFilter.defaultDistanceKm
    var dateRange: DateRange = .anytime
    var freeOnly = false
    var sort: SortOption = .relevance

    /// Number of non-default refinements (for the filter badge). Query and sort are not counted.
    var activeCount: Int { activeCount(baselineDistanceKm: Self.defaultDistanceKm) }

    static let defaultDistanceKm: Double = 25

    /// Same count, measured against the person's own preferred radius rather than the app default.
    func activeCount(baselineDistanceKm: Double) -> Int {
        (categories.isEmpty ? 0 : 1) + (maxDistanceKm != baselineDistanceKm ? 1 : 0) + (dateRange != .anytime ? 1 : 0) + (freeOnly ? 1 : 0)
    }

    /// Drops every refinement but keeps what the person typed and how they sorted.
    func cleared(distanceKm: Double = ActivityFilter.defaultDistanceKm) -> ActivityFilter {
        ActivityFilter(query: query, maxDistanceKm: distanceKm, sort: sort)
    }
}

struct Page<Element: Sendable>: Sendable {
    let items: [Element]
    /// `nil` when there are no more pages.
    let nextOffset: Int?
}

struct DiscoverFeed: Sendable {
    let trending: [Activity]
    let upcoming: [Activity]
    let recommended: [Activity]
    var isEmpty: Bool { trending.isEmpty && upcoming.isEmpty && recommended.isEmpty }
}

struct SavedSearch: Identifiable, Hashable, Sendable {
    let id: String
    let name: String
    let filter: ActivityFilter
}

struct DiscoveryPreferences: Equatable, Sendable {
    var radiusKm: Double = 25
    var favoriteCategories: Set<ActivityCategory> = []
    var hidePastActivities = true
}

enum GeoMath {
    static func distanceKm(_ a: Coordinate, _ b: Coordinate) -> Double {
        let r = 6371.0, toRad = Double.pi / 180
        let dLat = (b.latitude - a.latitude) * toRad, dLon = (b.longitude - a.longitude) * toRad
        let h = sin(dLat / 2) * sin(dLat / 2) + cos(a.latitude * toRad) * cos(b.latitude * toRad) * sin(dLon / 2) * sin(dLon / 2)
        return 2 * r * asin(min(1, sqrt(h)))
    }
}
