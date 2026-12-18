import Foundation
import Testing
@testable import CircleUp

@MainActor
private struct SettingsEnv {
    let auth: MockAuthRepository
    let repo = MockSettingsRepository(latency: .zero)
    let uc: SettingsUseCases
    let session: SessionManager
    let store = InMemorySecureStore()
    init() async throws {
        auth = MockAuthRepository(store: store, latency: .zero)
        _ = try await auth.signIn(email: "demo@circleup.app", password: "Password1")
        uc = SettingsUseCases(repository: repo, auth: auth)
        session = SessionManager(restore: RestoreSessionUseCase(repository: auth), signOut: SignOutUseCase(repository: auth))
        await session.restoreSession()
    }
}

@MainActor
struct PasswordTests {
    @Test func validatesAndChangesPassword() async throws {
        let e = try await SettingsEnv()
        await #expect(throws: AppError.self) { try await e.uc.changePassword(current: "", new: "Newpass12", confirm: "Newpass12") }
        await #expect(throws: AppError.self) { try await e.uc.changePassword(current: "Password1", new: "short", confirm: "short") }
        await #expect(throws: AppError.self) { try await e.uc.changePassword(current: "Password1", new: "Newpass12", confirm: "Different1") }
        await #expect(throws: AppError.self) { try await e.uc.changePassword(current: "Password1", new: "Password1", confirm: "Password1") }
        await #expect(throws: AppError.auth(.invalidCredentials)) { try await e.uc.changePassword(current: "WrongPass1", new: "Newpass12", confirm: "Newpass12") }
        try await e.uc.changePassword(current: "Password1", new: "Newpass12", confirm: "Newpass12")
        await #expect(throws: AppError.auth(.invalidCredentials)) { _ = try await e.auth.signIn(email: "demo@circleup.app", password: "Password1") }
        _ = try await e.auth.signIn(email: "demo@circleup.app", password: "Newpass12")
    }

    @Test func viewModelShowsFieldErrorsAndSucceeds() async throws {
        let e = try await SettingsEnv()
        let vm = ChangePasswordViewModel(useCases: e.uc)
        await vm.save()
        #expect(vm.currentError != nil && vm.newError != nil && !vm.changed)
        vm.current = "Password1"; vm.new = "Newpass12"; vm.confirm = "Nope"; #expect(vm.confirmError != nil)
        vm.confirm = "Newpass12"
        await vm.save()
        #expect(vm.changed && vm.current.isEmpty && vm.new.isEmpty)                      // secrets are cleared once used
        let wrong = ChangePasswordViewModel(useCases: e.uc)
        wrong.current = "Bad12345"; wrong.new = "Another12"; wrong.confirm = "Another12"
        await wrong.save()
        #expect(!wrong.changed && wrong.error == .auth(.invalidCredentials) && wrong.new == "Another12")   // input kept for another try
    }
}

@MainActor
struct AccountDeletionTests {
    @Test func needsPasswordAndConfirmationThenSignsOut() async throws {
        let e = try await SettingsEnv()
        let vm = DeleteAccountViewModel(useCases: e.uc, session: e.session)
        #expect(!vm.canDelete)
        vm.password = "Password1"; #expect(!vm.canDelete)
        vm.confirmation = "delete"; #expect(!vm.canDelete)                                 // exact word required
        vm.confirmation = " DELETE "; #expect(vm.canDelete)
        vm.password = "wrong"; await vm.delete()
        #expect(vm.error == .auth(.invalidCredentials))
        if case .signedIn = e.session.phase {} else { Issue.record("must stay signed in after a failed delete") }
        vm.password = "Password1"; await vm.delete()
        if case .signedOut = e.session.phase {} else { Issue.record("expected signed out") }
        await #expect(throws: AppError.auth(.invalidCredentials)) { _ = try await e.auth.signIn(email: "demo@circleup.app", password: "Password1") }   // account is gone
        #expect(e.store.get(MockAuthRepository.sessionKey) == nil)
    }

    @Test func emptyPasswordIsRejectedByTheUseCase() async throws {
        let e = try await SettingsEnv()
        await #expect(throws: AppError.self) { try await e.uc.deleteAccount(password: "") }
    }

    @Test func signOutEverywhereEndsTheSession() async throws {
        let e = try await SettingsEnv()
        let vm = SecurityViewModel(useCases: e.uc, session: e.session)
        await vm.signOutEverywhere()
        #expect(vm.signedOutEverywhere)
        if case .signedOut = e.session.phase {} else { Issue.record("expected signed out") }
        #expect(e.store.get(MockAuthRepository.sessionKey) == nil)
    }
}

