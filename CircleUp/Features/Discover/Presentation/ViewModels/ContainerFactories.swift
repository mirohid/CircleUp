extension AppContainer {
    func makeDiscoverHomeViewModel() -> DiscoverHomeViewModel {
        DiscoverHomeViewModel(getFeed: getFeed, setSaved: setSaved, location: locationSelection, preferences: preferences)
    }
    func makeActivityListViewModel(title: String, filter: ActivityFilter) -> ActivityListViewModel {
        var f = filter
        if f.maxDistanceKm == 25 { f.maxDistanceKm = preferences.discovery.radiusKm }
        return ActivityListViewModel(title: title, filter: f, search: searchActivities, setSaved: setSaved, history: history, location: locationSelection)
    }
    func makeAllCategoriesViewModel() -> AllCategoriesViewModel { AllCategoriesViewModel(activities: activityRepository, location: locationSelection, store: preferences) }
    func makeSearchViewModel() -> SearchViewModel { SearchViewModel(suggest: suggestions, history: history) }
    func makeLocationSelectorViewModel() -> LocationSelectorViewModel { LocationSelectorViewModel(places: places, permission: locationPermission) }
    func makeDiscoveryPreferencesViewModel() -> DiscoveryPreferencesViewModel { DiscoveryPreferencesViewModel(store: preferences) }
}
