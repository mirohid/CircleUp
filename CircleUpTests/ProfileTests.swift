import Foundation
import Testing
import UIKit
@testable import CircleUp

@MainActor
private struct ProfileEnv {
    let auth: MockAuthRepository
    let activities = MockActivityRepository(latency: .zero)
    let details: MockActivityDetailRepository
    let circles = MockCircleRepository(latency: .zero)
    let people = MockPeopleRepository(latency: .zero)
    let repo: MockProfileRepository
    let uc: ProfileUseCases
    let session: SessionManager

    init() async throws {
        let store = InMemorySecureStore()
        auth = MockAuthRepository(store: store, latency: .zero)
        _ = try await auth.signIn(email: "demo@circleup.app", password: "Password1")
        details = MockActivityDetailRepository(activities: activities, latency: .zero)
        repo = MockProfileRepository(auth: auth, latency: .zero)
        uc = ProfileUseCases(repository: repo, onboarding: MockOnboardingRepository(auth: auth, latency: .zero), activities: activities,
                             details: details, circles: circles, people: people, media: MockMediaUploadRepository())
        session = SessionManager(restore: RestoreSessionUseCase(repository: auth), signOut: SignOutUseCase(repository: auth))
    }
}

private func png() -> Data {
    UIGraphicsImageRenderer(size: CGSize(width: 300, height: 300)).jpegData(withCompressionQuality: 0.8) { c in UIColor.green.setFill(); c.fill(CGRect(x: 0, y: 0, width: 300, height: 300)) }
}

@MainActor
struct ProfileRulesTests {
    @Test func nameAndUsernameRules() {
        #expect(ProfileRules.nameError("A") != nil)
        #expect(ProfileRules.nameError("Ana") == nil)
        #expect(ProfileRules.nameError(String(repeating: "x", count: 51)) != nil)
        #expect(ProfileRules.usernameError("ab") != nil)
        #expect(ProfileRules.usernameError("Has Space") != nil)
        #expect(ProfileRules.usernameError("UPPER") != nil)
        #expect(ProfileRules.usernameError(".dot") != nil)
        #expect(ProfileRules.usernameError("dot.") != nil)
        #expect(ProfileRules.usernameError("good_name.1") == nil)
        #expect(ProfileRules.bioError(String(repeating: "x", count: 161)) != nil)
    }
}

@MainActor
struct ProfileUseCaseTests {
    @Test func updateTrimsValidatesAndPersists() async throws {
        let e = try await ProfileEnv()
        let saved = try await e.uc.update(ProfileUpdate(displayName: "  Dana Cole ", username: " Dana.C ", bio: " Hi ", city: " Oakland "), avatarData: nil)
        #expect(saved.displayName == "Dana Cole" && saved.username == "dana.c" && saved.bio == "Hi" && saved.city == "Oakland")
        #expect(try await e.uc.profile() == saved)
        await #expect(throws: AppError.self) { _ = try await e.uc.update(ProfileUpdate(displayName: "D", username: "okname", bio: "", city: ""), avatarData: nil) }
        await #expect(throws: AppError.self) { _ = try await e.uc.update(ProfileUpdate(displayName: "Dana", username: "bad name", bio: "", city: ""), avatarData: nil) }
    }

    @Test func takenUsernamesAreRejectedButYourOwnIsFine() async throws {
        let e = try await ProfileEnv()
        await #expect(throws: AppError.data(.duplicate)) { _ = try await e.uc.update(ProfileUpdate(displayName: "Demo", username: "admin", bio: "", city: ""), avatarData: nil) }
        _ = try await e.uc.update(ProfileUpdate(displayName: "Demo", username: "demo.user", bio: "new bio", city: ""), avatarData: nil)   // unchanged username
    }

