import Foundation
import Testing
@testable import CircleUp

@MainActor private struct AuthEnv {
    let store = InMemorySecureStore()
    let repo: MockAuthRepository
    init() { repo = MockAuthRepository(store: store, latency: .zero) }
    var onboarding: MockOnboardingRepository { MockOnboardingRepository(auth: repo, latency: .zero) }
    func session() -> SessionManager { SessionManager(restore: .init(repository: repo), signOut: .init(repository: repo)) }
    func otp(_ email: String, _ purpose: OTPPurpose) -> OTPViewModel { OTPViewModel(email: email, purpose: purpose, verify: .init(repository: repo), resend: .init(repository: repo)) }
    func onboardingVM(_ user: User) -> OnboardingViewModel {
        let o = onboarding
        return OnboardingViewModel(user: user, fetchInterests: .init(repository: o), saveProfile: .init(repository: o), saveInterests: .init(repository: o), complete: .init(repository: o))
    }
    /// Signs up and verifies, leaving a signed-in account that still needs onboarding.
    func newAccount(_ email: String = "sam@x.com") async throws -> User {
        try await repo.signUp(name: "Sam", email: email, password: "Password1")
        return try #require(try await repo.verifyOTP(email: email, code: "123456", purpose: .emailVerification))
    }
}

@MainActor struct SignUpAndRecoveryTests {
    @Test func signUpShowsErrorsOnlyAfterTheFirstAttempt() async {
        let e = AuthEnv(); let vm = SignUpViewModel(signUp: .init(repository: e.repo))
        #expect(vm.nameError == nil && vm.emailError == nil && vm.passwordError == nil && !vm.isValid)
        #expect(await vm.submit() == nil)
        #expect(vm.nameError != nil && vm.emailError != nil && vm.passwordError != nil && vm.error == nil)
        vm.name = "Sam"; vm.email = "sam@x.com"; vm.password = "short"
        #expect(vm.nameError == nil && vm.emailError == nil && vm.passwordError != nil && !vm.isValid)
    }

    @Test func signUpSendsANormalisedEmailToTheCodeStep() async throws {
        let e = AuthEnv(); let vm = SignUpViewModel(signUp: .init(repository: e.repo))
        vm.name = " Sam "; vm.email = "  Sam@X.com \n"; vm.password = "Password1"
        #expect(await vm.submit() == "sam@x.com")
        // The account exists under exactly that address, so the code step can find it.
        let user = try await e.repo.verifyOTP(email: "sam@x.com", code: "123456", purpose: .emailVerification)
        #expect(user?.email == "sam@x.com" && user?.displayName == "Sam")
    }

    @Test func signUpWithATakenEmailKeepsTheForm() async {
        let e = AuthEnv(); let vm = SignUpViewModel(signUp: .init(repository: e.repo))
        vm.name = "Demo"; vm.email = "DEMO@circleup.app"; vm.password = "Password1"
        #expect(await vm.submit() == nil)
        #expect(vm.error == .auth(.emailTaken) && vm.email == "DEMO@circleup.app" && vm.password == "Password1" && !vm.isSubmitting)
    }

    @Test func loginAcceptsMixedCaseAndStraySpaces() async {
        let e = AuthEnv(); let vm = LoginViewModel(signIn: .init(repository: e.repo), signInSocial: .init(repository: e.repo))
        vm.email = " Demo@CircleUp.app\n"; vm.password = "Password1"
        #expect(await vm.submit()?.email == "demo@circleup.app")
        vm.password = ""
        #expect(await vm.submit() == nil && vm.passwordError != nil)
    }

    @Test func unverifiedAccountsAreSentToVerification() async throws {
        let e = AuthEnv()
        try await e.repo.signUp(name: "Sam", email: "sam@x.com", password: "Password1")
        let vm = LoginViewModel(signIn: .init(repository: e.repo), signInSocial: .init(repository: e.repo))
        vm.email = "sam@x.com"; vm.password = "Password1"
        #expect(await vm.submit() == nil && vm.error == .auth(.emailNotVerified))
    }

    @Test func appleSignInCreatesAnAccountThatStillNeedsOnboarding() async throws {
        let e = AuthEnv(); let vm = LoginViewModel(signIn: .init(repository: e.repo), signInSocial: .init(repository: e.repo))
        let user = try #require(await vm.signInWithApple())
        #expect(!user.onboardingCompleted)
        #expect(try await e.repo.restoreSession() == user)
    }

