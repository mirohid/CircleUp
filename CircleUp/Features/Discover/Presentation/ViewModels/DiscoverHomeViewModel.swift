import Foundation
import Observation

@MainActor @Observable
final class DiscoverHomeViewModel {
    private(set) var state: LoadState<DiscoverFeed> = .idle
    private(set) var isRefreshing = false
    /// Non-blocking error (e.g. failed save); content stays visible.
    var transientError: AppError?

    private let getFeed: GetDiscoverFeedUseCase
    private let setSaved: SetActivitySavedUseCase
    private let location: LocationSelection
    private let preferences: AppPreferences
    private var loadedPlaceID: String?
    private var loadedRadiusKm: Double?

    init(getFeed: GetDiscoverFeedUseCase, setSaved: SetActivitySavedUseCase, location: LocationSelection, preferences: AppPreferences) {
        self.getFeed = getFeed; self.setSaved = setSaved; self.location = location; self.preferences = preferences
    }

    var place: DiscoveryPlace { location.place }

    /// Loads once, or again when the selected place or the preferred radius changed.
    func loadIfNeeded() async {
        if state.value != nil || state.isEmpty, loadedPlaceID == location.place.id, loadedRadiusKm == preferences.discovery.radiusKm { return }
        await load(showSkeleton: true)
    }

    func refresh() async { isRefreshing = true; await load(showSkeleton: false); isRefreshing = false }

    private func load(showSkeleton: Bool) async {
        if showSkeleton { state = .loading }
        let place = location.place, radius = preferences.discovery.radiusKm
        do {
            let feed = try await getFeed(near: place, radiusKm: radius)
            loadedPlaceID = place.id; loadedRadiusKm = radius
            state = feed.isEmpty ? .empty : .loaded(feed)
            transientError = nil
        } catch {
            let e = AppError.from(error)
            if e == .cancelled { return }
            // Keep stale content on refresh failure; only replace on first load.
            if showSkeleton || state.value == nil { state = .failed(e) } else { transientError = e }
        }
    }

    func toggleSave(_ id: String) async {
        guard case .loaded(let feed) = state, let current = (feed.trending + feed.upcoming + feed.recommended).first(where: { $0.id == id }) else { return }
        let target = !current.isSaved
        state = .loaded(feed.updatingSaved(id, target))
        do { _ = try await setSaved(target, activityID: id) } catch {
            if case .loaded(let f) = state { state = .loaded(f.updatingSaved(id, !target)) }
            transientError = AppError.from(error)
        }
    }
}

extension DiscoverFeed {
    func updatingSaved(_ id: String, _ saved: Bool) -> DiscoverFeed {
        func map(_ a: [Activity]) -> [Activity] { a.map { var x = $0; if x.id == id { x.isSaved = saved }; return x } }
        return DiscoverFeed(trending: map(trending), upcoming: map(upcoming), recommended: map(recommended))
    }
}
