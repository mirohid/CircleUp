import Foundation
import Observation

struct CategoryCount: Identifiable, Hashable, Sendable {
    let category: ActivityCategory
    let count: Int
    var id: String { category.rawValue }
}

@MainActor @Observable
final class AllCategoriesViewModel {
    private(set) var state: LoadState<[CategoryCount]> = .idle
    var favorites: Set<ActivityCategory> { didSet { var d = store.discovery; d.favoriteCategories = favorites; store.discovery = d } }
    private let activities: ActivityRepository
    private let location: LocationSelection
    private let store: AppPreferences

    init(activities: ActivityRepository, location: LocationSelection, store: AppPreferences) {
        self.activities = activities; self.location = location; self.store = store; favorites = store.discovery.favoriteCategories
    }

    func load() async {
        state = .loading
        do {
            let counts = try await activities.categoryCounts(near: location.place, radiusKm: store.discovery.radiusKm)
            let rows = ActivityCategory.allCases.map { CategoryCount(category: $0, count: counts[$0] ?? 0) }
                .sorted { ($0.count, $1.category.name) > ($1.count, $0.category.name) }
            state = .loaded(rows)
        } catch { state = .failed(AppError.from(error)) }
    }

    func toggleFavorite(_ c: ActivityCategory) { if favorites.contains(c) { favorites.remove(c) } else { favorites.insert(c) } }
}

extension ActivityFilter {
    static var weekend: ActivityFilter { ActivityFilter(dateRange: .thisWeekend, sort: .soonest) }
}

/// Groups activities by calendar day for the weekend screen.
enum DayGrouping {
    static func group(_ items: [Activity], calendar: Calendar = .current) -> [(day: Date, items: [Activity])] {
        let groups = Dictionary(grouping: items) { calendar.startOfDay(for: $0.startsAt) }
        return groups.keys.sorted().map { ($0, (groups[$0] ?? []).sorted { $0.startsAt < $1.startsAt }) }
    }
}
