import Foundation
import Observation

/// State for the post-signup flow: profile setup → interests → permissions → completion.
@MainActor @Observable
final class OnboardingViewModel: FormViewModel {
    var displayName: String
    var username = ""
    var bio = ""
    var avatarData: Data?
    private(set) var showErrors = false
    private(set) var interests: LoadState<[Interest]> = .idle
    var selected: Set<String> = []

    private let fetchInterests: FetchInterestsUseCase
    private let saveProfile: SaveProfileUseCase
    private let saveInterests: SaveInterestsUseCase
    private let complete: CompleteOnboardingUseCase

    static let maxAvatarBytes = 10_000_000

    init(user: User, fetchInterests: FetchInterestsUseCase, saveProfile: SaveProfileUseCase,
         saveInterests: SaveInterestsUseCase, complete: CompleteOnboardingUseCase) {
        displayName = user.displayName
        self.fetchInterests = fetchInterests; self.saveProfile = saveProfile
        self.saveInterests = saveInterests; self.complete = complete
    }

    var nameError: String? { showErrors ? Validators.name(displayName) : nil }
    var usernameError: String? {
        showErrors ? ProfileRules.usernameError(ProfileRules.normalizedUsername(username)) : nil
    }
    var bioError: String? { ProfileRules.bioError(bio) }
    var canContinueInterests: Bool { selected.count >= SaveInterestsUseCase.minimum }

    /// The photo picker couldn't hand over the image (iCloud download failed, unsupported file…).
    func avatarLoadFailed() { error = .upload(.unsupportedFormat) }

    func setAvatar(_ data: Data?) {
        guard let data else { avatarData = nil; return }
        if data.count > Self.maxAvatarBytes { error = .upload(.tooLarge); return }
        error = nil; avatarData = data
    }

    func submitProfile() async -> Bool {
        showErrors = true
        guard nameError == nil, usernameError == nil, bioError == nil else { return false }
        let p = ProfileSetup(displayName: displayName, username: username, bio: bio, avatarData: avatarData)
        return await submit { try await saveProfile(p); return true } ?? false
    }

    func loadInterests() async {
        if case .loaded = interests { return }
        interests = .loading
        do {
            let list = try await fetchInterests()
            interests = list.isEmpty ? .empty : .loaded(list)
        } catch { interests = .failed(AppError.from(error)) }
    }

    func toggle(_ interest: Interest) {
        if selected.contains(interest.id) { selected.remove(interest.id) } else { selected.insert(interest.id) }
    }

    func submitInterests() async -> Bool {
        let ids = selected
        return await submit { try await saveInterests(ids); return true } ?? false
    }

    func finish() async -> User? { await submit { try await complete() } }
}

/// Drives the location and notification permission prompts (AUTH-011 / AUTH-012).
@MainActor @Observable
final class PermissionViewModel {
    private(set) var status: PermissionStatus = .notDetermined
    private(set) var isRequesting = false
    private let read: @MainActor () async -> PermissionStatus
    private let request: @MainActor () async -> PermissionStatus

    init(read: @escaping @MainActor () async -> PermissionStatus, request: @escaping @MainActor () async -> PermissionStatus) {
        self.read = read; self.request = request
    }
    func refresh() async { status = await read() }
    func requestAccess() async {
        guard !isRequesting else { return }
        isRequesting = true; defer { isRequesting = false }
        status = await request()
    }
}
