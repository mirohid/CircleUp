import Foundation
import Testing
@testable import CircleUp

@MainActor
private struct PeopleEnv {
    let repo = MockPeopleRepository(latency: .zero)
    var uc: PeopleUseCases { .init(repository: repo) }
    func person(_ id: String) async throws -> PersonSummary { try await uc.profile(id: id).summary }
}

@MainActor
struct ConnectionTests {
    @Test func seededRelationshipsAreReflectedOnProfiles() async throws {
        let e = PeopleEnv()
        #expect(try await e.person("u1").connection == .connected)
        #expect(try await e.person("u5").connection.isReceived)
        #expect(try await e.person("p2").connection.isSent)
        #expect(try await e.person("p4").connection == .none)
        #expect(try await e.uc.profile(id: "u3").followsMe)
    }

    @Test func sendingARequestValidatesAndRejectsDuplicates() async throws {
        let e = PeopleEnv()
        let p4 = try await e.person("p4")
        await #expect(throws: AppError.self) { _ = try await e.uc.sendRequest(to: p4, message: String(repeating: "x", count: 201), idempotencyKey: "a") }
        let me = PersonSummary(id: "me", name: "You", headline: "", city: "", interests: [], mutualCount: 0, connection: .isSelf, isFollowing: false)
        await #expect(throws: AppError.self) { _ = try await e.uc.sendRequest(to: me, message: "", idempotencyKey: "b") }
        let state = try await e.uc.sendRequest(to: p4, message: "  Hello  ", idempotencyKey: "c")
        #expect(state.isSent)
        #expect(try await e.person("p4").connection.isSent)
        await #expect(throws: AppError.business(.connectionExists)) { _ = try await e.uc.sendRequest(to: p4, message: "", idempotencyKey: "d") }
        let u1 = try await e.person("u1")
        await #expect(throws: AppError.business(.connectionExists)) { _ = try await e.uc.sendRequest(to: u1, message: "", idempotencyKey: "e") }
    }

    @Test func retryWithSameKeyDoesNotDuplicate() async throws {
        let e = PeopleEnv()
        let p4 = try await e.person("p4")
        let before = try await e.uc.requests().sent.count
        _ = try await e.uc.sendRequest(to: p4, message: "", idempotencyKey: "same")
        _ = try await e.uc.sendRequest(to: p4, message: "", idempotencyKey: "same")          // network retry
        #expect(try await e.uc.requests().sent.count == before + 1)
    }

    @Test func requestingSomeoneWhoAlreadyAskedYouConnectsBoth() async throws {
        let e = PeopleEnv()
        let u5 = try await e.person("u5")
        #expect(try await e.uc.sendRequest(to: u5, message: "", idempotencyKey: "x") == .connected)
        #expect(try await e.uc.requests().received.isEmpty)
        #expect(try await e.person("u5").connection == .connected)
    }

    @Test func acceptDeclineAndCancel() async throws {
        let e = PeopleEnv()
        let reqs = try await e.uc.requests()
        try await e.uc.respond(requestID: reqs.received[0].id, accept: true)
        #expect(try await e.person("u5").connection == .connected)
        #expect(try await e.uc.list(.connections, offset: 0).items.contains { $0.id == "u5" })
        await #expect(throws: AppError.data(.notFound)) { try await e.uc.respond(requestID: reqs.received[0].id, accept: true) }    // already handled
        try await e.uc.cancelRequest(id: reqs.sent[0].id)
        #expect(try await e.person("p2").connection == .none)
        await #expect(throws: AppError.data(.notFound)) { try await e.uc.cancelRequest(id: reqs.sent[0].id) }
    }

    @Test func decliningLeavesNoConnection() async throws {
        let e = PeopleEnv()
        let r = try await e.uc.requests().received[0]
        try await e.uc.respond(requestID: r.id, accept: false)
        #expect(try await e.person("u5").connection == .none)
    }

    @Test func removingAConnection() async throws {
        let e = PeopleEnv()
        try await e.uc.removeConnection(try await e.person("u1"))
        #expect(try await e.person("u1").connection == .none)
        await #expect(throws: AppError.data(.notFound)) { try await e.uc.removeConnection(try await e.person("u1")) }
    }