    @Test func avatarIsProcessedAndCanBeRemoved() async throws {
        let e = try await ProfileEnv()
        let withPhoto = try await e.uc.update(ProfileUpdate(displayName: "Demo", username: "demo.user", bio: "", city: ""), avatarData: png())
        #expect(withPhoto.avatarData != nil)
        await #expect(throws: AppError.upload(.unsupportedFormat)) { _ = try await e.uc.update(ProfileUpdate(displayName: "Demo", username: "demo.user", bio: "", city: ""), avatarData: Data("no".utf8)) }
        let removed = try await e.uc.update(ProfileUpdate(displayName: "Demo", username: "demo.user", bio: "", city: "", avatar: .remove), avatarData: nil)
        #expect(removed.avatarData == nil)
    }

    @Test func interestsNeedBetweenMinAndMax() async throws {
        let e = try await ProfileEnv()
        await #expect(throws: AppError.self) { try await e.uc.setInterests(["hiking"]) }
        await #expect(throws: AppError.self) { try await e.uc.setInterests(Set((1...13).map { "i\($0)" })) }
        try await e.uc.setInterests(["hiking", "yoga", "coffee", "books"])
        #expect(try await e.uc.profile().interestIDs == ["hiking", "yoga", "coffee", "books"])
    }

    @Test func upcomingAndHistoryAreSplitByTimeAndSorted() async throws {
        let e = try await ProfileEnv()
        let up = try await e.uc.upcoming()
        #expect(Set(up.map(\.id)).isSuperset(of: ["a2", "a3", "a16"]) && !up.contains { $0.id == "a15" })
        #expect(zip(up, up.dropFirst()).allSatisfy { $0.activity.startsAt <= $1.activity.startsAt })
        let past = try await e.uc.history()
        #expect(past.map(\.id) == ["a15"])
    }

    @Test func savedListAndUnsave() async throws {
        let e = try await ProfileEnv()
        #expect(try await e.uc.saved().map(\.id) == ["a10"])
        try await e.uc.unsave("a10")
        #expect(try await e.uc.saved().isEmpty)
        await #expect(throws: AppError.data(.notFound)) { try await e.uc.unsave("zzz") }
    }

    @Test func circlesAreOnlyTheOnesYouBelongTo() async throws {
        let e = try await ProfileEnv()
        let mine = try await e.uc.myCircles()
        #expect(!mine.isEmpty && mine.allSatisfy(\.isMember))
        #expect(mine.map(\.name) == mine.map(\.name).sorted())
    }

    @Test func achievementsFollowStats() async throws {
        let e = try await ProfileEnv()
        let fresh = e.uc.achievements(stats: ProfileStats())
        #expect(fresh.allSatisfy { !$0.isUnlocked && $0.fraction == 0 })
        let busy = e.uc.achievements(stats: ProfileStats(hosted: 1, attended: 5, circles: 2, connections: 9))
        #expect(busy.first { $0.id == "regular" }?.isUnlocked == true && busy.first { $0.id == "community" }?.isUnlocked == false)
        #expect(busy.first { $0.id == "community" }?.fraction == 2.0 / 3.0)
        #expect(busy.first { $0.id == "connector" }?.fraction == 1)                      // capped
        let stats = try await e.uc.stats()
        #expect(stats.hosted == 1 && stats.circles >= 1)
    }
}

@MainActor
struct ProfileViewModelTests {
    @Test func editFormValidatesDirtiesAndSaves() async throws {
        let e = try await ProfileEnv()
        var notified: String?
        let vm = EditProfileViewModel(useCases: e.uc) { notified = $0.displayName }
        await vm.load()
        #expect(!vm.isDirty && !vm.canSave)
        vm.displayName = "Dana"; #expect(vm.isDirty && vm.canSave)
        vm.username = "BAD NAME"; #expect(vm.usernameError != nil)
        #expect(await vm.save() == false)                                                 // blocked client-side
        vm.username = "dana.c"; vm.bio = String(repeating: "x", count: 200); #expect(vm.bioError != nil)
        #expect(await vm.save() == false)
        vm.bio = "Hello"
        #expect(await vm.save())
        #expect(notified == "Dana" && !vm.isDirty)
    }

