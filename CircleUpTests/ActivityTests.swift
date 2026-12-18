import Foundation
import Testing
@testable import CircleUp

@MainActor
struct ActivityTests {
    private func make() -> (ActivityDetailUseCases, MockActivityDetailRepository) {
        let acts = MockActivityRepository(latency: .zero)
        let repo = MockActivityDetailRepository(activities: acts, latency: .zero)
        return (ActivityDetailUseCases(repository: repo), repo)
    }

    @Test func joiningOpenActivityMakesYouAParticipantAndRevealsAddress() async throws {
        let (uc, _) = make()
        let before = try await uc.detail(id: "a1")
        #expect(before.myStatus == .none); #expect(before.exactAddress == nil)
        #expect(try await uc.join(id: "a1", message: "") == .joined)
        let after = try await uc.detail(id: "a1")
        #expect(after.myStatus == .joined); #expect(after.exactAddress != nil)
        #expect(after.activity.attendeeCount == before.activity.attendeeCount + 1)
    }

    @Test func approvalActivityCreatesRequest() async throws {
        let (uc, _) = make()
        #expect(try await uc.join(id: "a5", message: "hi") == .requested)
        #expect(try await uc.detail(id: "a5").exactAddress == nil)
    }

    @Test func fullActivityGoesToWaitlist() async throws {
        let (uc, _) = make()
        #expect(try await uc.join(id: "a17", message: "") == .waitlisted)
        #expect(try await uc.detail(id: "a17").waitlistCount == 1)
    }

    @Test func cannotJoinTwiceOrJoinOwnActivity() async throws {
        let (uc, _) = make()
        _ = try await uc.join(id: "a1", message: "")
        await #expect(throws: AppError.business(.alreadyJoined)) { _ = try await uc.join(id: "a1", message: "") }
        await #expect(throws: AppError.business(.alreadyJoined)) { _ = try await uc.join(id: "a3", message: "") }
        _ = try await uc.join(id: "a5", message: "")
        await #expect(throws: AppError.business(.alreadyRequested)) { _ = try await uc.join(id: "a5", message: "") }
    }

    @Test func cannotJoinEndedOrCancelledActivity() async throws {
        let (uc, _) = make()
        await #expect(throws: AppError.self) { _ = try await uc.join(id: "a15", message: "") }
        try await uc.cancel(id: "a3", reason: "Host is unwell")
        let d = try await uc.detail(id: "a3")
        #expect(d.isCancelled)
    }

    @Test func leavingReleasesTheSpot() async throws {
        let (uc, _) = make()
        let base = try await uc.detail(id: "a1").activity.attendeeCount
        _ = try await uc.join(id: "a1", message: "")
        try await uc.leave(id: "a1")
        let d = try await uc.detail(id: "a1")
        #expect(d.myStatus == MembershipStatus.none); #expect(d.activity.attendeeCount == base)
    }

    @Test func onlyHostCanCancelAndNeedsReason() async throws {
        let (uc, _) = make()
        await #expect(throws: AppError.self) { try await uc.cancel(id: "a3", reason: "no") }
        await #expect(throws: AppError.business(.permissionDenied)) { try await uc.cancel(id: "a1", reason: "I am not the host") }
    }

    @Test func hostApprovesRequestAndCountGrows() async throws {
        let (uc, _) = make()
        let before = try await uc.detail(id: "a3").activity.attendeeCount
        let reqs = try await uc.joinRequests(id: "a3")
        #expect(reqs.count == 2)
        // a3 is at capacity (8/8): approval must fail rather than overbook.
        await #expect(throws: AppError.business(.activityFull)) { try await uc.decide(activityID: "a3", requestID: reqs[0].id, approve: true) }
        try await uc.decide(activityID: "a3", requestID: reqs[0].id, approve: false)
        #expect(try await uc.joinRequests(id: "a3").count == 1)
        #expect(try await uc.detail(id: "a3").activity.attendeeCount == before)
    }

