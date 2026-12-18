import Foundation
import Testing
@testable import CircleUp

@MainActor
private struct CircleEnv {
    let circles = MockCircleRepository(latency: .zero)
    let acts = MockActivityRepository(latency: .zero)
    let community: MockCircleCommunityRepository
    init() { community = MockCircleCommunityRepository(circles: circles, activities: acts, latency: .zero) }
    var uc: CircleUseCases { .init(details: community, feed: community, admin: community) }
    func creation() -> CircleCreationUseCases {
        .init(repository: circles, media: MockMediaUploadRepository(), drafts: FileDraftRepository(directory: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)))
    }
}

struct CircleDomainTests {
    @Test func unknownServerStatusDegradesToNone() {
        #expect(CircleMembershipStatus(serverValue: "superuser") == .none)
        #expect(CircleMembershipStatus(serverValue: "admin") == .admin)
        #expect(CircleMembershipStatus.moderator.canModerate && !CircleMembershipStatus.member.canModerate)
        #expect(CircleRole.admin > CircleRole.moderator && CircleRole.moderator > CircleRole.member)
    }
}

@MainActor
struct CircleAccessTests {
    @Test func joiningAnOpenCircleMakesYouAMemberAndUpdatesCounts() async throws {
        let e = CircleEnv()
        let before = try await e.uc.detail(id: "k4").summary.memberCount
        #expect(try await e.uc.join(id: "k3", message: "") == .requested)      // k3 requires approval
        #expect(try await e.uc.join(id: "k4", message: "") == .member)         // k4 open (invited too)
        #expect(try await e.uc.detail(id: "k4").myStatus == .member)
        #expect(try await e.uc.detail(id: "k4").summary.memberCount == before + 1)
        #expect(try await e.circles.circles().first { $0.id == "k4" }?.isMember == true)
    }

    @Test func doubleJoinAndDoubleRequestAreRejected() async throws {
        let e = CircleEnv()
        _ = try await e.uc.join(id: "k3", message: "hi")
        await #expect(throws: AppError.business(.alreadyRequested)) { _ = try await e.uc.join(id: "k3", message: "again") }
        await #expect(throws: AppError.business(.alreadyMember)) { _ = try await e.uc.join(id: "k2", message: "") }
        await #expect(throws: AppError.self) { _ = try await e.uc.join(id: "k5", message: String(repeating: "x", count: 301)) }
    }

    @Test func cancellingARequestAllowsRequestingAgain() async throws {
        let e = CircleEnv()
        _ = try await e.uc.join(id: "k3", message: "")
        try await e.uc.leave(id: "k3")
        #expect(try await e.uc.detail(id: "k3").myStatus == .none)
        #expect(try await e.uc.join(id: "k3", message: "") == .requested)
    }

    @Test func privateCircleContentIsHiddenFromNonMembers() async throws {
        let e = CircleEnv()
        let d = try await e.uc.detail(id: "k5")
        #expect(d.isPrivate && !d.contentVisible)
        await #expect(throws: AppError.business(.permissionDenied)) { _ = try await e.uc.feedPage(circleID: "k5", kind: nil) }
        await #expect(throws: AppError.business(.permissionDenied)) { _ = try await e.uc.members(id: "k5") }
        await #expect(throws: AppError.business(.permissionDenied)) { _ = try await e.uc.activities(id: "k5") }
        await #expect(throws: AppError.business(.permissionDenied)) { _ = try await e.uc.post(id: "k5-p1") }
    }

    @Test func nonMembersCannotInteractInPublicCircles() async throws {
        let e = CircleEnv()
        let page = try await e.uc.feedPage(circleID: "k3", kind: nil)          // public: readable
        let post = try #require(page.items.first)
        await #expect(throws: AppError.business(.permissionDenied)) { _ = try await e.uc.setLiked(true, post: post) }
        await #expect(throws: AppError.business(.permissionDenied)) { _ = try await e.uc.addComment(postID: post.id, body: "hi", parentID: nil, idempotencyKey: "k") }
        let poll = try #require(try await e.uc.feedPage(circleID: "k3", kind: .poll).items.first)
        await #expect(throws: AppError.business(.permissionDenied)) { _ = try await e.uc.vote(post: poll, optionID: "o1") }
    }

