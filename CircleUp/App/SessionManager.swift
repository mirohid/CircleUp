import Observation

/// Owns the authentication phase of the app. Drives root routing and session restoration.
@MainActor @Observable
final class SessionManager {
    enum Phase: Equatable {
        case launching
        case signedOut
        case onboarding(User)
        case signedIn(User)
    }

    private(set) var phase: Phase = .launching
    /// Set when the server rejects our session so the auth flow can explain why.
    private(set) var sessionExpired = false
    private var isExpiring = false
    /// Cleanup hook for per-user local data (drafts, caches). Runs on every sign out.
    var onSignedOut: (() async -> Void)?

    private let restore: RestoreSessionUseCase
    private let signOutUseCase: SignOutUseCase
    private let log = AppLogger(.auth)

    init(restore: RestoreSessionUseCase, signOut: SignOutUseCase) {
        self.restore = restore; self.signOutUseCase = signOut
    }

    func restoreSession() async {
        do {
            if let user = try await restore() { didAuthenticate(user) } else { phase = .signedOut }
        } catch {
            log.error(error, context: "restoreSession")
            phase = .signedOut
        }
    }

    func didAuthenticate(_ user: User) {
        sessionExpired = false
        phase = user.onboardingCompleted ? .signedIn(user) : .onboarding(user)
    }

    func signOut() async {
        do { try await signOutUseCase() } catch { log.error(error, context: "signOut") }
        await onSignedOut?()
        phase = .signedOut
    }

    /// Called when any request reports an unrecoverable auth failure.
    /// Several requests can fail at once; only the first one signs out.
    func sessionDidExpire() async {
        switch phase {
        case .signedIn, .onboarding: break
        case .launching, .signedOut: return
        }
        guard !isExpiring else { return }
        isExpiring = true; defer { isExpiring = false }
        await signOut()
        sessionExpired = true
    }

    /// Reflects an edited display name without a new sign-in.
    func updateDisplayName(_ name: String) {
        switch phase {
        case .signedIn(var u): u.displayName = name; phase = .signedIn(u)
        case .onboarding(var u): u.displayName = name; phase = .onboarding(u)
        default: break
        }
    }

    func acknowledgeSessionExpired() { sessionExpired = false }
}
