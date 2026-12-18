import Foundation
import Observation

/// Observable wrapper so changing the appearance re-renders immediately.
@MainActor @Observable
final class AppearanceStore {
    var mode: AppearanceMode { didSet { preferences.appearance = mode } }
    private let preferences: AppPreferences
    init(preferences: AppPreferences) { self.preferences = preferences; mode = preferences.appearance }
}

/// Non-sensitive local preferences (never tokens).
struct AppPreferences: @unchecked Sendable {
    private let defaults: UserDefaults
    init(defaults: UserDefaults = .standard) { self.defaults = defaults }

    var hasSeenIntro: Bool {
        get { defaults.bool(forKey: "hasSeenIntro") }
        nonmutating set { defaults.set(newValue, forKey: "hasSeenIntro") }
    }
    var appearance: AppearanceMode {
        get { AppearanceMode(rawValue: defaults.string(forKey: "appearance") ?? "") ?? .system }
        nonmutating set { defaults.set(newValue.rawValue, forKey: "appearance") }
    }

    var discovery: DiscoveryPreferences {
        get {
            var d = DiscoveryPreferences()
            let r = defaults.double(forKey: "disc.radius"); if r > 0 { d.radiusKm = r }
            d.favoriteCategories = Set((defaults.stringArray(forKey: "disc.cats") ?? []).map(ActivityCategory.init(serverValue:)))
            if defaults.object(forKey: "disc.hidePast") != nil { d.hidePastActivities = defaults.bool(forKey: "disc.hidePast") }
            return d
        }
        nonmutating set {
            defaults.set(newValue.radiusKm, forKey: "disc.radius")
            defaults.set(newValue.favoriteCategories.map(\.rawValue).sorted(), forKey: "disc.cats")
            defaults.set(newValue.hidePastActivities, forKey: "disc.hidePast")
        }
    }
}