    @Test func invitationAcceptAndDecline() async throws {
        let e = CircleEnv()
        let inv = try #require(try await e.uc.invitations().first)
        #expect(inv.circle.id == "k4")
        try await e.uc.respond(inv, accept: true)
        #expect(try await e.uc.detail(id: "k4").myStatus == .member)
        #expect(try await e.uc.invitations().isEmpty)
    }
}

@MainActor
struct CircleFeedTests {
    @Test func pinnedAnnouncementsComeFirstAndFilterWorks() async throws {
        let e = CircleEnv()
        let all = try await e.uc.feedPage(circleID: "k2", kind: nil).items
        #expect(all.first?.kind == .announcement && all.first?.isPinned == true)
        #expect(try await e.uc.feedPage(circleID: "k2", kind: .poll).items.allSatisfy { $0.kind == .poll })
    }

    @Test func pollVotesChangeAndRetract() async throws {
        let e = CircleEnv()
        let poll = try #require(try await e.uc.feedPage(circleID: "k2", kind: .poll).items.first)
        let base = try #require(poll.poll).totalVotes
        var p = try await e.uc.vote(post: poll, optionID: "o1")
        #expect(p.poll?.totalVotes == base + 1 && p.poll?.myVoteID == "o1")
        p = try await e.uc.vote(post: p, optionID: "o2")                        // change vote: total unchanged
        #expect(p.poll?.totalVotes == base + 1 && p.poll?.myVoteID == "o2")
        p = try await e.uc.vote(post: p, optionID: "o2")                        // tap again: retract
        #expect(p.poll?.totalVotes == base && p.poll?.myVoteID == nil)
        await #expect(throws: AppError.data(.notFound)) { _ = try await e.uc.vote(post: p, optionID: "bogus") }
    }

    @Test func commentsValidateAndAreIdempotent() async throws {
        let e = CircleEnv()
        let post = try #require(try await e.uc.feedPage(circleID: "k2", kind: .post).items.first)
        await #expect(throws: AppError.self) { _ = try await e.uc.addComment(postID: post.id, body: "  ", parentID: nil, idempotencyKey: "a") }
        await #expect(throws: AppError.self) { _ = try await e.uc.addComment(postID: post.id, body: String(repeating: "x", count: 501), parentID: nil, idempotencyKey: "b") }
        let c1 = try await e.uc.addComment(postID: post.id, body: "Nice!", parentID: nil, idempotencyKey: "same")
        let c2 = try await e.uc.addComment(postID: post.id, body: "Nice!", parentID: nil, idempotencyKey: "same")   // retry
        #expect(c1.id == c2.id)
        #expect(try await e.uc.comments(postID: post.id).filter { $0.body == "Nice!" }.count == 1)
        #expect(try await e.uc.post(id: post.id).commentCount == post.commentCount + 1)
    }

    @Test func commentsViewModelKeepsDraftOnFailureAndClearsOnSuccess() async throws {
        let e = CircleEnv()
        let post = try #require(try await e.uc.feedPage(circleID: "k2", kind: .post).items.first)
        let vm = CommentsViewModel(postID: post.id, circleID: "k2", useCases: e.uc)
        await vm.load()
        vm.draft = "Count me in"; await vm.send()
        #expect(vm.draft.isEmpty && vm.state.value?.contains { $0.body == "Count me in" } == true)
        // a non-member's comment fails and the text stays so nothing is lost
        let outsider = CommentsViewModel(postID: "k3-p3", circleID: "k3", useCases: e.uc)
        outsider.draft = "hello"; await outsider.send()
        #expect(outsider.error == .business(.permissionDenied)); #expect(outsider.draft == "hello")
    }

    @Test func threadingPlacesRepliesUnderTheirParent() async throws {
        let e = CircleEnv()
        let vm = CommentsViewModel(postID: "k2-p1", circleID: "k2", useCases: e.uc)
        await vm.load()
        let t = vm.threaded
        #expect(t.count == 2 && !t[0].isReply && t[1].isReply && t[1].comment.parentID == t[0].comment.id)
    }

    @Test func likeRollsBackWhenServerFails() async throws {
        let e = CircleEnv()
        let flaky = FailingLikeFeed(base: e.community)
        let vm = CircleFeedViewModel(circleID: "k2", useCases: CircleUseCases(details: e.community, feed: flaky, admin: e.community))
        await vm.load()
        let post = try #require(vm.state.value?.first { !$0.likedByMe })
        await vm.toggleLike(post)
        let after = try #require(vm.state.value?.first { $0.id == post.id })
        #expect(!after.likedByMe && after.likeCount == post.likeCount)           // rolled back
        #expect(vm.error != nil)
    }

