import Foundation

struct SignUpUseCase: Sendable {
    let repository: AuthRepository
    func callAsFunction(name: String, email: String, password: String) async throws {
        if let m = Validators.name(name) { throw AppError.validation(m) }
        if let m = Validators.email(email) { throw AppError.validation(m) }
        if let m = Validators.password(password) { throw AppError.validation(m) }
        try await repository.signUp(name: name.trimmingCharacters(in: .whitespaces), email: email.lowercased().trimmingCharacters(in: .whitespaces), password: password)
    }
}

struct SignInUseCase: Sendable {
    let repository: AuthRepository
    func callAsFunction(email: String, password: String) async throws -> User {
        if let m = Validators.email(email) { throw AppError.validation(m) }
        if password.isEmpty { throw AppError.validation(String(localized: "Enter your password.")) }
        return try await repository.signIn(email: email.lowercased().trimmingCharacters(in: .whitespaces), password: password)
    }
}

struct SignInWithSocialUseCase: Sendable {
    let repository: AuthRepository
    func callAsFunction(_ provider: SocialProvider) async throws -> User { try await repository.signInWithSocial(provider) }
}

struct VerifyOTPUseCase: Sendable {
    let repository: AuthRepository
    func callAsFunction(email: String, code: String, purpose: OTPPurpose) async throws -> User? {
        if let m = Validators.otp(code) { throw AppError.validation(m) }
        return try await repository.verifyOTP(email: email, code: code, purpose: purpose)
    }
}

struct ResendOTPUseCase: Sendable {
    let repository: AuthRepository
    func callAsFunction(email: String, purpose: OTPPurpose) async throws { try await repository.resendOTP(email: email, purpose: purpose) }
}

struct RequestPasswordResetUseCase: Sendable {
    let repository: AuthRepository
    func callAsFunction(email: String) async throws {
        if let m = Validators.email(email) { throw AppError.validation(m) }
        try await repository.requestPasswordReset(email: email.lowercased().trimmingCharacters(in: .whitespaces))
    }
}

struct ResetPasswordUseCase: Sendable {
    let repository: AuthRepository
    func callAsFunction(email: String, code: String, newPassword: String) async throws {
        if let m = Validators.otp(code) { throw AppError.validation(m) }
        if let m = Validators.password(newPassword) { throw AppError.validation(m) }
        try await repository.resetPassword(email: email, code: code, newPassword: newPassword)
    }
}

struct RestoreSessionUseCase: Sendable {
    let repository: AuthRepository
    func callAsFunction() async throws -> User? { try await repository.restoreSession() }
}

struct SignOutUseCase: Sendable {
    let repository: AuthRepository
    func callAsFunction() async throws { try await repository.signOut() }
}
