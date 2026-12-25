extension AppContainer {
    func makeDiscoverHomeViewModel() -> DiscoverHomeViewModel {
        DiscoverHomeViewModel(getFeed: getFeed, setSaved: setSaved, location: locationSelection, preferences: preferences)
    }
    func makeActivityListViewModel(title: String, filter: ActivityFilter) -> ActivityListViewModel {
        // A filter that doesn't ask for a distance starts from the person's preferred radius.
        let radius = preferences.discovery.radiusKm
        var f = filter
        if f.maxDistanceKm == ActivityFilter.defaultDistanceKm { f.maxDistanceKm = radius }
        return ActivityListViewModel(title: title, filter: f, search: searchActivities, setSaved: setSaved, history: history, location: locationSelection,
                                     baselineDistanceKm: radius)
    }
    func makeAllCategoriesViewModel() -> AllCategoriesViewModel { AllCategoriesViewModel(activities: activityRepository, location: locationSelection, store: preferences) }
    func makeSearchViewModel() -> SearchViewModel { SearchViewModel(suggest: suggestions, history: history) }
    func makeLocationSelectorViewModel() -> LocationSelectorViewModel { LocationSelectorViewModel(places: places, permission: locationPermission) }
    func makeDiscoveryPreferencesViewModel() -> DiscoveryPreferencesViewModel { DiscoveryPreferencesViewModel(store: preferences) }
}