    @Test func likeToggleIsReflectedByServer() async throws {
        let e = CircleEnv()
        let vm = CircleFeedViewModel(circleID: "k2", useCases: e.uc)
        await vm.load()
        let post = try #require(vm.state.value?.first)
        await vm.toggleLike(post)
        #expect(vm.state.value?.first { $0.id == post.id }?.likedByMe == true)
        #expect(try await e.uc.post(id: post.id).likeCount == post.likeCount + 1)
    }

    @Test func publishedPostAppearsInTheCircleFeed() async throws {
        let e = CircleEnv()
        let posts = PostUseCases(repository: MockPostRepository(circles: e.circles, community: e.community), media: MockMediaUploadRepository())
        var d = PostDraft(circleID: "k2"); d.body = "Fresh post from Create"
        _ = try await posts.publish(d, idempotencyKey: UUID().uuidString)
        #expect(try await e.uc.feedPage(circleID: "k2", kind: nil).items.contains { $0.body == "Fresh post from Create" })
    }
}

@MainActor
struct CircleModerationTests {
    @Test func onlyModeratorsSeeReportsRequestsAndLog() async throws {
        let e = CircleEnv()
        for call in [{ _ = try await e.uc.reports(circleID: "k2") }, { _ = try await e.uc.joinRequests(circleID: "k2") }, { _ = try await e.uc.moderationLog(circleID: "k2") }] as [() async throws -> Void] {
            await #expect(throws: AppError.business(.permissionDenied)) { try await call() }
        }
        #expect(try await e.uc.reports(circleID: "k1").count == 2)
    }

    @Test func hidingReportedContentResolvesLogsAndHidesFromMembers() async throws {
        let e = CircleEnv()
        let report = try #require(try await e.uc.reports(circleID: "k1").first { $0.target == .post("k1-p3") })
        try await e.uc.resolve(report, action: .hideContent)
        #expect(try await e.uc.reports(circleID: "k1").first { $0.id == report.id }?.status == .resolved)
        #expect(try await e.uc.moderationLog(circleID: "k1").first?.action == .hideContent)
        #expect(try await e.uc.post(id: "k1-p3").isHidden)                      // moderators still see it, flagged
        await #expect(throws: AppError.self) { _ = try await e.uc.resolve(report, action: .removeMember) }   // not a valid report action
    }

    @Test func reportingValidatesAndDeduplicates() async throws {
        let e = CircleEnv()
        await #expect(throws: AppError.self) { try await e.uc.report(target: .post("k1-p1"), circleID: "k1", reason: nil, details: "") }
        await #expect(throws: AppError.self) { try await e.uc.report(target: .member("me"), circleID: "k1", reason: .spam, details: "") }
        let before = try await e.uc.reports(circleID: "k1").count
        try await e.uc.report(target: .post("k1-p1"), circleID: "k1", reason: .spam, details: "")
        try await e.uc.report(target: .post("k1-p1"), circleID: "k1", reason: .spam, details: "")   // double tap
        #expect(try await e.uc.reports(circleID: "k1").count == before + 1)
        await #expect(throws: AppError.business(.permissionDenied)) { try await e.uc.report(target: .post("k3-p1"), circleID: "k3", reason: .spam, details: "") }
    }

    @Test func approvingARequestAddsAMemberAndDecliningDoesNot() async throws {
        let e = CircleEnv()
        let before = try await e.uc.detail(id: "k1").summary.memberCount
        let reqs = try await e.uc.joinRequests(circleID: "k1")
        try await e.uc.decide(circleID: "k1", requestID: reqs[0].id, approve: true)
        try await e.uc.decide(circleID: "k1", requestID: reqs[1].id, approve: false)
        #expect(try await e.uc.joinRequests(circleID: "k1").isEmpty)
        #expect(try await e.uc.detail(id: "k1").summary.memberCount == before + 1)
        await #expect(throws: AppError.data(.notFound)) { try await e.uc.decide(circleID: "k1", requestID: reqs[0].id, approve: true) }   // already handled
    }

