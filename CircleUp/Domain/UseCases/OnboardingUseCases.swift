import Foundation

struct FetchInterestsUseCase: Sendable {
    let repository: OnboardingRepository
    func callAsFunction() async throws -> [Interest] { try await repository.fetchInterests() }
}

struct SaveProfileUseCase: Sendable {
    let repository: OnboardingRepository
    func callAsFunction(_ profile: ProfileSetup) async throws {
        if let m = Validators.name(profile.displayName) { throw AppError.validation(m) }
        let u = profile.username
        guard (3...20).contains(u.count), u.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "_" }) else {
            throw AppError.validation(String(localized: "Username must be 3–20 letters, numbers or underscores."))
        }
        try await repository.saveProfile(profile)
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