    @Test func serverSideDuplicateUsernameShowsOnTheField() async throws {
        let e = try await ProfileEnv()
        let vm = EditProfileViewModel(useCases: e.uc)
        await vm.load()
        vm.username = "admin"
        #expect(await vm.save() == false)
        #expect(vm.usernameError != nil && vm.error == nil)
        vm.username = "adminx"; vm.usernameChanged(); #expect(vm.usernameError == nil)
        #expect(await vm.save())
    }

    @Test func avatarPickRemoveAndErrors() async throws {
        let e = try await ProfileEnv()
        let vm = EditProfileViewModel(useCases: e.uc)
        await vm.load()
        vm.pick(.success(png())); #expect(vm.avatarPreview != nil && vm.isDirty)
        #expect(await vm.save()); #expect(vm.avatarPreview != nil && !vm.isDirty)
        vm.removePhoto(); #expect(vm.avatarPreview == nil && vm.isDirty)
        #expect(await vm.save()); #expect(vm.avatarPreview == nil)
        vm.pick(.failure(AppError.upload(.permissionDenied))); #expect(vm.error == .upload(.permissionDenied))
    }

    @Test func displayNameFlowsToTheSession() async throws {
        let e = try await ProfileEnv()
        await e.session.restoreSession()
        let vm = EditProfileViewModel(useCases: e.uc) { e.session.updateDisplayName($0.displayName) }
        await vm.load(); vm.displayName = "Renamed"; #expect(await vm.save())
        if case .signedIn(let u) = e.session.phase { #expect(u.displayName == "Renamed") } else { Issue.record("expected signed in") }
    }

    @Test func myProfileLoadsOverview() async throws {
        let e = try await ProfileEnv()
        let vm = MyProfileViewModel(useCases: e.uc)
        await vm.load()
        #expect(vm.state.value?.profile.username == "demo.user" && vm.state.value?.stats.hosted == 1)
    }

    @Test func activityListsScopeAndGroup() async throws {
        let e = try await ProfileEnv()
        let vm = MyActivitiesViewModel(mode: .upcoming, useCases: e.uc)
        await vm.load()
        vm.scope = .hosting; #expect(vm.visible.allSatisfy(\.isHosting) && !vm.visible.isEmpty)
        vm.scope = .going; #expect(vm.visible.allSatisfy { !$0.isHosting })
        let h = MyActivitiesViewModel(mode: .history, useCases: e.uc)
        await h.load()
        #expect(h.groupedByMonth.count == 1 && h.groupedByMonth[0].items.map(\.id) == ["a15"])
    }

    @Test func unsaveIsOptimisticAndRollsBack() async throws {
        let e = try await ProfileEnv()
        let vm = SavedActivitiesViewModel(useCases: e.uc)
        await vm.load()
        #expect(vm.state.value?.count == 1)
        await vm.unsave("a10")
        if case .empty = vm.state {} else { Issue.record("expected empty after unsave") }
        // Failure path: a repository that refuses.
        let failing = ProfileUseCases(repository: e.repo, onboarding: MockOnboardingRepository(auth: e.auth, latency: .zero),
                                      activities: FailingSaveRepository(base: e.activities), details: e.details, circles: e.circles, people: e.people, media: MockMediaUploadRepository())
        let vm2 = SavedActivitiesViewModel(useCases: failing)
        await e.activities.restoreSaved("a10")
        await vm2.load(); await vm2.unsave("a10")
        #expect(vm2.state.value?.map(\.id) == ["a10"] && vm2.error == .network(.offline))
    }

    @Test func interestsSelectionRulesAndSave() async throws {
        let e = try await ProfileEnv()
        let vm = InterestsViewModel(useCases: e.uc)
        await vm.load()
        let all = vm.state.value ?? []
        #expect(vm.selected.count == 3 && !vm.canSave)
        vm.toggle(all[0]); #expect(vm.isDirty || vm.selected.count == 2)
        for i in all { vm.toggle(i) }
        #expect(vm.selected.count <= InterestsViewModel.maximum)
        vm.toggle(all.first { vm.selected.contains($0.id) }!)
        for i in all.prefix(2) where !vm.selected.contains(i.id) { vm.toggle(i) }
        #expect(vm.selected.count >= InterestsViewModel.minimum)
        #expect(await vm.save() && vm.saved)
        #expect(try await e.uc.profile().interestIDs == vm.selected)
    }

    @Test func previewAppliesPrivacy() async throws {
        let e = try await ProfileEnv()
        let settings = SettingsUseCases(repository: MockSettingsRepository(latency: .zero), auth: e.auth)
        var p = PrivacySettings(); p.showCity = false; p.profileVisibility = .connections
        try await settings.update(p)
        let vm = ProfilePreviewViewModel(profile: e.uc, settings: settings)
        await vm.load()
        let v = try #require(vm.state.value)
        #expect(v.shownCity == nil && v.visibilityNote != nil && !vm.interestNames.isEmpty)
    }
}

@MainActor
struct DiscoverExtrasTests {
    @Test func dayGroupingOrdersDaysAndItems() {
        let cal = Calendar(identifier: .gregorian)
        let sat = cal.date(from: DateComponents(year: 2026, month: 12, day: 19, hour: 15))!, sun = sat.addingTimeInterval(86400)
        func act(_ id: String, _ d: Date) -> Activity { Activity(id: id, title: id, summary: "", category: .music, startsAt: d, locationName: "", coordinate: .init(latitude: 0, longitude: 0), hostName: "", attendeeCount: 1, capacity: nil, priceText: nil, isSaved: false, distanceKm: nil) }
        let groups = DayGrouping.group([act("c", sun), act("b", sat.addingTimeInterval(3600)), act("a", sat)], calendar: cal)
        #expect(groups.map { $0.items.map(\.id) } == [["a", "b"], ["c"]])
    }