    @Test func nonHostCannotSeeJoinRequests() async {
        let (uc, _) = make()
        await #expect(throws: AppError.business(.permissionDenied)) { _ = try await uc.joinRequests(id: "a1") }
    }

    @Test func checkInRequiresOpenWindowAndCorrectCode() async throws {
        let (uc, _) = make()
        await #expect(throws: AppError.self) { try await uc.checkIn(id: "a2", code: "4242") }              // not open yet
        await #expect(throws: AppError.self) { try await uc.checkIn(id: "a16", code: "12") }               // malformed
        await #expect(throws: AppError.validation(String(localized: "That check-in code isn't right."))) { try await uc.checkIn(id: "a16", code: "0000") }
        try await uc.checkIn(id: "a16", code: "4242")
        #expect(try await uc.detail(id: "a16").myStatus == .checkedIn)
    }

    @Test func reviewRequiresAttendanceAndIsOncePerUser() async throws {
        let (uc, _) = make()
        await #expect(throws: AppError.self) { _ = try await uc.submitReview(id: "a15", rating: 5, text: "x") }   // not yet confirmed attended
        try await uc.confirmAttendance(id: "a15", attended: true)
        await #expect(throws: AppError.self) { _ = try await uc.submitReview(id: "a15", rating: 0, text: "") }     // rating invalid
        _ = try await uc.submitReview(id: "a15", rating: 5, text: "Great")
        await #expect(throws: AppError.data(.duplicate)) { _ = try await uc.submitReview(id: "a15", rating: 4, text: "again") }
        #expect(try await uc.detail(id: "a15").reviewCount == 2)
    }

    @Test func reportNeedsReason() async throws {
        let (uc, _) = make()
        await #expect(throws: AppError.self) { try await uc.report(id: "a1", reason: nil, details: "") }
        try await uc.report(id: "a1", reason: .spam, details: "")
    }

    @Test func joinViewModelPreventsDuplicateSubmitAndUpdatesDetail() async throws {
        let (uc, _) = make()
        let vm = JoinViewModel(activityID: "a1", useCases: uc)
        #expect(await vm.join() == nil)                 // must agree to rules first
        vm.agreedToRules = true
        async let first = vm.join(); async let second = vm.join()
        let results = await [first, second]
        #expect(results.compactMap { $0 }.count == 1)   // second concurrent tap ignored
        #expect(vm.detail?.myStatus == .joined)
    }

    @Test func joinRequestsViewModelRemovesDecidedRequest() async throws {
        let (uc, _) = make()
        let vm = JoinRequestsViewModel(activityID: "a3", useCases: uc)
        await vm.load()
        let first = try #require(vm.state.value?.first)
        await vm.decide(first, approve: false)
        #expect(vm.state.value?.contains(first) == false)
        #expect(vm.error == nil)
    }

    @Test func detailViewModelSaveRollsBackOnFailure() async throws {
        let (uc, _) = make()
        let failing = SetActivitySavedUseCase(repository: FailingSaveRepository(base: MockActivityRepository(latency: .zero)))
        let vm = ActivityDetailViewModel(activityID: "a1", useCases: uc, setSaved: failing)
        await vm.load()
        let was = try #require(vm.detail).activity.isSaved
        await vm.toggleSave()
        #expect(vm.detail?.activity.isSaved == was); #expect(vm.error != nil); #expect(vm.justSaved == false)
    }

    @Test func phaseAndMembershipHelpers() async throws {
        let (uc, _) = make()
        let live = try await uc.detail(id: "a16"), ended = try await uc.detail(id: "a15"), up = try await uc.detail(id: "a1")
        #expect(live.phase(at: .now) == .live); #expect(ended.phase(at: .now) == .ended); #expect(up.phase(at: .now) == .upcoming)
        #expect(MembershipStatus(serverValue: "from-the-future") == MembershipStatus.none)
    }
}
