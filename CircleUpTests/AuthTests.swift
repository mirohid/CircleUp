import Testing
@testable import CircleUp

struct AuthUseCaseTests {
    private func makeRepo() -> MockAuthRepository { MockAuthRepository(store: InMemorySecureStore(), latency: .zero) }

    @Test func signInRejectsBadEmailBeforeHittingRepository() async {
        let uc = SignInUseCase(repository: makeRepo())
        await #expect(throws: AppError.self) { try await uc(email: "bad", password: "x") }
    }
    @Test func signInWithWrongPasswordFails() async {
        let uc = SignInUseCase(repository: makeRepo())
        await #expect(throws: AppError.auth(.invalidCredentials)) { try await uc(email: "demo@circleup.app", password: "Wrong123") }
    }
    @Test func demoSignInSucceedsAndSessionRestores() async throws {
        let repo = makeRepo()
        let user = try await SignInUseCase(repository: repo)(email: "demo@circleup.app", password: "Password1")
        #expect(user.onboardingCompleted)
        #expect(try await RestoreSessionUseCase(repository: repo)() == user)
        try await SignOutUseCase(repository: repo)()
        #expect(try await RestoreSessionUseCase(repository: repo)() == nil)
    }
    @Test func signUpRequiresVerificationBeforeLogin() async throws {
        let repo = makeRepo()
        try await SignUpUseCase(repository: repo)(name: "Sam", email: "sam@x.com", password: "Password1")
        await #expect(throws: AppError.auth(.emailNotVerified)) { try await repo.signIn(email: "sam@x.com", password: "Password1") }
        await #expect(throws: AppError.auth(.invalidOTP)) { _ = try await repo.verifyOTP(email: "sam@x.com", code: "000000", purpose: .emailVerification) }
        let user = try await repo.verifyOTP(email: "sam@x.com", code: "123456", purpose: .emailVerification)
        #expect(user?.onboardingCompleted == false)
    }
    @Test func duplicateSignUpIsRejected() async {
        await #expect(throws: AppError.auth(.emailTaken)) {
            try await SignUpUseCase(repository: makeRepo())(name: "Demo", email: "demo@circleup.app", password: "Password1")
        }
    }
    @Test func interestsNeedMinimumSelection() async {
        let repo = MockOnboardingRepository(auth: makeRepo(), latency: .zero)
        await #expect(throws: AppError.self) { try await SaveInterestsUseCase(repository: repo)(["a", "b"]) }
    }
}

@MainActor struct ViewModelTests {
    @Test func loginViewModelBlocksInvalidInputAndPreservesIt() async {
        let repo = MockAuthRepository(store: InMemorySecureStore(), latency: .zero)
        let vm = LoginViewModel(signIn: .init(repository: repo), signInSocial: .init(repository: repo))
        vm.email = "bad"; vm.password = "pw"
        #expect(await vm.submit() == nil)
        #expect(vm.emailError != nil)
        #expect(vm.email == "bad")
    }
    @Test func loginViewModelSurfacesTypedError() async {
        let repo = MockAuthRepository(store: InMemorySecureStore(), latency: .zero)
        let vm = LoginViewModel(signIn: .init(repository: repo), signInSocial: .init(repository: repo))
        vm.email = "demo@circleup.app"; vm.password = "Nope1234"
        #expect(await vm.submit() == nil)
        #expect(vm.error == .auth(.invalidCredentials))
        #expect(!vm.isSubmitting)
    }
}
