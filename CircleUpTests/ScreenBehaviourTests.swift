import Foundation
import Testing
@testable import CircleUp

/// Behaviour that decides whether a screen stays open, closes or moves on.
@MainActor struct ScreenBehaviourTests {
    private func circleUseCases() -> (CircleUseCases, MockCircleRepository) {
        let circles = MockCircleRepository(latency: .zero)
        let community = MockCircleCommunityRepository(circles: circles, activities: MockActivityRepository(latency: .zero), latency: .zero)
        return (CircleUseCases(details: community, feed: community, admin: community), circles)
    }
    private func activityUseCases() -> ActivityDetailUseCases {
        ActivityDetailUseCases(repository: MockActivityDetailRepository(activities: MockActivityRepository(latency: .zero), latency: .zero))
    }

    // MARK: Circle member admin

    @Test func roleChangeReportsSuccessSoTheScreenCanClose() async throws {
        let (uc, _) = circleUseCases()
        let vm = MembersViewModel(circleID: "k1", myStatus: .admin, useCases: uc)
        await vm.load()
        let target = try #require(vm.state.value?.first { !$0.isCurrentUser && $0.role == .member })
        #expect(await vm.setRole(target, .moderator))
        #expect(vm.error == nil && vm.state.value?.first { $0.id == target.id }?.role == .moderator)
    }

    @Test func aRefusedRoleChangeOrRemovalKeepsTheScreenOpenWithTheError() async throws {
        let (uc, _) = circleUseCases()
        // The screen believes we're an admin, but the server knows we're only a member of this Circle.
        let vm = MembersViewModel(circleID: "k2", myStatus: .admin, useCases: uc)
        await vm.load()
        let target = try #require(vm.state.value?.first { !$0.isCurrentUser })
        #expect(await vm.setRole(target, .moderator) == false)
        #expect(vm.error == .business(.permissionDenied))
        #expect(await vm.remove(target) == false)
        #expect(vm.error == .business(.permissionDenied) && vm.state.value?.contains { $0.id == target.id } == true)
    }

    @Test func actionsTheRoleDoesNotAllowNeverReachTheServer() async throws {
        let (uc, _) = circleUseCases()
        let vm = MembersViewModel(circleID: "k1", myStatus: .member, useCases: uc)
        await vm.load()
        let target = try #require(vm.state.value?.first { !$0.isCurrentUser })
        #expect(await vm.setRole(target, .admin) == false)
        #expect(await vm.remove(target) == false)
        #expect(vm.error == nil && !vm.isSubmitting)
    }

    @Test func removingAMemberTakesThemOffTheList() async throws {
        let (uc, _) = circleUseCases()
        let vm = MembersViewModel(circleID: "k1", myStatus: .admin, useCases: uc)
        await vm.load()
        let target = try #require(vm.state.value?.first { !$0.isCurrentUser && $0.role == .member })
        #expect(await vm.remove(target))
        #expect(vm.state.value?.contains { $0.id == target.id } == false)
        vm.query = "zzzz"; #expect(vm.visible.isEmpty)
        vm.query = "  "; #expect(vm.visible.count == vm.state.value?.count)
    }

    // MARK: Circles tab and feed

    @Test func circlesTabSplitsMineFromExplore() async throws {
        let (_, circles) = circleUseCases()
        let vm = CirclesRootViewModel(getCircles: .init(repository: circles))
        #expect(vm.visible.isEmpty)
        await vm.load()
        let all = try #require(vm.state.value)
        #expect(!vm.visible.isEmpty && vm.visible.allSatisfy(\.isMember))
        vm.scope = .explore
        #expect(vm.visible.allSatisfy { !$0.isMember } && vm.visible.count + all.filter(\.isMember).count == all.count)
        await vm.load()                                                          // cached: no skeleton flash when returning to the tab
        #expect(vm.state.value?.count == all.count)
        await vm.load(force: true)
        #expect(vm.state.value?.map(\.id) == all.map(\.id))
    }

