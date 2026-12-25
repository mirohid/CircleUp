import Foundation

struct FetchInterestsUseCase: Sendable {
    let repository: OnboardingRepository
    func callAsFunction() async throws -> [Interest] { try await repository.fetchInterests() }
}

struct SaveProfileUseCase: Sendable {
    let repository: OnboardingRepository
    func callAsFunction(_ profile: ProfileSetup) async throws {
        var p = profile
        p.displayName = p.displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        p.username = ProfileRules.normalizedUsername(p.username)
        p.bio = p.bio.trimmingCharacters(in: .whitespacesAndNewlines)
        if let m = Validators.name(p.displayName) ?? ProfileRules.usernameError(p.username) ?? ProfileRules.bioError(p.bio) { throw AppError.validation(m) }
        try await repository.saveProfile(p)
    }
}

struct SaveInterestsUseCase: Sendable {
    static let minimum = 3
    let repository: OnboardingRepository
    func callAsFunction(_ ids: Set<String>) async throws {
        guard ids.count >= Self.minimum else {
            throw AppError.validation(String(localized: "Pick at least \(Self.minimum) interests."))
        }
        try await repository.saveInterests(ids)
    }
}

struct CompleteOnboardingUseCase: Sendable {
    let repository: OnboardingRepository
    func callAsFunction() async throws -> User { try await repository.completeOnboarding() }
}
