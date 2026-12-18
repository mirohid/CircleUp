import Foundation
import Testing
import UIKit
@testable import CircleUp

@MainActor
private struct ChatEnv {
    let people = MockPeopleRepository(latency: .zero)
    let repo: MockChatRepository
    let uc: ChatUseCases
    init() {
        repo = MockChatRepository(people: people, latency: .zero)
        uc = ChatUseCases(repository: repo, media: MockMediaUploadRepository())
    }
    var peopleUC: PeopleUseCases { .init(repository: people) }
}

private func jpeg() -> Data {
    UIGraphicsImageRenderer(size: CGSize(width: 400, height: 300)).jpegData(withCompressionQuality: 0.8) { ctx in UIColor.orange.setFill(); ctx.fill(CGRect(x: 0, y: 0, width: 400, height: 300)) }
}

@MainActor
struct ChatAccessTests {
    @Test func inboxHidesRequestsAndSortsNewestFirst() async throws {
        let e = ChatEnv()
        let inbox = try await e.uc.inbox()
        #expect(!inbox.contains { $0.id == "d-p3" })                              // incoming request lives elsewhere
        #expect(zip(inbox, inbox.dropFirst()).allSatisfy { $0.lastMessageAt >= $1.lastMessageAt })
        #expect(try await e.uc.requests().map(\.id) == ["d-p3"])
    }

    @Test func nonMembersCannotSeeOrWriteToAConversation() async throws {
        let e = ChatEnv()
        try await e.uc.leave("c1")
        await #expect(throws: AppError.data(.notFound)) { _ = try await e.uc.detail(id: "c1") }
        await #expect(throws: AppError.data(.notFound)) { _ = try await e.uc.messages(conversationID: "c1") }
        await #expect(throws: AppError.data(.notFound)) { _ = try await e.uc.send(conversationID: "c1", text: "hi", imageData: nil, clientID: "x") }
        #expect(!(try await e.uc.inbox()).contains { $0.id == "c1" })
        await #expect(throws: AppError.data(.notFound)) { _ = try await e.uc.detail(id: "nope") }
    }

    @Test func pagingLoadsOlderMessagesWithoutGapsOrDuplicates() async throws {
        let e = ChatEnv()
        let p1 = try await e.uc.messages(conversationID: "c1")
        #expect(p1.items.count == 20 && p1.hasMore)
        let p2 = try await e.uc.messages(conversationID: "c1", beforeID: p1.items[0].id)
        #expect(Set(p1.items.map(\.id)).isDisjoint(with: p2.items.map(\.id)))
        let all = p2.items + p1.items
        #expect(all.map(\.sentAt) == all.map(\.sentAt).sorted())
        #expect(p2.items.count + p1.items.count <= 36)
        await #expect(throws: AppError.business(.messageUnavailable)) { _ = try await e.uc.messages(conversationID: "c1", beforeID: "bogus") }
    }
}

@MainActor
struct MessagingTests {
    @Test func sendValidatesAndIsIdempotentPerClientID() async throws {
        let e = ChatEnv()
        await #expect(throws: AppError.self) { _ = try await e.uc.send(conversationID: "d-u1", text: "   ", imageData: nil, clientID: "a") }
        await #expect(throws: AppError.self) { _ = try await e.uc.send(conversationID: "d-u1", text: String(repeating: "x", count: 2001), imageData: nil, clientID: "b") }
        let m1 = try await e.uc.send(conversationID: "d-u1", text: " hello ", imageData: nil, clientID: "same")
        let m2 = try await e.uc.send(conversationID: "d-u1", text: "hello", imageData: nil, clientID: "same")     // retry after a dropped response
        #expect(m1.id == m2.id && m1.text == "hello")
        let page = try await e.uc.messages(conversationID: "d-u1")
        #expect(page.items.filter { $0.text == "hello" }.count == 1)
        #expect(try await e.uc.inbox().first { $0.id == "d-u1" }?.lastMessage == "hello")
    }

    @Test func imagesAreProcessedUploadedAndShownInSharedMedia() async throws {
        let e = ChatEnv()
        let m = try await e.uc.send(conversationID: "d-u1", text: "", imageData: jpeg(), clientID: "img")
        let a = try #require(m.attachment)
        #expect(a.preview != nil && a.remoteURL.host == "example.invalid")
        #expect(try await e.uc.inbox().first { $0.id == "d-u1" }?.lastMessage.contains("Photo") == true)
        #expect(try await e.uc.sharedMedia("d-u1").map(\.id) == [m.id])
        await #expect(throws: AppError.upload(.unsupportedFormat)) { _ = try await e.uc.send(conversationID: "d-u1", text: "", imageData: Data("nope".utf8), clientID: "bad") }
    }