    @Test func followToggleUpdatesCountsAndRejectsSelf() async throws {
        let e = PeopleEnv()
        let before = try await e.uc.profile(id: "p4")
        try await e.uc.setFollowing(true, person: before.summary)
        let after = try await e.uc.profile(id: "p4")
        #expect(after.summary.isFollowing && after.followerCount == before.followerCount + 1)
        #expect(try await e.uc.list(.followers(of: "p4"), offset: 0).items.count == after.followerCount - 1)   // the list excludes you; the count includes you
        let me = PersonSummary(id: "me", name: "You", headline: "", city: "", interests: [], mutualCount: 0, connection: .isSelf, isFollowing: false)
        await #expect(throws: AppError.self) { try await e.uc.setFollowing(true, person: me) }
    }
}

@MainActor
struct BlockAndPrivacyTests {
    @Test func blockingSeversEverythingAndHidesBothWays() async throws {
        let e = PeopleEnv()
        try await e.uc.block("u1")                                    // connection
        try await e.uc.block("u5")                                    // incoming request
        try await e.uc.block("p2")                                    // outgoing request
        try await e.uc.block("u3")                                    // follower
        await #expect(throws: AppError.data(.notFound)) { _ = try await e.uc.profile(id: "u1") }   // looks like they don't exist
        let found = try await e.uc.discover(query: "").items.map(\.id)
        #expect(!found.contains("u1") && !found.contains("u5") && !found.contains("p2"))
        #expect(try await e.uc.list(.connections, offset: 0).items.isEmpty)
        let reqs = try await e.uc.requests()
        #expect(reqs.received.isEmpty && reqs.sent.isEmpty)
        #expect(try await e.uc.list(.followers(of: "me"), offset: 0).items.contains { $0.id == "u3" } == false)
        #expect(try await e.uc.blockedUsers().count == 4)
    }

    @Test func cannotActOnBlockedUsersAndUnblockDoesNotRestoreRelationships() async throws {
        let e = PeopleEnv()
        let u1 = try await e.person("u1")
        try await e.uc.block("u1")
        await #expect(throws: AppError.self) { _ = try await e.uc.sendRequest(to: u1, message: "", idempotencyKey: "k") }
        await #expect(throws: AppError.data(.notFound)) { try await e.uc.setFollowing(true, person: u1) }
        try await e.uc.unblock("u1")
        #expect(try await e.person("u1").connection == .none)         // connection is gone for good
        #expect(try await e.uc.blockedUsers().isEmpty)
    }

    @Test func blockedUsersAreRemovedFromSuggestionsAndMutuals() async throws {
        let e = PeopleEnv()
        try await e.uc.block("p4"); try await e.uc.block("u3")
        #expect(!(try await e.uc.suggestions()).contains { $0.id == "p4" })
        #expect(!(try await e.uc.list(.mutuals(of: "u2"), offset: 0).items).contains { $0.id == "u3" })
    }

    @Test func selfAndUnknownTargetsAreRejected() async throws {
        let e = PeopleEnv()
        await #expect(throws: AppError.self) { try await e.uc.block("me") }
        await #expect(throws: AppError.data(.notFound)) { try await e.uc.block("nobody") }
        await #expect(throws: AppError.self) { try await e.uc.report(id: "me", reason: .spam, details: "") }
    }

    @Test func reportValidation() async throws {
        let e = PeopleEnv()
        await #expect(throws: AppError.self) { try await e.uc.report(id: "u1", reason: nil, details: "") }
        await #expect(throws: AppError.self) { try await e.uc.report(id: "u1", reason: .spam, details: String(repeating: "x", count: 501)) }
        try await e.uc.report(id: "u1", reason: .harassment, details: "rude")
        try await e.uc.report(id: "u1", reason: .harassment, details: "rude")            // double submit is a no-op
        #expect(await e.repo.reportedIDs == ["u1"])
    }

    @Test func reportWithBlockDoesBoth() async throws {
        let e = PeopleEnv()
        let vm = ReportUserViewModel(userID: "u1", useCases: e.uc)
        vm.reason = .spam; vm.alsoBlock = true
        #expect(await vm.send())
        #expect(await e.repo.reportedIDs.contains("u1"))
        #expect(try await e.uc.blockedUsers().map(\.id) == ["u1"])
    }
}