    @Test func feedFilterShowsOnlyThatKindOfPost() async throws {
        let (uc, _) = circleUseCases()
        let vm = CircleFeedViewModel(circleID: "k1", useCases: uc)
        await vm.load()
        let all = try #require(vm.state.value)
        #expect(!all.isEmpty)
        await vm.setKind(.poll)
        #expect(vm.kind == .poll)
        if let polls = vm.state.value { #expect(polls.allSatisfy { $0.kind == .poll } && polls.count <= all.count) } else { #expect(vm.state.isEmpty) }
        await vm.setKind(nil)
        #expect(vm.state.value?.count == all.count)
        while vm.nextOffset != nil { await vm.loadMore() }
        let ids = vm.state.value?.map(\.id) ?? []
        #expect(Set(ids).count == ids.count && !vm.isLoadingMore)
        await vm.loadMore()                                                      // nothing left: a no-op
        #expect(vm.state.value?.map(\.id) == ids)
    }

    // MARK: Check-in

    @Test func checkInCodeIsDigitsOnlyAndNeedsAllFour() async throws {
        let vm = CheckInViewModel(activityID: "a16", useCases: activityUseCases())
        vm.code = "4a2"; #expect(vm.code == "42" && !vm.canSubmit)
        #expect(await vm.checkIn() == false && vm.error == nil)                  // an incomplete code is never sent
        vm.code = "424299"; #expect(vm.code == "4242" && vm.canSubmit)
    }

    @Test func aWrongCheckInCodeCanBeCorrected() async throws {
        let vm = CheckInViewModel(activityID: "a16", useCases: activityUseCases())
        await vm.loadDetail()
        vm.code = "0000"
        #expect(await vm.checkIn() == false && vm.error != nil && vm.code == "0000")
        vm.code = "4242"
        #expect(await vm.checkIn() && vm.error == nil && vm.detail?.myStatus == .checkedIn)
    }

    // MARK: Reports and cancellation

    @Test func reportsNeedAReasonAndKeepWhatWasTyped() async throws {
        let vm = ReportActivityViewModel(activityID: "a1", useCases: activityUseCases())
        vm.details = "Looks like an advert"
        #expect(await vm.submit() == false && vm.error != nil && vm.details == "Looks like an advert")
        vm.reason = .spam
        #expect(await vm.submit() && vm.error == nil)
    }

    @Test func attendeesCancelTheirSpotNotTheActivity() async throws {
        let uc = activityUseCases()
        #expect(try await uc.join(id: "a1", message: "") == .joined)
        let vm = CancellationViewModel(activityID: "a1", useCases: uc)
        #expect(await vm.confirm() == false)                                     // nothing loaded yet: nothing to cancel
        await vm.loadDetail()
        #expect(vm.detail?.isHost == false)
        #expect(await vm.confirm())
        let after = try await uc.detail(id: "a1")
        #expect(after.myStatus == .none && !after.isCancelled)
    }

    @Test func joinNeedsAgreementAndAShortMessage() async throws {
        let vm = JoinViewModel(activityID: "a1", useCases: activityUseCases())
        #expect(!vm.canSubmit)
        #expect(await vm.join() == nil)
        vm.agreedToRules = true; vm.message = String(repeating: "m", count: 301)
        #expect(!vm.canSubmit)
        vm.message = String(repeating: "m", count: 300)
        #expect(vm.canSubmit)
        #expect(await vm.join() == .joined && vm.result == .joined && vm.detail?.myStatus == .joined)
    }

    // MARK: Drafts

    @Test func draftsListNewestFirstAndDeleteOneAtATime() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("circleup-drafts-\(UUID().uuidString)")
        let uc = DraftUseCases(repository: FileDraftRepository(directory: dir))
        let vm = DraftsViewModel(drafts: uc)
        await vm.load()
        #expect(vm.state.isEmpty)
        var older = CircleDraft(); older.name = "Older"; older.updatedAt = Date(timeIntervalSinceNow: -3600)
        var newer = ActivityDraft(); newer.title = "Newer"; newer.updatedAt = Date()
        try await uc.save(.circle(older)); try await uc.save(.activity(newer))
        await vm.load()
        #expect(vm.state.value?.map(\.id) == [newer.id, older.id])
        await vm.delete(.activity(newer))
        #expect(vm.state.value?.map(\.id) == [older.id] && vm.error == nil)
        await vm.delete(.circle(older))
        #expect(vm.state.isEmpty)
        #expect(try await uc.list().isEmpty)
    }

    // MARK: People

    @Test func respondingToARequestUpdatesTheListWithoutBlankingIt() async throws {
        let uc = PeopleUseCases(repository: MockPeopleRepository(latency: .zero))
        let vm = ConnectionRequestsViewModel(useCases: uc)
        await vm.load()
        let incoming = try #require(vm.state.value?.received.first)
        let before = vm.state.value?.received.count ?? 0
        await vm.respond(incoming, accept: true)
        #expect(vm.error == nil && vm.busyID == nil && !vm.state.isLoading)
        #expect((vm.state.value?.received.count ?? 0) == before - 1)
        #expect(try await uc.profile(id: incoming.person.id).summary.connection == .connected)
        vm.tab = .sent
        #expect(vm.shown.map(\.id) == (vm.state.value?.sent.map(\.id) ?? []))
    }

    @Test func reportingAPersonCanAlsoBlockThem() async throws {
        let uc = PeopleUseCases(repository: MockPeopleRepository(latency: .zero))
        let someone = try #require(try await uc.suggestions().first)
        let vm = ReportUserViewModel(userID: someone.id, useCases: uc)
        #expect(await vm.send() == false && vm.error != nil)                     // a reason is required
        vm.reason = .harassment; vm.alsoBlock = true
        #expect(await vm.send() && vm.error == nil)
        #expect(try await uc.blockedUsers().contains { $0.id == someone.id })
    }
}
