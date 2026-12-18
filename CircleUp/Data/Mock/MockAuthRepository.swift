import Foundation

/// In-memory stand-in for the Supabase-backed repository (Phase 2). Demo account: demo@circleup.app / Password1
/// OTP code for every flow: 123456
actor MockAuthRepository: AuthRepository {
    static let sessionKey = "mock.session.email"
    private struct Account { var user: User; var password: String; var verified: Bool }
    private var accounts: [String: Account]
    private let store: SecureStore
    private let latency: Duration

    init(store: SecureStore, latency: Duration = .milliseconds(450)) {
        self.store = store; self.latency = latency
        let demo = User(id: UserID("demo-user"), email: "demo@circleup.app", displayName: "Demo User", onboardingCompleted: true)
        accounts = ["demo@circleup.app": Account(user: demo, password: "Password1", verified: true)]
    }

    func signUp(name: String, email: String, password: String) async throws {
        try await simulate()
        guard accounts[email] == nil else { throw AppError.auth(.emailTaken) }
        let user = User(id: UserID(UUID().uuidString), email: email, displayName: name, onboardingCompleted: false)
        accounts[email] = Account(user: user, password: password, verified: false)
    }

    func signIn(email: String, password: String) async throws -> User {
        try await simulate()
        guard let a = accounts[email], a.password == password else { throw AppError.auth(.invalidCredentials) }
        guard a.verified else { throw AppError.auth(.emailNotVerified) }
        try store.set(email, for: Self.sessionKey)
        return a.user
    }

    func signInWithSocial(_ provider: SocialProvider) async throws -> User {
        try await simulate()
        let email = "apple.user@circleup.app"
        let user = accounts[email]?.user ?? User(id: UserID("apple-user"), email: email, displayName: "Apple User", onboardingCompleted: false)
        accounts[email] = Account(user: user, password: UUID().uuidString, verified: true)
        try store.set(email, for: Self.sessionKey)
        return user
    }

    func verifyOTP(email: String, code: String, purpose: OTPPurpose) async throws -> User? {
        try await simulate()
        guard code == "123456" else { throw AppError.auth(.invalidOTP) }
        guard var a = accounts[email] else { throw AppError.data(.notFound) }
        switch purpose {
        case .emailVerification:
            a.verified = true; accounts[email] = a
            try store.set(email, for: Self.sessionKey)
            return a.user
        case .passwordReset: return nil
        }
    }

    func resendOTP(email: String, purpose: OTPPurpose) async throws { try await simulate() }

    func requestPasswordReset(email: String) async throws { try await simulate() } // Never reveal whether the account exists.

    func resetPassword(email: String, code: String, newPassword: String) async throws {
        try await simulate()
        guard code == "123456" else { throw AppError.auth(.invalidOTP) }
        guard var a = accounts[email] else { return }
        a.password = newPassword; accounts[email] = a
    }

    func restoreSession() async throws -> User? {
        guard let email = store.get(Self.sessionKey) else { return nil }
        return accounts[email]?.user
    }

    func signOut() async throws { store.remove(Self.sessionKey) }

    func changePassword(current: String, new: String) async throws {
        try await simulate()
        guard let email = store.get(Self.sessionKey), var a = accounts[email] else { throw AppError.auth(.sessionExpired) }
        guard a.password == current else { throw AppError.auth(.invalidCredentials) }
        a.password = new; accounts[email] = a
    }

    func signOutEverywhere() async throws { try await simulate(); store.remove(Self.sessionKey) }

    func deleteAccount(password: String) async throws {
        try await simulate()
        guard let email = store.get(Self.sessionKey), let a = accounts[email] else { throw AppError.auth(.sessionExpired) }
        guard a.password == password else { throw AppError.auth(.invalidCredentials) }
        accounts[email] = nil
        store.remove(Self.sessionKey)
    }

    func currentUser() -> User? { store.get(Self.sessionKey).flatMap { accounts[$0]?.user } }
    func updateDisplayName(_ name: String) {
        guard let email = store.get(Self.sessionKey), var a = accounts[email] else { return }
        a.user.displayName = name; accounts[email] = a
    }

    func markOnboardingComplete(email: String) -> User? {
        guard var a = accounts[email] else { return nil }
        a.user.onboardingCompleted = true; accounts[email] = a
        return a.user
    }
    func currentEmail() -> String? { store.get(Self.sessionKey) }

    private func simulate() async throws { try await Task.sleep(for: latency) }
}

actor MockOnboardingRepository: OnboardingRepository {
    private let auth: MockAuthRepository
    private let latency: Duration
    init(auth: MockAuthRepository, latency: Duration = .milliseconds(350)) { self.auth = auth; self.latency = latency }

    func fetchInterests() async throws -> [Interest] {
        try await Task.sleep(for: latency)
        return [
            ("hiking", "Hiking", "figure.hiking"), ("running", "Running", "figure.run"), ("yoga", "Yoga", "figure.yoga"),
            ("cycling", "Cycling", "bicycle"), ("music", "Live Music", "music.note"), ("food", "Food & Drink", "fork.knife"),
            ("coffee", "Coffee", "cup.and.saucer"), ("books", "Book Clubs", "book"), ("photo", "Photography", "camera"),
            ("games", "Board Games", "dice"), ("art", "Art & Craft", "paintpalette"), ("tech", "Tech Meetups", "laptopcomputer"),
            ("fitness", "Fitness", "dumbbell"), ("travel", "Travel", "airplane"), ("film", "Movies", "film"), ("pets", "Pets", "pawprint"),
        ].map { Interest(id: $0.0, name: $0.1, symbol: $0.2) }
    }
    func saveProfile(_ profile: ProfileSetup) async throws { try await Task.sleep(for: latency) }
    func saveInterests(_ ids: Set<String>) async throws { try await Task.sleep(for: latency) }
    func completeOnboarding() async throws -> User {
        try await Task.sleep(for: latency)
        guard let email = await auth.currentEmail(), let u = await auth.markOnboardingComplete(email: email) else { throw AppError.auth(.sessionExpired) }
        return u
    }
}