    @Test func roleChangesAreAdminOnlyAndNeverSelfService() async throws {
        let e = CircleEnv()
        let members = try await e.uc.members(id: "k1").items
        let other = try #require(members.first { !$0.isCurrentUser && $0.role == .member })
        let me = try #require(members.first { $0.isCurrentUser })
        try await e.uc.setRole(circleID: "k1", member: other, role: .moderator)
        #expect(try await e.uc.members(id: "k1").items.first { $0.id == other.id }?.role == .moderator)
        await #expect(throws: AppError.self) { try await e.uc.setRole(circleID: "k1", member: me, role: .member) }
        // plain member of k2 can't promote anyone
        let k2member = try #require(try await e.uc.members(id: "k2").items.first { !$0.isCurrentUser })
        await #expect(throws: AppError.business(.permissionDenied)) { try await e.uc.setRole(circleID: "k2", member: k2member, role: .admin) }
    }

    @Test func removingAMemberUpdatesCountAndPermissionsAreEnforced() async throws {
        let e = CircleEnv()
        let before = try await e.uc.detail(id: "k1").summary.memberCount
        let victim = try #require(try await e.uc.members(id: "k1").items.first { !$0.isCurrentUser && $0.role == .member })
        try await e.uc.removeMember(circleID: "k1", member: victim)
        #expect(try await e.uc.detail(id: "k1").summary.memberCount == before - 1)
        #expect(!(try await e.uc.members(id: "k1").items.contains { $0.id == victim.id }))
        let k2member = try #require(try await e.uc.members(id: "k2").items.first { !$0.isCurrentUser })
        await #expect(throws: AppError.business(.permissionDenied)) { try await e.uc.removeMember(circleID: "k2", member: k2member) }
    }

    @Test func membersViewModelPermissionsMirrorRoles() async throws {
        let e = CircleEnv()
        let admin = MembersViewModel(circleID: "k1", myStatus: .admin, useCases: e.uc)
        let mod = MembersViewModel(circleID: "k1", myStatus: .moderator, useCases: e.uc)
        let member = MembersViewModel(circleID: "k2", myStatus: .member, useCases: e.uc)
        let m = CircleMember(id: "x", name: "X", role: .member, joinedAt: .now, bio: "", interests: [])
        let a = CircleMember(id: "y", name: "Y", role: .admin, joinedAt: .now, bio: "", interests: [])
        let me = CircleMember(id: "me", name: "You", role: .admin, joinedAt: .now, bio: "", interests: [], isCurrentUser: true)
        #expect(admin.canRemove(m) && admin.canRemove(a) && !admin.canRemove(me))
        #expect(mod.canRemove(m) && !mod.canRemove(a) && !mod.canChangeRole(m))
        #expect(!member.canRemove(m) && !member.canChangeRole(m))
        #expect(admin.canChangeRole(m) && !admin.canChangeRole(me))
    }

    @Test func settingsAreAdminOnlyAndChangeVisibility() async throws {
        let e = CircleEnv()
        var s = try await e.uc.detail(id: "k1").settings
        s.requiresApproval = true; s.postingPolicy = .moderatorsAndAdmins
        try await e.uc.updateSettings(circleID: "k1", s)
        let after = try await e.uc.detail(id: "k1")
        #expect(after.requiresApproval && after.settings.postingPolicy == .moderatorsAndAdmins)
        await #expect(throws: AppError.business(.permissionDenied)) { try await e.uc.updateSettings(circleID: "k2", s) }
        try await e.uc.setNotifications(id: "k2", enabled: false)
        #expect(try await e.uc.detail(id: "k2").settings.notificationsEnabled == false)
    }
}

@MainActor
struct CircleLifecycleTests {
    @Test func leavingUpdatesMembershipAndRejoinWorks() async throws {
        let e = CircleEnv()
        let before = try await e.uc.detail(id: "k2").summary.memberCount
        try await e.uc.leave(id: "k2")
        let d = try await e.uc.detail(id: "k2")
        #expect(d.myStatus == .none && d.summary.memberCount == before - 1)
        #expect(try await e.circles.circles().first { $0.id == "k2" }?.isMember == false)
        await #expect(throws: AppError.business(.permissionDenied)) { try await e.uc.leave(id: "k2") }     // not a member any more
    }

    @Test func lastAdminCannotAbandonACircle() async throws {
        let e = CircleEnv()
        var draft = CircleDraft(); draft.name = "Solo Circle"; draft.summary = "A brand new Circle just for me."
        let id = try await e.creation().publish(draft, idempotencyKey: UUID().uuidString)
        let vm = LeaveCircleViewModel(circleID: id, useCases: e.uc)
        #expect(await vm.leave() == false)
        #expect(vm.error != nil)
        #expect(try await e.uc.detail(id: id).myStatus == .admin)
    }