@MainActor
struct DiscoveryTests {
    @Test func searchMatchesNameInterestAndCityAndPages() async throws {
        let e = PeopleEnv()
        #expect(try await e.uc.discover(query: "marcus").items.map(\.id) == ["u2"])
        #expect(try await e.uc.discover(query: "music").items.allSatisfy { $0.interests.contains("Music") })
        #expect(try await e.uc.discover(query: "berkeley").items.allSatisfy { $0.city == "Berkeley" })
        #expect(try await e.uc.discover(query: "zzzz").items.isEmpty)
        let p1 = try await e.repo.discover(query: "", offset: 0, limit: 5)
        let p2 = try await e.repo.discover(query: "", offset: p1.nextOffset ?? 0, limit: 5)
        #expect(p1.items.count == 5 && Set(p1.items.map(\.id)).isDisjoint(with: p2.items.map(\.id)))
        await #expect(throws: AppError.self) { _ = try await e.uc.discover(query: String(repeating: "a", count: 61)) }
    }

    @Test func suggestionsExcludeConnectedAndPendingPeople() async throws {
        let e = PeopleEnv()
        let ids = try await e.uc.suggestions().map(\.id)
        #expect(!ids.contains("u1") && !ids.contains("u3") && !ids.contains("u5") && !ids.contains("p2") && !ids.contains("me"))
        #expect(ids.count <= 8)
    }

    @Test func countsAgreeWithLists() async throws {
        let e = PeopleEnv()
        for id in ["u2", "p3"] {
            let p = try await e.uc.profile(id: id)
            #expect(try await e.uc.list(.followers(of: id), offset: 0).items.count + (p.summary.isFollowing ? 1 : 0) == p.followerCount)
            #expect(try await e.uc.list(.following(of: id), offset: 0).items.count == p.followingCount)
            #expect(try await e.uc.list(.mutuals(of: id), offset: 0).items.count == p.summary.mutualCount)
        }
    }

    @Test func discoveryViewModelIgnoresStaleResponses() async throws {
        let e = PeopleEnv()
        let vm = PeopleDiscoveryViewModel(useCases: e.uc)
        await vm.load()
        #expect((vm.state.value?.count ?? 0) > 5)
        vm.query = "marcus"; await vm.load()
        #expect(vm.state.value?.map(\.id) == ["u2"])
        vm.query = "zzz"; await vm.load()
        if case .empty = vm.state {} else { Issue.record("expected empty state") }
    }
}

@MainActor
struct PeopleViewModelTests {
    @Test func sendRequestViewModelIsIdempotentAcrossRetries() async throws {
        let e = PeopleEnv()
        let vm = SendRequestViewModel(person: try await e.person("p4"), useCases: e.uc)
        let before = try await e.uc.requests().sent.count
        vm.message = "Hi!"
        #expect(await vm.send() != nil)
        #expect(await vm.send() != nil)                       // double tap / retry reuses the screen's key
        #expect(try await e.uc.requests().sent.count == before + 1)
        vm.message = String(repeating: "x", count: 201)
        #expect(await vm.send() == nil); #expect(vm.messageError != nil)
    }

    @Test func profileFollowRollsBackOnFailure() async throws {
        let e = PeopleEnv()
        let flaky = FailingFollowRepository(base: e.repo)
        let vm = UserProfileViewModel(userID: "p4", useCases: PeopleUseCases(repository: flaky))
        await vm.load()
        let before = try #require(vm.profile)
        await vm.toggleFollow()
        #expect(vm.profile?.summary.isFollowing == before.summary.isFollowing)
        #expect(vm.profile?.followerCount == before.followerCount)
        #expect(vm.error != nil)
    }

    @Test func profileActionsFollowTheRelationship() async throws {
        let e = PeopleEnv()
        let vm = UserProfileViewModel(userID: "u5", useCases: e.uc)
        await vm.load()
        guard case .requestReceived(let rid) = vm.profile?.summary.connection else { Issue.record("expected received"); return }
        await vm.respond(rid, accept: true)
        #expect(vm.profile?.summary.connection == .connected)
        await vm.removeConnection()
        #expect(vm.profile?.summary.connection == ConnectionState.none)
        let missing = UserProfileViewModel(userID: "ghost", useCases: e.uc)
        await missing.load(); #expect(missing.state.error == .data(.notFound))
    }