    @Test func forgotPasswordValidatesThenNormalises() async {
        let e = AuthEnv(); let vm = ForgotPasswordViewModel(request: .init(repository: e.repo))
        vm.email = "nope"
        #expect(await vm.submit() == nil && vm.emailError != nil)
        vm.email = " Nobody@Nowhere.com "
        #expect(await vm.submit() == "nobody@nowhere.com")             // never reveals whether the account exists
        #expect(vm.error == nil)
    }

    @Test func resetPasswordNeedsMatchingStrongPasswords() async throws {
        let e = AuthEnv()
        let vm = ResetPasswordViewModel(email: "demo@circleup.app", code: "123456", reset: .init(repository: e.repo))
        #expect(vm.passwordError == nil && vm.confirmError == nil)
        vm.password = "weak"; vm.confirm = "weak"
        #expect(await vm.submit() == false && vm.passwordError != nil)
        vm.password = "NewPassword2"; vm.confirm = "NewPassword3"
        #expect(await vm.submit() == false && vm.confirmError != nil && vm.passwordError == nil)
        vm.confirm = "NewPassword2"
        #expect(await vm.submit())
        await #expect(throws: AppError.auth(.invalidCredentials)) { _ = try await e.repo.signIn(email: "demo@circleup.app", password: "Password1") }
        #expect(try await e.repo.signIn(email: "demo@circleup.app", password: "NewPassword2").email == "demo@circleup.app")
    }

    @Test func resetWithAStaleCodeFails() async {
        let e = AuthEnv()
        let vm = ResetPasswordViewModel(email: "demo@circleup.app", code: "000000", reset: .init(repository: e.repo))
        vm.password = "NewPassword2"; vm.confirm = "NewPassword2"
        #expect(await vm.submit() == false && vm.error == .auth(.invalidOTP))
    }
}

@MainActor struct OTPViewModelTests {
    @Test func codeKeepsDigitsOnlyAndStopsAtSix() {
        let vm = AuthEnv().otp("demo@circleup.app", .passwordReset)
        vm.code = "12 3a4"; #expect(vm.code == "1234" && !vm.canSubmit)
        vm.code = "1234567890"; #expect(vm.code == "123456" && vm.canSubmit)
        vm.code = ""; #expect(vm.code.isEmpty && !vm.canSubmit)
        #expect(OTPViewModel.codeLength == 6)
    }

    @Test func aWrongCodeIsRejectedAndTheRightOneSignsIn() async throws {
        let e = AuthEnv()
        try await e.repo.signUp(name: "Sam", email: "sam@x.com", password: "Password1")
        let vm = e.otp("sam@x.com", .emailVerification)
        vm.code = "000000"
        #expect(await vm.submit() == nil && vm.error == .auth(.invalidOTP) && vm.code == "000000")
        vm.code = "123456"
        guard case .verified(let user)? = await vm.submit() else { Issue.record("expected a verified user"); return }
        #expect(user.email == "sam@x.com" && !user.onboardingCompleted && vm.error == nil)
        #expect(try await e.repo.restoreSession() == user)             // verified accounts are signed in
    }

    @Test func passwordResetCodesAreHandedOnWithoutSigningIn() async throws {
        let e = AuthEnv(); let vm = e.otp("demo@circleup.app", .passwordReset)
        vm.code = "123456"
        guard case .codeAccepted(let code)? = await vm.submit() else { Issue.record("expected the code to be passed on"); return }
        #expect(code == "123456")
        #expect(try await e.repo.restoreSession() == nil)
    }

    @Test func incompleteCodesNeverReachTheServer() async {
        let vm = AuthEnv().otp("demo@circleup.app", .passwordReset)
        vm.code = "123"
        #expect(await vm.submit() == nil)
        if case .validation = vm.error {} else { Issue.record("expected a validation error, got \(String(describing: vm.error))") }
    }

    @Test func resendWaitsForTheCountdown() async {
        let vm = AuthEnv().otp("demo@circleup.app", .passwordReset)
        #expect(vm.secondsUntilResend == OTPViewModel.resendDelay)
        await vm.resendCode()
        #expect(!vm.resent)                                             // still counting down: nothing is sent
        vm.startTimer(); vm.stopTimer()
        #expect(vm.secondsUntilResend == OTPViewModel.resendDelay)
    }
}