@MainActor
struct PrivacyAndSupportTests {
    @Test func privacyAutosavesAndRevertsOnFailure() async throws {
        let e = try await SettingsEnv()
        let vm = PrivacyViewModel(useCases: e.uc)
        await vm.load()
        #expect(vm.settings == PrivacySettings())
        vm.settings.showCity = false; vm.settings.whoCanMessage = .everyone; await vm.commit()
        let stored = try await e.uc.privacy()
        #expect(stored.showCity == false && stored.whoCanMessage == .everyone)
        let bad = PrivacyViewModel(useCases: SettingsUseCases(repository: FailingSettings(), auth: e.auth))
        await bad.load()
        bad.settings.appearInSearch = false; await bad.commit()
        #expect(bad.settings.appearInSearch == true && bad.error == .network(.offline))
    }

    @Test func supportValidatesAndIsIdempotent() async throws {
        let e = try await SettingsEnv()
        await #expect(throws: AppError.self) { try await e.uc.submitSupport(topic: nil, message: "Something is broken here", idempotencyKey: "k") }
        await #expect(throws: AppError.self) { try await e.uc.submitSupport(topic: .bug, message: "short", idempotencyKey: "k") }
        await #expect(throws: AppError.self) { try await e.uc.submitSupport(topic: .bug, message: String(repeating: "x", count: 1001), idempotencyKey: "k") }
        try await e.uc.submitSupport(topic: .bug, message: "The map doesn't load for me", idempotencyKey: "k1")
        try await e.uc.submitSupport(topic: .bug, message: "The map doesn't load for me", idempotencyKey: "k1")         // retry
        #expect(await e.repo.supportRequestCount == 1)
    }

    @Test func supportViewModelSendsOnceWithAStableKey() async throws {
        let e = try await SettingsEnv()
        let vm = ContactSupportViewModel(useCases: e.uc)
        await vm.send(); #expect(vm.topicError != nil && vm.messageError != nil && !vm.sent)
        vm.topic = .account; vm.message = "I can't change my email address"
        await vm.send(); #expect(vm.sent && vm.error == nil)
        #expect(await e.repo.supportRequestCount == 1)
    }

    @Test func helpSearchFiltersQuestionsAndAnswers() async throws {
        let e = try await SettingsEnv()
        let vm = HelpViewModel(useCases: e.uc)
        await vm.load()
        #expect(vm.visible.count == 6)
        vm.query = "block"; #expect(vm.visible.map(\.id) == ["f3"])
        vm.query = "approximate"; #expect(vm.visible.map(\.id) == ["f2"])                 // matches the answer text
        vm.query = "zzzz"; #expect(vm.visible.isEmpty)
        vm.toggle("f1"); #expect(vm.expanded == ["f1"]); vm.toggle("f1"); #expect(vm.expanded.isEmpty)
    }

    @Test func blockedUsersUnblockOptimistically() async throws {
        let people = MockPeopleRepository(latency: .zero)
        let uc = PeopleUseCases(repository: people)
        try await uc.block("u2"); try await uc.block("u4")
        let vm = BlockedUsersViewModel(people: uc)
        await vm.load()
        #expect(vm.state.value?.map(\.id).sorted() == ["u2", "u4"])
        await vm.unblock(try #require(vm.state.value?.first { $0.id == "u2" }))
        #expect(vm.state.value?.map(\.id) == ["u4"])
        await vm.unblock(try #require(vm.state.value?.first))
        if case .empty = vm.state {} else { Issue.record("expected empty") }
        #expect(try await uc.blockedUsers().isEmpty)
    }

    @Test func appearanceStorePersists() {
        let d = UserDefaults(suiteName: "test.\(UUID().uuidString)")!
        let prefs = AppPreferences(defaults: d)
        let store = AppearanceStore(preferences: prefs)
        #expect(store.mode == .system)
        store.mode = .dark
        #expect(prefs.appearance == .dark && AppearanceStore(preferences: prefs).mode == .dark && store.mode.colorScheme == .dark)
    }

    @Test func locationDeniedIsSurfacedByTheSelector() async throws {
        struct Denied: LocationPermissionService {
            func status() async -> PermissionStatus { .denied }
            func requestWhenInUse() async -> PermissionStatus { .denied }
        }
        let vm = LocationSelectorViewModel(places: PlaceUseCases(repository: MockPlaceRepository()), permission: Denied())
        #expect(await vm.useCurrentLocation() == nil)
        let granted = await vm.isPermissionGranted()
        #expect(vm.permissionDenied && vm.error == nil && !granted)
    }
}

struct FailingSettings: SettingsRepository {
    func privacy() async throws -> PrivacySettings { PrivacySettings() }
    func update(_ privacy: PrivacySettings) async throws { throw AppError.network(.offline) }
    func faqs() async throws -> [FAQ] { [] }
    func submitSupportRequest(topic: SupportTopic, message: String, idempotencyKey: String) async throws { throw AppError.network(.offline) }
}
