import Foundation
import Observation

/// Composition root. The only place that knows which concrete repositories are used.
/// Swapping Mock* for Supabase-backed implementations (Phase 2) happens here and nowhere else.
@MainActor @Observable
final class AppContainer {
    let configuration: AppConfiguration
    let activityRepository: ActivityRepository
    let preferences: AppPreferences
    let session: SessionManager
    let network: NetworkMonitor
    let locationPermission: LocationPermissionService
    let notificationPermission: NotificationPermissionService

    // Use cases
    let signUp: SignUpUseCase
    let signIn: SignInUseCase
    let signInWithSocial: SignInWithSocialUseCase
    let verifyOTP: VerifyOTPUseCase
    let resendOTP: ResendOTPUseCase
    let requestPasswordReset: RequestPasswordResetUseCase
    let resetPassword: ResetPasswordUseCase
    let fetchInterests: FetchInterestsUseCase
    let saveProfile: SaveProfileUseCase
    let saveInterests: SaveInterestsUseCase
    let completeOnboarding: CompleteOnboardingUseCase
    let getFeed: GetDiscoverFeedUseCase
    let searchActivities: SearchActivitiesUseCase
    let setSaved: SetActivitySavedUseCase
    let suggestions: GetSearchSuggestionsUseCase
    let history: SearchHistoryUseCases
    let places: PlaceUseCases
    let chat: ChatUseCases
    let getCircles: GetCirclesUseCase
    let locationSelection: LocationSelection
    let activityDetail: ActivityDetailUseCases
    let createActivity: ActivityCreationUseCases
    let createCircle: CircleCreationUseCases
    let posts: PostUseCases
    let drafts: DraftUseCases
    let circleCommunity: CircleUseCases
    let people: PeopleUseCases
    let profile: ProfileUseCases
    let notifications: NotificationUseCases
    let settings: SettingsUseCases
    let appearance: AppearanceStore

    init(configuration: AppConfiguration, preferences: AppPreferences, store: SecureStore,
         locationPermission: LocationPermissionService, notificationPermission: NotificationPermissionService,
         authRepository: AuthRepository, onboardingRepository: OnboardingRepository,
         activityRepository: ActivityRepository, historyRepository: SearchHistoryRepository, placeRepository: PlaceRepository,
         chatRepository: ChatRepository, circleRepository: CircleRepository, detailRepository: ActivityDetailRepository,
         activityCreation: ActivityCreationRepository, circleCreation: CircleCreationRepository, postRepository: PostRepository,
         media: MediaUploadRepository, draftRepository: DraftRepository,
         circleDetails: CircleDetailRepository, circleFeed: CircleFeedRepository, circleAdmin: CircleAdminRepository, peopleRepository: PeopleRepository,
         profileRepository: ProfileRepository, notificationRepository: NotificationRepository, settingsRepository: SettingsRepository) {
        self.configuration = configuration
        self.activityRepository = activityRepository
        self.preferences = preferences
        self.locationPermission = locationPermission
        self.notificationPermission = notificationPermission
        network = NetworkMonitor()
        session = SessionManager(restore: RestoreSessionUseCase(repository: authRepository), signOut: SignOutUseCase(repository: authRepository))
        signUp = .init(repository: authRepository)
        signIn = .init(repository: authRepository)
        signInWithSocial = .init(repository: authRepository)
        verifyOTP = .init(repository: authRepository)
        resendOTP = .init(repository: authRepository)
        requestPasswordReset = .init(repository: authRepository)
        resetPassword = .init(repository: authRepository)
        fetchInterests = .init(repository: onboardingRepository)
        saveProfile = .init(repository: onboardingRepository)
        saveInterests = .init(repository: onboardingRepository)
        completeOnboarding = .init(repository: onboardingRepository)
        getFeed = .init(repository: activityRepository)
        searchActivities = .init(repository: activityRepository)
        setSaved = .init(repository: activityRepository)
        suggestions = .init(repository: activityRepository)
        history = .init(repository: historyRepository)
        places = .init(repository: placeRepository)
        chat = ChatUseCases(repository: chatRepository, media: media)
        getCircles = .init(repository: circleRepository)
        activityDetail = ActivityDetailUseCases(repository: detailRepository)
        createActivity = ActivityCreationUseCases(repository: activityCreation, media: media, drafts: draftRepository)
        createCircle = CircleCreationUseCases(repository: circleCreation, media: media, drafts: draftRepository)
        posts = PostUseCases(repository: postRepository, media: media)
        drafts = DraftUseCases(repository: draftRepository)
        people = PeopleUseCases(repository: peopleRepository)
        profile = ProfileUseCases(repository: profileRepository, onboarding: onboardingRepository, activities: activityRepository, details: detailRepository,
                                  circles: circleRepository, people: peopleRepository, media: media)
        notifications = NotificationUseCases(repository: notificationRepository)
        settings = SettingsUseCases(repository: settingsRepository, auth: authRepository)
        appearance = AppearanceStore(preferences: preferences)
        circleCommunity = CircleUseCases(details: circleDetails, feed: circleFeed, admin: circleAdmin)
        let draftStore = draftRepository
        let selection = LocationSelection(places: PlaceUseCases(repository: placeRepository), permission: locationPermission)
        locationSelection = selection
        session.onSignedOut = { await draftStore.clear(); await selection.reset() }   // never leave a previous user's drafts or place on device
    }

    /// Mock-backed container used until Supabase credentials are configured.
    static func live(configuration: AppConfiguration = .load()) -> AppContainer {
        let store = KeychainStore()
        #if DEBUG
        // Test/dev hook: start already signed in as the mock demo user.
        if ProcessInfo.processInfo.arguments.contains("-CUDemoSession") { try? store.set("demo@circleup.app", for: MockAuthRepository.sessionKey) }
        #endif
        // TODO(Phase 2): when `configuration.hasBackend`, build Supabase-backed repositories here.
        let auth = MockAuthRepository(store: store)
        let activities = MockActivityRepository()
        let details = MockActivityDetailRepository(activities: activities)
        let circles = MockCircleRepository()
        let people = MockPeopleRepository()
        let community = MockCircleCommunityRepository(circles: circles, activities: activities)
        return AppContainer(
            configuration: configuration, preferences: AppPreferences(), store: store,
            locationPermission: SystemLocationPermissionService(), notificationPermission: SystemNotificationPermissionService(),
            authRepository: auth, onboardingRepository: MockOnboardingRepository(auth: auth),
            activityRepository: activities, historyRepository: MockSearchHistoryRepository(),
            placeRepository: DevicePlaceRepository(base: MockPlaceRepository(), provider: CoreLocationProvider(), search: MapKitPlaceSearch()), chatRepository: MockChatRepository(people: people),
            circleRepository: circles, detailRepository: details,
            activityCreation: MockActivityCreationRepository(activities: activities, details: details), circleCreation: circles,
            postRepository: MockPostRepository(circles: circles, community: community), media: MockMediaUploadRepository(),
            draftRepository: FileDraftRepository(directory: FileDraftRepository.defaultDirectory()),
            circleDetails: community, circleFeed: community, circleAdmin: community, peopleRepository: people,
            profileRepository: MockProfileRepository(auth: auth), notificationRepository: MockNotificationRepository(), settingsRepository: MockSettingsRepository())
    }
}