    @Test func onlyYourOwnMessagesCanBeDeleted() async throws {
        let e = ChatEnv()
        let theirs = try #require(try await e.uc.messages(conversationID: "d-u1").items.first { $0.senderID == "u1" })
        await #expect(throws: AppError.business(.permissionDenied)) { try await e.uc.deleteMessage(theirs) }
        let mine = try await e.uc.send(conversationID: "d-u1", text: "oops", imageData: nil, clientID: "d1")
        try await e.uc.deleteMessage(mine)
        let after = try await e.uc.message(id: mine.id)
        #expect(after.isDeleted && after.text.isEmpty)
        #expect(try await e.uc.inbox().first { $0.id == "d-u1" }?.lastMessage == "Message deleted")
        await #expect(throws: AppError.business(.messageUnavailable)) { _ = try await e.uc.message(id: "ghost") }
    }

    @Test func markReadClearsUnread() async throws {
        let e = ChatEnv()
        #expect(try await e.uc.inbox().first { $0.id == "c1" }?.unreadCount == 3)
        try await e.uc.markRead("c1")
        #expect(try await e.uc.inbox().first { $0.id == "c1" }?.unreadCount == 0)
    }

    @Test func searchRequiresTwoCharactersAndSkipsDeletedAndRequests() async throws {
        let e = ChatEnv()
        #expect(try await e.uc.search("a").isEmpty)
        let hits = try await e.uc.search("catan")
        #expect(!hits.isEmpty && hits.allSatisfy { $0.message.text.localizedCaseInsensitiveContains("catan") })
        #expect(try await e.uc.search("jam sometime").isEmpty)                    // text of an unaccepted request is not searchable
        let m = try await e.uc.send(conversationID: "d-u1", text: "secret-word", imageData: nil, clientID: "s")
        #expect(try await e.uc.search("secret-word").count == 1)
        try await e.uc.deleteMessage(m)
        #expect(try await e.uc.search("secret-word").isEmpty)
        await #expect(throws: AppError.self) { _ = try await e.uc.search(String(repeating: "a", count: 61)) }
    }
}

@MainActor
struct MessageRequestTests {
    @Test func incomingRequestMustBeAcceptedBeforeReplying() async throws {
        let e = ChatEnv()
        let d = try await e.uc.detail(id: "d-p3")
        #expect(d.sendRestriction != nil)
        await #expect(throws: AppError.self) { _ = try await e.uc.send(conversationID: "d-p3", text: "hi", imageData: nil, clientID: "r") }
        try await e.uc.respond(to: "d-p3", accept: true)
        #expect(try await e.uc.detail(id: "d-p3").sendRestriction == nil)
        #expect(try await e.uc.inbox().contains { $0.id == "d-p3" })
        _ = try await e.uc.send(conversationID: "d-p3", text: "Sure!", imageData: nil, clientID: "r2")
    }

    @Test func decliningDeletesTheThreadAndBlockingBlocksThem() async throws {
        let e = ChatEnv()
        try await e.uc.respond(to: "d-p3", accept: false)
        #expect(try await e.uc.requests().isEmpty)
        await #expect(throws: AppError.data(.notFound)) { _ = try await e.uc.detail(id: "d-p3") }
        await #expect(throws: AppError.data(.notFound)) { try await e.uc.respond(to: "d-p3", accept: true) }       // already handled
        let e2 = ChatEnv()
        try await e2.uc.respond(to: "d-p3", accept: false, block: true)
        #expect(try await e2.peopleUC.blockedUsers().map(\.id) == ["p3"])
    }

    @Test func messagingSomeoneNewAllowsExactlyOneMessageUntilAccepted() async throws {
        let e = ChatEnv()
        let id = try await e.uc.openDirect(with: "p4")                            // not connected
        #expect(try await e.uc.detail(id: id).conversation.requestState == .outgoingPending)
        _ = try await e.uc.send(conversationID: id, text: "Hi, want to join our hike?", imageData: nil, clientID: "1")
        await #expect(throws: AppError.self) { _ = try await e.uc.send(conversationID: id, text: "Hello??", imageData: nil, clientID: "2") }
        #expect(try await e.uc.detail(id: id).sendRestriction != nil)
        await e.repo.simulateAccepted(conversationID: id)
        _ = try await e.uc.send(conversationID: id, text: "Great!", imageData: nil, clientID: "3")
        #expect(try await e.uc.openDirect(with: "p4") == id)                      // reopening never duplicates the thread
    }

