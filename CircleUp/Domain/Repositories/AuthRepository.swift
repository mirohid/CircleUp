import Foundation

protocol AuthRepository: Sendable {
    /// Creates the account; the user must then verify the emailed OTP.
    func signUp(name: String, email: String, password: String) async throws
    func signIn(email: String, password: String) async throws -> User
    func signInWithSocial(_ provider: SocialProvider) async throws -> User
    func verifyOTP(email: String, code: String, purpose: OTPPurpose) async throws -> User?
    func resendOTP(email: String, purpose: OTPPurpose) async throws
    func requestPasswordReset(email: String) async throws
    func resetPassword(email: String, code: String, newPassword: String) async throws
    func restoreSession() async throws -> User?
    func signOut() async throws
    func changePassword(current: String, new: String) async throws
    /// Revokes every session for the account (all devices).
    func signOutEverywhere() async throws
    /// Irreversible. Requires the password again.
    func deleteAccount(password: String) async throws
}

protocol OnboardingRepository: Sendable {
    func fetchInterests() async throws -> [Interest]
    func saveProfile(_ profile: ProfileSetup) async throws
    func saveInterests(_ ids: Set<String>) async throws
    func completeOnboarding() async throws -> User
}