    @Test func newlyCreatedCircleStartsEmptyAndIsAdminOwned() async throws {
        let e = CircleEnv()
        var draft = CircleDraft(); draft.name = "Fresh Start"; draft.summary = "Nothing here yet, in a good way."; draft.rules = ["Be kind"]
        let id = try await e.creation().publish(draft, idempotencyKey: UUID().uuidString)
        let d = try await e.uc.detail(id: id)
        #expect(d.myStatus == .admin && d.rules == ["Be kind"])
        #expect(try await e.uc.feedPage(circleID: id, kind: nil).items.isEmpty)
        #expect(try await e.uc.members(id: id).items.map(\.name) == ["You"])
    }

    @Test func invitingValidatesAndRespectsPrivacy() async throws {
        let e = CircleEnv()
        await #expect(throws: AppError.self) { try await e.uc.invite(circleID: "k2", people: []) }
        await #expect(throws: AppError.self) { try await e.uc.invite(circleID: "k2", people: Set((0..<51).map(String.init))) }
        let people = try await e.uc.invitablePeople(circleID: "k2", query: "")
        #expect(!people.isEmpty)
        try await e.uc.invite(circleID: "k2", people: [people[0].id])
        #expect(!(try await e.uc.invitablePeople(circleID: "k2", query: "")).contains { $0.id == people[0].id })     // no duplicate invites
        #expect(try await e.uc.invitablePeople(circleID: "k2", query: "zzz").isEmpty)
        await #expect(throws: AppError.business(.permissionDenied)) { _ = try await e.uc.invitablePeople(circleID: "k3", query: "") }
    }

    @Test func detailViewModelJoinFlows() async throws {
        let e = CircleEnv()
        let open = CircleDetailViewModel(circleID: "k4", useCases: e.uc)
        await open.load()
        #expect(open.status == .invited && !open.needsRequest)
        await open.respondToInvite(accept: true)
        #expect(open.status == .member)
        let gated = CircleDetailViewModel(circleID: "k3", useCases: e.uc)
        await gated.load()
        #expect(gated.needsRequest)
        await gated.joinOpen()                                                   // must not bypass approval
        #expect(gated.status == .none)
        let req = CircleJoinRequestViewModel(circleID: "k3", useCases: e.uc)
        req.message = String(repeating: "x", count: 301)
        #expect(await req.send() == nil)
        req.message = "Hello"
        #expect(await req.send() == .requested)
    }

    @Test func moderationViewModelLoadsAndResolves() async throws {
        let e = CircleEnv()
        let vm = ModerationViewModel(circleID: "k1", useCases: e.uc)
        await vm.load()
        #expect(vm.visibleReports.count == 2)
        await vm.resolve(vm.visibleReports[0], hide: false)
        #expect(vm.visibleReports.count == 1)
        vm.showResolved = true; #expect(vm.visibleReports.count == 2)
        let denied = ModerationViewModel(circleID: "k2", useCases: e.uc)
        await denied.load()
        #expect(denied.reports.error == .business(.permissionDenied))
    }
}

/// Feed whose like call always fails — exercises the optimistic-update rollback.
struct FailingLikeFeed: CircleFeedRepository {
    let base: MockCircleCommunityRepository
    func feed(circleID: String, kind: PostDraft.Kind?, offset: Int, limit: Int) async throws -> Page<CirclePost> { try await base.feed(circleID: circleID, kind: kind, offset: offset, limit: limit) }
    func post(id: String) async throws -> CirclePost { try await base.post(id: id) }
    func comments(postID: String) async throws -> [PostComment] { try await base.comments(postID: postID) }
    func addComment(postID: String, body: String, parentID: String?, idempotencyKey: String) async throws -> PostComment { try await base.addComment(postID: postID, body: body, parentID: parentID, idempotencyKey: idempotencyKey) }
    func setPostLiked(_ liked: Bool, postID: String) async throws -> CirclePost { throw AppError.network(.timeout) }
    func setCommentLiked(_ liked: Bool, commentID: String) async throws -> PostComment { throw AppError.network(.timeout) }
    func vote(postID: String, optionID: String) async throws -> CirclePost { try await base.vote(postID: postID, optionID: optionID) }
    func report(target: ReportTarget, circleID: String, reason: ReportReason, details: String) async throws { try await base.report(target: target, circleID: circleID, reason: reason, details: details) }
}