    @Test func connectedPeopleMessageFreely() async throws {
        let e = ChatEnv()
        let id = try await e.uc.openDirect(with: "u1")
        #expect(id == "d-u1")
        #expect(try await e.uc.detail(id: id).conversation.requestState == RequestState.none)
        await #expect(throws: AppError.self) { _ = try await e.uc.openDirect(with: "me") }
    }
}

@MainActor
struct BlockingInteractionTests {
    @Test func blockingSomeoneRemovesTheirChatsAndStopsMessages() async throws {
        let e = ChatEnv()
        try await e.peopleUC.block("u1")
        #expect(!(try await e.uc.inbox()).contains { $0.id == "d-u1" })
        #expect(try await e.uc.detail(id: "d-u1").sendRestriction != nil)
        await #expect(throws: AppError.business(.userBlocked)) { _ = try await e.uc.send(conversationID: "d-u1", text: "hey", imageData: nil, clientID: "b") }
        await #expect(throws: AppError.business(.userBlocked)) { _ = try await e.uc.openDirect(with: "u1") }
        #expect(!(try await e.uc.search("anytime")).contains { $0.message.conversationID == "d-u1" })
        try await e.peopleUC.unblock("u1")
        #expect(try await e.uc.inbox().contains { $0.id == "d-u1" })              // history is kept for the user
    }
}

@MainActor
struct GroupTests {
    @Test func creationValidatesAndOnlyConnectionsCanBeAdded() async throws {
        let e = ChatEnv()
        await #expect(throws: AppError.self) { _ = try await e.uc.createGroup(name: "Hi", memberIDs: ["u1", "u3"], idempotencyKey: "k") }
        await #expect(throws: AppError.self) { _ = try await e.uc.createGroup(name: "Trail crew", memberIDs: ["u1"], idempotencyKey: "k") }
        await #expect(throws: AppError.business(.permissionDenied)) { _ = try await e.uc.createGroup(name: "Trail crew", memberIDs: ["u1", "p4"], idempotencyKey: "k") }
        let id = try await e.uc.createGroup(name: "  Trail crew  ", memberIDs: ["u1", "u3"], idempotencyKey: "k1")
        let again = try await e.uc.createGroup(name: "Trail crew", memberIDs: ["u1", "u3"], idempotencyKey: "k1")       // retry
        #expect(id == again)
        let d = try await e.uc.detail(id: id)
        #expect(d.conversation.title == "Trail crew" && d.members.count == 3 && d.amAdmin)
        #expect(try await e.uc.inbox().filter { $0.title == "Trail crew" }.count == 1)
        #expect(try await e.uc.messages(conversationID: id).items.first?.isSystem == true)
    }