@MainActor struct OnboardingViewModelTests {
    @Test func profileStepUsesTheSameUsernameRulesAsEditing() async throws {
        let e = AuthEnv(); let vm = e.onboardingVM(try await e.newAccount())
        #expect(vm.displayName == "Sam" && vm.usernameError == nil)
        vm.username = "a"
        #expect(await vm.submitProfile() == false && vm.usernameError != nil)
        for bad in ["has space", ".dot", "dot.", "émoji🙂", String(repeating: "x", count: 21)] { vm.username = bad; #expect(vm.usernameError != nil, "\(bad)") }
        for good in ["sam_01", "Sam.Lee", "  sam  "] { vm.username = good; #expect(vm.usernameError == nil, "\(good)") }    // case and stray spaces are normalised
        vm.username = "Sam.Lee"
        #expect(await vm.submitProfile() && vm.error == nil)
    }

    @Test func profileStepChecksNameAndBioLength() async throws {
        let e = AuthEnv(); let vm = e.onboardingVM(try await e.newAccount())
        vm.username = "sam_01"; vm.displayName = " "
        #expect(await vm.submitProfile() == false && vm.nameError != nil)
        vm.displayName = "Sam"; vm.bio = String(repeating: "b", count: ProfileRules.maxBio + 1)
        #expect(vm.bioError != nil)
        #expect(await vm.submitProfile() == false)
        vm.bio = String(repeating: "b", count: ProfileRules.maxBio)
        #expect(vm.bioError == nil)
        #expect(await vm.submitProfile())
    }

    @Test func useCaseRejectsWhatTheFormWould() async {
        let uc = SaveProfileUseCase(repository: AuthEnv().onboarding)
        await #expect(throws: AppError.self) { try await uc(ProfileSetup(displayName: "Sam", username: "no spaces", bio: "", avatarData: nil)) }
        await #expect(throws: AppError.self) { try await uc(ProfileSetup(displayName: "S", username: "sam_01", bio: "", avatarData: nil)) }
        await #expect(throws: AppError.self) { try await uc(ProfileSetup(displayName: "Sam", username: "sam_01", bio: String(repeating: "b", count: 161), avatarData: nil)) }
        await #expect(throws: Never.self) { try await uc(ProfileSetup(displayName: " Sam ", username: " Sam.Lee ", bio: " hi ", avatarData: nil)) }
    }

    @Test func avatarProblemsAreShownNotSwallowed() async throws {
        let e = AuthEnv(); let vm = e.onboardingVM(try await e.newAccount())
        vm.setAvatar(Data(count: OnboardingViewModel.maxAvatarBytes + 1))
        #expect(vm.avatarData == nil && vm.error == .upload(.tooLarge))
        vm.setAvatar(Data([1, 2, 3]))
        #expect(vm.avatarData == Data([1, 2, 3]) && vm.error == nil)
        vm.avatarLoadFailed()
        #expect(vm.error == .upload(.unsupportedFormat) && vm.avatarData == Data([1, 2, 3]))     // the earlier photo is kept
        vm.setAvatar(nil)
        #expect(vm.avatarData == nil)
    }

    @Test func interestsLoadOnceAndNeedAMinimum() async throws {
        let e = AuthEnv(); let vm = e.onboardingVM(try await e.newAccount())
        await vm.loadInterests()
        let list = try #require(vm.interests.value)
        #expect(list.count >= SaveInterestsUseCase.minimum && !vm.canContinueInterests)
        vm.toggle(list[0]); vm.toggle(list[1])
        #expect(await vm.submitInterests() == false && vm.error != nil)              // the rule is enforced below the button too
        vm.toggle(list[2]); #expect(vm.canContinueInterests)
        vm.toggle(list[2]); #expect(!vm.canContinueInterests && vm.selected.count == 2)
        vm.toggle(list[2])
        #expect(await vm.submitInterests() && vm.error == nil)
        await vm.loadInterests()
        #expect(vm.selected.count == 3)                                            // reloading doesn't wipe the choices
    }

    @Test func finishingMarksTheAccountOnboarded() async throws {
        let e = AuthEnv(); let user = try await e.newAccount(); let vm = e.onboardingVM(user)
        let done = try #require(await vm.finish())
        #expect(done.id == user.id && done.onboardingCompleted)
        #expect(try await e.repo.restoreSession()?.onboardingCompleted == true)
    }

    @Test func finishingWithoutASessionReportsIt() async throws {
        let e = AuthEnv(); let user = try await e.newAccount(); let vm = e.onboardingVM(user)
        try await e.repo.signOut()
        #expect(await vm.finish() == nil && vm.error == .auth(.sessionExpired))
        #expect(vm.error?.requiresReauthentication == true)
    }

    @Test func permissionPromptTracksTheSystemAnswer() async {
        var asked = 0
        let vm = PermissionViewModel(read: { .notDetermined }, request: { asked += 1; return .granted })
        #expect(vm.status == .notDetermined && !vm.isRequesting)
        await vm.refresh(); #expect(vm.status == .notDetermined)
        await vm.requestAccess()
        #expect(vm.status == .granted && asked == 1 && !vm.isRequesting)
        let denied = PermissionViewModel(read: { .denied }, request: { .denied })
        await denied.refresh(); #expect(denied.status == .denied)
    }
}

@MainActor struct SessionManagerTests {
    @Test func launchWithoutASessionGoesToSignedOut() async {
        let s = AuthEnv().session()
        #expect(s.phase == .launching)
        await s.restoreSession()
        #expect(s.phase == .signedOut && !s.sessionExpired)
    }

    @Test func aStoredSessionIsRestoredToTheRightPhase() async throws {
        let e = AuthEnv()
        let demo = try await e.repo.signIn(email: "demo@circleup.app", password: "Password1")
        let s = e.session(); await s.restoreSession()
        #expect(s.phase == .signedIn(demo))

        let e2 = AuthEnv(); let fresh = try await e2.newAccount()
        let s2 = e2.session(); await s2.restoreSession()
        #expect(s2.phase == .onboarding(fresh))                            // unfinished sign-ups resume onboarding
    }

    @Test func aSessionPointingAtADeletedAccountSignsOut() async throws {
        let e = AuthEnv()
        try e.store.set("ghost@circleup.app", for: MockAuthRepository.sessionKey)
        let s = e.session(); await s.restoreSession()
        #expect(s.phase == .signedOut)
    }

    @Test func signOutClearsTheSessionAndRunsCleanup() async throws {
        let e = AuthEnv(); let s = e.session()
        s.didAuthenticate(try await e.repo.signIn(email: "demo@circleup.app", password: "Password1"))
        var cleanups = 0
        s.onSignedOut = { cleanups += 1 }
        await s.signOut()
        #expect(s.phase == .signedOut && cleanups == 1 && !s.sessionExpired)
        #expect(try await e.repo.restoreSession() == nil && e.store.get(MockAuthRepository.sessionKey) == nil)
    }

    @Test func expirySignsOutOnceAndExplainsWhy() async throws {
        let e = AuthEnv(); let s = e.session()
        var cleanups = 0
        s.onSignedOut = { cleanups += 1 }
        await s.sessionDidExpire()
        #expect(s.phase == .launching && !s.sessionExpired && cleanups == 0)     // nothing to expire before sign-in
        s.didAuthenticate(try await e.repo.signIn(email: "demo@circleup.app", password: "Password1"))
        await s.sessionDidExpire(); await s.sessionDidExpire(); await s.sessionDidExpire()     // several requests failing together
        #expect(s.phase == .signedOut && s.sessionExpired && cleanups == 1)
        s.acknowledgeSessionExpired(); #expect(!s.sessionExpired)
        s.didAuthenticate(try await e.repo.signIn(email: "demo@circleup.app", password: "Password1"))
        #expect(!s.sessionExpired)
        await s.sessionDidExpire()
        #expect(s.sessionExpired && cleanups == 2)
    }

    @Test func displayNameEditsReachTheSession() async throws {
        let e = AuthEnv(); let s = e.session()
        s.updateDisplayName("Nobody"); #expect(s.phase == .launching)
        let demo = try await e.repo.signIn(email: "demo@circleup.app", password: "Password1")
        s.didAuthenticate(demo); s.updateDisplayName("Dana")
        guard case .signedIn(let u) = s.phase else { Issue.record("expected signed in"); return }
        #expect(u.displayName == "Dana" && u.id == demo.id)
        let e2 = AuthEnv(); let s2 = e2.session()
        s2.didAuthenticate(try await e2.newAccount()); s2.updateDisplayName("Sammy")
        guard case .onboarding(let o) = s2.phase else { Issue.record("expected onboarding"); return }
        #expect(o.displayName == "Sammy")
    }
}
