import Foundation
import Observation

@MainActor @Observable
final class SearchViewModel {
    var query = ""
    private(set) var suggestions: [String] = []
    private(set) var recents: [String] = []
    private(set) var saved: [SavedSearch] = []
    var error: AppError?

    private let suggest: GetSearchSuggestionsUseCase
    private let history: SearchHistoryUseCases

    init(suggest: GetSearchSuggestionsUseCase, history: SearchHistoryUseCases) { self.suggest = suggest; self.history = history }

    var isTyping: Bool { !query.trimmingCharacters(in: .whitespaces).isEmpty }

    func loadHistory() async { recents = await history.recents(); saved = await history.saved() }

    /// Debounced suggestions; cancelled automatically by `.task(id: query)`.
    func updateSuggestions() async {
        guard isTyping else { suggestions = []; return }
        let asked = query
        try? await Task.sleep(for: .milliseconds(250))
        if Task.isCancelled { return }
        let found = (try? await suggest(prefix: asked)) ?? []
        // The person may have typed more while this was in flight; never show answers to an older question.
        guard !Task.isCancelled, asked == query else { return }
        suggestions = found
    }

    func removeRecent(_ q: String) async { await history.remove(q); await loadHistory() }
    func clearRecents() async { await history.clear(); await loadHistory() }
    func deleteSaved(_ id: String) async {
        do { try await history.deleteSaved(id: id); await loadHistory() } catch { self.error = AppError.from(error) }
    }
}

@MainActor @Observable
final class LocationSelectorViewModel {
    var query = ""
    private(set) var results: LoadState<[DiscoveryPlace]> = .idle
    private(set) var popular: [DiscoveryPlace] = []
    private(set) var isLocating = false
    /// True once the system says location is off (denied or restricted) — shows the explanation screen.
    var permissionDenied = false
    var error: AppError?
    private let places: PlaceUseCases
    private let permission: LocationPermissionService

    init(places: PlaceUseCases, permission: LocationPermissionService) { self.places = places; self.permission = permission }

    var isSearching: Bool { !query.trimmingCharacters(in: .whitespaces).isEmpty }

    func search() async {
        if popular.isEmpty { popular = await places.popular() }
        let q = query.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { results = .idle; return }
        results = .loading
        try? await Task.sleep(for: .milliseconds(250))
        if Task.isCancelled { return }
        do {
            let r = try await places.search(q)
            guard !Task.isCancelled, q == query.trimmingCharacters(in: .whitespaces) else { return }      // superseded by newer typing
            results = r.isEmpty ? .empty : .loaded(r)
        } catch {
            let e = AppError.from(error)
            if e != .cancelled, !Task.isCancelled, q == query.trimmingCharacters(in: .whitespaces) { results = .failed(e) }
        }
    }

    func isPermissionGranted() async -> Bool { await permission.status() == .granted }

    func useCurrentLocation() async -> DiscoveryPlace? {
        guard !isLocating else { return nil }
        isLocating = true; error = nil
        defer { isLocating = false }
        var status = await permission.status()
        if status == .notDetermined { status = await permission.requestWhenInUse() }
        guard status == .granted else {
            if status == .denied || status == .restricted { permissionDenied = true }
            else { error = .validation(String(localized: "Location access is off. Enable it in Settings or pick a city below.")) }
            return nil
        }
        do { return try await places.current() } catch { self.error = AppError.from(error); return nil }
    }
}

@MainActor @Observable
final class DiscoveryPreferencesViewModel {
    var preferences: DiscoveryPreferences { didSet { store.discovery = preferences } }
    private let store: AppPreferences
    init(store: AppPreferences) { self.store = store; preferences = store.discovery }
    func toggle(_ c: ActivityCategory) {
        if preferences.favoriteCategories.contains(c) { preferences.favoriteCategories.remove(c) } else { preferences.favoriteCategories.insert(c) }
    }
}