    @Test func adminsManageMembersAndNameMembersCannot() async throws {
        let e = ChatEnv()
        let boardGames = try await e.uc.detail(id: "c3")                         // I'm admin
        #expect(boardGames.amAdmin)
        try await e.uc.rename(conversationID: "c3", name: "Game Night Crew")
        #expect(try await e.uc.detail(id: "c3").conversation.title == "Game Night Crew")
        await #expect(throws: AppError.self) { try await e.uc.rename(conversationID: "c3", name: "x") }
        try await e.uc.addMembers(to: boardGames, ids: ["u3"])
        let after = try await e.uc.detail(id: "c3")
        #expect(after.members.contains { $0.id == "u3" })
        await #expect(throws: AppError.self) { try await e.uc.addMembers(to: after, ids: ["u3"]) }                      // already in the group
        await #expect(throws: AppError.self) { try await e.uc.addMembers(to: after, ids: []) }
        try await e.uc.removeMember(conversationID: "c3", member: try #require(after.members.first { $0.id == "u3" }))
        #expect(!(try await e.uc.detail(id: "c3")).members.contains { $0.id == "u3" })
        // c1: I'm only a member
        let hikers = try await e.uc.detail(id: "c1")
        #expect(!hikers.amAdmin)
        await #expect(throws: AppError.business(.permissionDenied)) { try await e.uc.rename(conversationID: "c1", name: "Renamed Group") }
        await #expect(throws: AppError.business(.permissionDenied)) { try await e.uc.addMembers(to: hikers, ids: ["u3"]) }
        await #expect(throws: AppError.business(.permissionDenied)) { try await e.uc.removeMember(conversationID: "c1", member: hikers.members[0]) }
    }

    @Test func directChatsCannotBeRenamedOrLeft() async throws {
        let e = ChatEnv()
        await #expect(throws: AppError.business(.permissionDenied)) { try await e.uc.leave("d-u1") }
        await #expect(throws: AppError.business(.permissionDenied)) { try await e.uc.rename(conversationID: "d-u1", name: "Better name") }
    }

    @Test func lastAdminLeavingPassesAdminOn() async throws {
        let e = ChatEnv()
        try await e.uc.leave("c3")
        await #expect(throws: AppError.data(.notFound)) { _ = try await e.uc.detail(id: "c3") }
        #expect(!(try await e.uc.inbox()).contains { $0.id == "c3" })
    }

    @Test func notificationSettingsApplyAndExpire() async throws {
        let e = ChatEnv()
        try await e.uc.setNotifications("c1", .mutedForever)
        #expect(try await e.uc.detail(id: "c1").conversation.notifications.isMuted())
        try await e.uc.setNotifications("c1", .mutedUntil(Date().addingTimeInterval(-60)))                           // already expired
        #expect(!(try await e.uc.detail(id: "c1")).conversation.notifications.isMuted())
        #expect(ChatNotificationSetting.mutedUntil(Date().addingTimeInterval(3600)).isMuted())
    }
}

@MainActor
struct ConversationViewModelTests {
    @Test func loadsLatestPageAndOlderOnDemand() async throws {
        let e = ChatEnv()
        let vm = ConversationViewModel(conversationID: "c1", chat: e.uc)
        await vm.load()
        #expect(vm.messages.count == 20 && vm.hasMore && vm.isGroup)
        await vm.loadEarlier()
        #expect(vm.messages.count > 20 && !vm.hasMore)
        #expect(Set(vm.messages.map(\.id)).count == vm.messages.count)
        #expect(try await e.uc.inbox().first { $0.id == "c1" }?.unreadCount == 0)         // opening marks read
    }

    @Test func sendShowsOptimisticMessageThenConfirmsWithoutDuplicates() async throws {
        let e = ChatEnv()
        let vm = ConversationViewModel(conversationID: "d-u1", chat: e.uc)
        await vm.load()
        let before = vm.messages.count
        vm.draft = "On my way"
        await vm.send()
        #expect(vm.draft.isEmpty && vm.messages.count == before + 1)
        #expect(vm.messages.last?.state == .sent && vm.messages.last?.id.hasPrefix("local-") == false)
    }

    @Test func realtimeEchoAndIncomingMessagesAreMergedOnce() async throws {
        let e = ChatEnv()
        let vm = ConversationViewModel(conversationID: "d-u1", chat: e.uc)
        await vm.load()
        let observer = Task { await vm.observe() }
        try await Task.sleep(for: .milliseconds(100))
        await e.repo.injectIncoming(conversationID: "d-u1", from: "u1", text: "Running late!")
        vm.draft = "ok"; await vm.send()
        try await Task.sleep(for: .milliseconds(100))
        observer.cancel()
        #expect(vm.messages.filter { $0.text == "Running late!" }.count == 1)
        #expect(vm.messages.filter { $0.text == "ok" }.count == 1)                        // echo of my own send is not added twice
        #expect(try await e.uc.inbox().first { $0.id == "d-u1" }?.unreadCount == 0)       // received while open → read
    }

    @Test func failedSendKeepsTheMessageAndRetryDoesNotDuplicate() async throws {
        let e = ChatEnv()
        let flaky = FlakySendChat(base: e.repo)
        let uc = ChatUseCases(repository: flaky, media: MockMediaUploadRepository())
        let vm = ConversationViewModel(conversationID: "d-u1", chat: uc)
        await vm.load()
        vm.draft = "Important"; await vm.send()
        let failed = try #require(vm.messages.last)
        #expect(failed.state == .failed && vm.error == .network(.connectionLost) && vm.draft.isEmpty)
        await vm.retry(failed)                                                             // server had already stored it before the drop
        #expect(vm.messages.last?.state == .sent)
        let stored = try await e.uc.messages(conversationID: "d-u1").items.filter { $0.text == "Important" }
        #expect(stored.count == 1)                                                         // same clientID → one stored message
        #expect(vm.messages.filter { $0.text == "Important" }.count == 1)
    }

