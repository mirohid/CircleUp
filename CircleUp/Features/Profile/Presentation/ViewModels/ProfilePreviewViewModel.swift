import Foundation
import Observation

/// What others see of the user, after applying their privacy choices.
struct PublicProfileView: Sendable {
    let profile: MyProfile
    let stats: ProfileStats
    let privacy: PrivacySettings
    var shownCity: String? { privacy.showCity && !profile.city.isEmpty ? profile.city : nil }
    var showsHistory: Bool { privacy.showActivityHistory }
    var visibilityNote: String? {
        switch privacy.profileVisibility {
        case .everyone: nil
        case .connections: String(localized: "Only your connections can see your profile.")
        case .nobody: String(localized: "Your profile is hidden. Only you can see it.")
        }
    }
}

@MainActor @Observable
final class ProfilePreviewViewModel {
    private(set) var state: LoadState<PublicProfileView> = .idle
    private(set) var interestNames: [String] = []
    private let profile: ProfileUseCases
    private let settings: SettingsUseCases
    init(profile: ProfileUseCases, settings: SettingsUseCases) { self.profile = profile; self.settings = settings }

    func load() async {
        state = .loading
        do {
            async let p = profile.profile()
            async let s = profile.stats()
            async let privacy = settings.privacy()
            async let interests = profile.allInterests()
            let (me, stats, pr, all) = try await (p, s, privacy, interests)
            interestNames = all.filter { me.interestIDs.contains($0.id) }.map(\.name)
            state = .loaded(PublicProfileView(profile: me, stats: stats, privacy: pr))
        } catch { state = .failed(AppError.from(error)) }
    }
}