    @Test func categoryCountsOnlyCountUpcomingNearby() async throws {
        let repo = MockActivityRepository(latency: .zero)
        let sf = DiscoveryPlace(id: "sf", name: "SF", coordinate: Coordinate(latitude: 37.7749, longitude: -122.4194))
        let counts = try await repo.categoryCounts(near: sf, radiusKm: 25)
        #expect((counts[.fitness] ?? 0) >= 2 && (counts[.music] ?? 0) == 1)                // New York's jazz night is out of range
        let wide = try await repo.categoryCounts(near: sf, radiusKm: 6000)
        #expect((wide[.music] ?? 0) == 2)
    }

    @Test func allCategoriesFavouritesPersist() async throws {
        let defaults = UserDefaults(suiteName: "test.\(UUID().uuidString)")!
        let prefs = AppPreferences(defaults: defaults)
        let places = PlaceUseCases(repository: MockPlaceRepository())
        let loc = LocationSelection(places: places)
        let vm = AllCategoriesViewModel(activities: MockActivityRepository(latency: .zero), location: loc, store: prefs)
        await vm.load()
        let rows = try #require(vm.state.value)
        #expect(rows.count == ActivityCategory.allCases.count && zip(rows, rows.dropFirst()).allSatisfy { $0.count >= $1.count })
        vm.toggleFavorite(.music); #expect(prefs.discovery.favoriteCategories == [.music])
        vm.toggleFavorite(.music); #expect(prefs.discovery.favoriteCategories.isEmpty)
    }

    @Test func weekendFilterIsSoonestFirst() {
        #expect(ActivityFilter.weekend.dateRange == .thisWeekend && ActivityFilter.weekend.sort == .soonest)
    }
}