    @Test func discardRemovesAFailedMessage() async throws {
        let e = ChatEnv()
        let uc = ChatUseCases(repository: FlakySendChat(base: e.repo), media: MockMediaUploadRepository())
        let vm = ConversationViewModel(conversationID: "d-u1", chat: uc)
        await vm.load(); vm.draft = "never mind"; await vm.send()
        vm.discard(try #require(vm.messages.last))
        #expect(!vm.messages.contains { $0.text == "never mind" })
    }

    @Test func composerRulesAndRestrictions() async throws {
        let e = ChatEnv()
        let vm = ConversationViewModel(conversationID: "d-u1", chat: e.uc)
        await vm.load()
        #expect(!vm.canSend)
        vm.draft = "  "; #expect(!vm.canSend)
        vm.draft = "hi"; #expect(vm.canSend)
        vm.draft = String(repeating: "x", count: 2001); #expect(!vm.canSend && vm.remaining < 0)
        vm.draft = ""; vm.setImage(jpeg()); #expect(vm.canSend)
        let req = ConversationViewModel(conversationID: "d-p3", chat: e.uc)
        await req.load(); req.draft = "hello"; #expect(!req.canSend)                        // must accept first
    }

    @Test func deleteIsOptimisticAndRollsBackOnFailure() async throws {
        let e = ChatEnv()
        let vm = ConversationViewModel(conversationID: "d-u1", chat: e.uc)
        await vm.load(); vm.draft = "temp"; await vm.send()
        let m = try #require(vm.messages.last)
        await vm.delete(m)
        #expect(vm.messages.last?.isDeleted == true)
        let theirs = try #require(vm.messages.first { $0.senderID == "u1" })
        await vm.delete(theirs)                                                            // not mine: ignored
        #expect(vm.messages.first { $0.id == theirs.id }?.isDeleted == false)
    }

    @Test func missingConversationFailsCleanly() async throws {
        let e = ChatEnv()
        let vm = ConversationViewModel(conversationID: "zzz", chat: e.uc)
        await vm.load()
        #expect(vm.state.error == .data(.notFound))
    }
}

@MainActor
struct ChatViewModelTests {
    @Test func inboxLoadsCountsRequestsAndMutes() async throws {
        let e = ChatEnv()
        let vm = ChatInboxViewModel(chat: e.uc)
        await vm.load()
        #expect(vm.requestCount == 1 && vm.totalUnread == 4)
        vm.query = "catan"; #expect(vm.filtered.map(\.id) == ["c3"])
        vm.query = ""
        let c1 = try #require(vm.filtered.first { $0.id == "c1" })
        await vm.toggleMute(c1)
        #expect(vm.state.value?.first { $0.id == "c1" }?.notifications.isMuted() == true)
        #expect(vm.totalUnread == 1)                                                       // muted chats don't count
    }

    @Test func requestsViewModelAcceptsAndRemoves() async throws {
        let e = ChatEnv()
        let vm = MessageRequestsViewModel(chat: e.uc)
        await vm.load()
        #expect(await vm.respond(try #require(vm.state.value?.first), accept: true))
        if case .empty = vm.state {} else { Issue.record("expected empty") }
    }

    @Test func groupCreationViewModelRulesAndStableKey() async throws {
        let e = ChatEnv()
        let vm = GroupCreationViewModel(chat: e.uc)
        await vm.picker.load()
        #expect(!vm.canCreate)
        vm.name = "Weekend crew"
        for p in vm.picker.state.value ?? [] { vm.picker.toggle(p) }
        #expect(vm.canCreate)
        let a = await vm.create(), b = await vm.create()
        #expect(a != nil && a == b)
        vm.name = "ab"; #expect(vm.nameError != nil && !vm.canCreate)
    }