    @Test func requestsViewModelMovesRequestsAcrossTabs() async throws {
        let e = PeopleEnv()
        let vm = ConnectionRequestsViewModel(useCases: e.uc)
        await vm.load()
        #expect(vm.shown.count == 1)
        await vm.respond(vm.shown[0], accept: true)
        #expect(vm.shown.isEmpty)
        vm.tab = .sent; #expect(vm.shown.count == 1)
        await vm.cancel(vm.shown[0])
        if case .empty = vm.state {} else { Issue.record("expected empty state after clearing") }
    }

    @Test func suggestionsConnectMarksRequestedAndDismissRemoves() async throws {
        let e = PeopleEnv()
        let vm = SuggestedFriendsViewModel(useCases: e.uc)
        await vm.load()
        let first = try #require(vm.state.value?.first)
        await vm.connect(first)
        #expect(vm.state.value?.first { $0.id == first.id }?.connection.isSent == true)
        await vm.connect(first)                                           // already requested: no-op
        #expect(try await e.uc.requests().sent.filter { $0.person.id == first.id }.count == 1)
        vm.dismiss(first)
        #expect(vm.state.value?.contains { $0.id == first.id } != true)
    }

    @Test func connectionsListSearchAndRemoval() async throws {
        let e = PeopleEnv()
        let vm = PeopleListViewModel(kind: .connections, useCases: e.uc)
        await vm.load()
        #expect(vm.visible.count == 2)
        vm.query = "priya"; #expect(vm.visible.map(\.id) == ["u1"])
        vm.query = ""
        await vm.remove(vm.visible[0])
        #expect(vm.visible.count == 1)
        let followers = PeopleListViewModel(kind: .followers(of: "me"), useCases: e.uc)
        await followers.load(); await followers.remove(followers.visible[0])      // not allowed outside connections
        #expect(followers.visible.count == 2)
    }

    @Test func blockViewModelBlocks() async throws {
        let e = PeopleEnv()
        let vm = BlockUserViewModel(userID: "u2", useCases: e.uc)
        #expect(await vm.block())
        #expect(try await e.uc.blockedUsers().map(\.id) == ["u2"])
    }
}

struct FailingFollowRepository: PeopleRepository {
    let base: MockPeopleRepository
    func profile(id: String) async throws -> PersonProfile { try await base.profile(id: id) }
    func discover(query: String, offset: Int, limit: Int) async throws -> Page<PersonSummary> { try await base.discover(query: query, offset: offset, limit: limit) }
    func suggestions() async throws -> [PersonSummary] { try await base.suggestions() }
    func list(_ kind: PeopleListKind, offset: Int, limit: Int) async throws -> Page<PersonSummary> { try await base.list(kind, offset: offset, limit: limit) }
    func requests() async throws -> ConnectionRequests { try await base.requests() }
    func sendRequest(to id: String, message: String, idempotencyKey: String) async throws -> ConnectionState { try await base.sendRequest(to: id, message: message, idempotencyKey: idempotencyKey) }
    func cancelRequest(id: String) async throws { try await base.cancelRequest(id: id) }
    func respond(requestID: String, accept: Bool) async throws { try await base.respond(requestID: requestID, accept: accept) }
    func removeConnection(id: String) async throws { try await base.removeConnection(id: id) }
    func setFollowing(_ following: Bool, id: String) async throws { throw AppError.network(.timeout) }
    func block(id: String) async throws { try await base.block(id: id) }
    func unblock(id: String) async throws { try await base.unblock(id: id) }
    func blockedUsers() async throws -> [PersonSummary] { try await base.blockedUsers() }
    func report(id: String, reason: ReportReason, details: String) async throws { try await base.report(id: id, reason: reason, details: details) }
}

private extension ConnectionState {
    var isSent: Bool { if case .requestSent = self { true } else { false } }
    var isReceived: Bool { if case .requestReceived = self { true } else { false } }
}
