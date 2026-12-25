import Foundation
import Observation

/// Paginated, filterable activity list. Backs search results, categories, trending, upcoming, recommendations and the map.
@MainActor @Observable
final class ActivityListViewModel {
    private(set) var state: LoadState<[Activity]> = .idle
    private(set) var isLoadingMore = false
    private(set) var loadMoreFailed = false
    var filter: ActivityFilter
    var transientError: AppError?
    let title: String

    private var nextOffset: Int?
    private var generation = 0
    private let search: SearchActivitiesUseCase
    private let setSaved: SetActivitySavedUseCase
    private let history: SearchHistoryUseCases
    private let location: LocationSelection
    /// The distance that counts as "no distance filter" (the person's preferred radius).
    let baselineDistanceKm: Double

    init(title: String, filter: ActivityFilter, search: SearchActivitiesUseCase, setSaved: SetActivitySavedUseCase,
         history: SearchHistoryUseCases, location: LocationSelection, baselineDistanceKm: Double = ActivityFilter.defaultDistanceKm) {
        self.title = title; self.filter = filter; self.search = search; self.setSaved = setSaved
        self.history = history; self.location = location; self.baselineDistanceKm = baselineDistanceKm
    }

    var activeFilterCount: Int { filter.activeCount(baselineDistanceKm: baselineDistanceKm) }
    func clearFilters() async { await apply(filter.cleared(distanceKm: baselineDistanceKm)) }

    var place: DiscoveryPlace { location.place }
    var canLoadMore: Bool { nextOffset != nil }
    var items: [Activity] { state.value ?? [] }

    /// Pull-to-refresh: keeps the current results on screen (and on failure) instead of flashing skeletons.
    func refresh() async { await load(keepingContent: true) }

    func retryLoadMore() async { if let last = items.last { await loadMoreIfNeeded(current: last) } }

    func load(keepingContent: Bool = false) async {
        generation += 1
        let gen = generation
        let keep = keepingContent && state.value != nil
        if !keep { state = .loading }
        loadMoreFailed = false
        do {
            let page = try await search(filter, near: location.place)
            guard gen == generation else { return }     // a newer query superseded this one
            nextOffset = page.nextOffset
            state = page.items.isEmpty ? .empty : .loaded(page.items)
            transientError = nil
            if !filter.query.isEmpty { await history.record(filter.query) }
        } catch {
            guard gen == generation else { return }
            let e = AppError.from(error)
            if e == .cancelled { return }
            if keep { transientError = e } else { nextOffset = nil; state = .failed(e) }
        }
    }

    func apply(_ newFilter: ActivityFilter) async { filter = newFilter; await load() }

    func loadMoreIfNeeded(current: Activity) async {
        guard let offset = nextOffset, !isLoadingMore, current.id == items.last?.id else { return }
        isLoadingMore = true; loadMoreFailed = false
        defer { isLoadingMore = false }
        let gen = generation
        do {
            let page = try await search(filter, near: location.place, offset: offset)
            guard gen == generation else { return }
            nextOffset = page.nextOffset
            state = .loaded(items + page.items)
        } catch { if gen == generation { loadMoreFailed = true } }
    }

    func toggleSave(_ id: String) async {
        guard let current = items.first(where: { $0.id == id }) else { return }
        let target = !current.isSaved
        replace(id, saved: target)
        do { _ = try await setSaved(target, activityID: id) } catch {
            replace(id, saved: !target); transientError = AppError.from(error)
        }
    }
    private func replace(_ id: String, saved: Bool) {
        state = .loaded(items.map { var x = $0; if x.id == id { x.isSaved = saved }; return x })
    }
}