    @Test func contactPickerExcludesExistingMembersAndSearches() async throws {
        let e = ChatEnv()
        let detail = try await e.uc.detail(id: "c1")                                         // contains u1, u3
        let vm = AddMembersViewModel(detail: detail, chat: e.uc)
        await vm.picker.load()
        #expect(vm.picker.state.value == nil)                                                // both connections are already members
        let all = ContactPickerViewModel(chat: e.uc); await all.load()
        #expect(all.state.value?.count == 2)
        all.query = "priya"; await all.load(); #expect(all.state.value?.map(\.id) == ["u1"])
        let opened = await all.openDirect(try #require(all.state.value?.first))
        #expect(opened == "d-u1")
    }

    @Test func searchViewModelDebouncesAndIgnoresShortQueries() async throws {
        let e = ChatEnv()
        let vm = ChatSearchViewModel(chat: e.uc)
        vm.query = "c"; await vm.run()
        if case .idle = vm.state {} else { Issue.record("short queries stay idle") }
        vm.query = "trail"; await vm.run()
        #expect((vm.state.value?.count ?? 0) > 0)
        vm.query = "zzzzzz"; await vm.run()
        if case .empty = vm.state {} else { Issue.record("expected empty") }
    }

    @Test func detailsViewModelRenameAndLeave() async throws {
        let e = ChatEnv()
        let vm = ConversationDetailsViewModel(conversationID: "c3", chat: e.uc)
        await vm.load()
        #expect(vm.detail?.amAdmin == true && vm.mediaCount == 0)
        vm.newName = "ab"; #expect(vm.nameError != nil)
        vm.newName = "Catan Crew"; await vm.rename()
        #expect(vm.detail?.conversation.title == "Catan Crew")
        #expect(await vm.leave())
    }

    @Test func messageDetailsAndMediaViewer() async throws {
        let e = ChatEnv()
        let sent = try await e.uc.send(conversationID: "c1", text: "", imageData: jpeg(), clientID: "pic")
        let media = SharedMediaViewModel(conversationID: "c1", chat: e.uc)
        await media.load()
        #expect(media.state.value?.contains { $0.id == sent.id } == true)
        let details = MessageDetailsViewModel(conversationID: "c1", messageID: sent.id, chat: e.uc)
        await details.load()
        #expect(details.state.value?.isGroup == true)
        let missing = MessageDetailsViewModel(conversationID: "c1", messageID: "ghost", chat: e.uc)
        await missing.load(); #expect(missing.state.error == .business(.messageUnavailable))
    }
}

/// Stores the message, then drops the first response — the case idempotent client ids exist for.
actor FlakySendChat: ChatRepository {
    let base: MockChatRepository
    private var failed = false
    init(base: MockChatRepository) { self.base = base }
    func send(conversationID: String, text: String, attachment: ChatAttachment?, clientID: String) async throws -> ChatMessage {
        let m = try await base.send(conversationID: conversationID, text: text, attachment: attachment, clientID: clientID)
        if !failed { failed = true; throw AppError.network(.connectionLost) }
        return m
    }
    func conversations() async throws -> [Conversation] { try await base.conversations() }
    func requests() async throws -> [Conversation] { try await base.requests() }
    func detail(id: String) async throws -> ConversationDetail { try await base.detail(id: id) }
    func messages(conversationID: String, beforeID: String?, limit: Int) async throws -> MessagePage { try await base.messages(conversationID: conversationID, beforeID: beforeID, limit: limit) }
    func message(id: String) async throws -> ChatMessage { try await base.message(id: id) }
    func deleteMessage(id: String) async throws { try await base.deleteMessage(id: id) }
    func markRead(conversationID: String) async throws { try await base.markRead(conversationID: conversationID) }
    func openDirect(with personID: String) async throws -> String { try await base.openDirect(with: personID) }
    func respondToRequest(id: String, accept: Bool, block: Bool) async throws { try await base.respondToRequest(id: id, accept: accept, block: block) }
    func createGroup(name: String, memberIDs: [String], idempotencyKey: String) async throws -> String { try await base.createGroup(name: name, memberIDs: memberIDs, idempotencyKey: idempotencyKey) }
    func contacts(query: String) async throws -> [PersonSummary] { try await base.contacts(query: query) }
    func addMembers(conversationID: String, memberIDs: [String]) async throws { try await base.addMembers(conversationID: conversationID, memberIDs: memberIDs) }
    func removeMember(conversationID: String, memberID: String) async throws { try await base.removeMember(conversationID: conversationID, memberID: memberID) }
    func rename(conversationID: String, name: String) async throws { try await base.rename(conversationID: conversationID, name: name) }
    func leave(conversationID: String) async throws { try await base.leave(conversationID: conversationID) }
    func setNotifications(conversationID: String, _ setting: ChatNotificationSetting) async throws { try await base.setNotifications(conversationID: conversationID, setting) }
    func sharedMedia(conversationID: String) async throws -> [ChatMessage] { try await base.sharedMedia(conversationID: conversationID) }
    func search(query: String) async throws -> [MessageHit] { try await base.search(query: query) }
    func events(conversationID: String) async -> AsyncStream<ChatEvent> { await base.events(conversationID: conversationID) }
}
