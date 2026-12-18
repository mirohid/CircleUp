import SwiftUI
import Observation

// MARK: CHAT-001 Inbox

@MainActor @Observable
final class ChatInboxViewModel: FormViewModel {
    let chat: ChatUseCases
    private(set) var state: LoadState<[Conversation]> = .idle
    private(set) var requestCount = 0
    var query = ""
    init(chat: ChatUseCases) { self.chat = chat }

    var filtered: [Conversation] {
        let all = state.value ?? []; let q = query.trimmingCharacters(in: .whitespaces)
        return q.isEmpty ? all : all.filter { $0.title.localizedCaseInsensitiveContains(q) || $0.lastMessage.localizedCaseInsensitiveContains(q) }
    }
    var totalUnread: Int { (state.value ?? []).filter { !$0.notifications.isMuted() }.map(\.unreadCount).reduce(0, +) }

    func load(force: Bool = false) async {
        if !force, state.value != nil { return }
        if state.value == nil { state = .loading }
        do {
            let c = try await chat.inbox()
            requestCount = (try? await chat.requests().count) ?? 0
            state = c.isEmpty ? .empty : .loaded(c)
        } catch { let e = AppError.from(error); if e != .cancelled, state.value == nil { state = .failed(e) } }
    }

    func toggleMute(_ c: Conversation) async {
        let want: ChatNotificationSetting = c.notifications.isMuted() ? .all : .mutedForever
        if await submit({ try await chat.setNotifications(c.id, want) }) != nil { await load(force: true) }
    }
}

// MARK: CHAT-002 / 003 Conversation

@MainActor @Observable
final class ConversationViewModel: FormViewModel {
    let conversationID: String
    let chat: ChatUseCases
    let meID: String
    private(set) var state: LoadState<ConversationDetail> = .idle
    private(set) var messages: [ChatMessage] = []
    private(set) var hasMore = false
    private(set) var isLoadingEarlier = false
    var draft = ""
    private(set) var pendingImage: Data?
    private var pendingImages: [String: Data] = [:]          // clientID → image bytes, so a failed send can be retried

    init(conversationID: String, chat: ChatUseCases, meID: String = "me") { self.conversationID = conversationID; self.chat = chat; self.meID = meID }

    var detail: ConversationDetail? { state.value }
    var isGroup: Bool { detail?.conversation.isGroup ?? false }
    var canSend: Bool {
        guard detail?.sendRestriction == nil else { return false }
        let t = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        return (!t.isEmpty || pendingImage != nil) && draft.count <= ChatRules.maxText
    }
    var remaining: Int { ChatRules.maxText - draft.count }

    func load() async {
        if state.value == nil { state = .loading }
        do {
            let d = try await chat.detail(id: conversationID)
            let page = try await chat.messages(conversationID: conversationID)
            state = .loaded(d)
            // keep any unsent local messages when reloading
            let local = messages.filter { $0.state == .sending || $0.state == .failed }
            messages = page.items + local; hasMore = page.hasMore
            try? await chat.markRead(conversationID)
        } catch { let e = AppError.from(error); if e != .cancelled, state.value == nil { state = .failed(e) } }
    }

    func loadEarlier() async {
        guard hasMore, !isLoadingEarlier, let first = messages.first(where: { $0.state != .sending && $0.state != .failed }) else { return }
        isLoadingEarlier = true; defer { isLoadingEarlier = false }
        do {
            let page = try await chat.messages(conversationID: conversationID, beforeID: first.id)
            let known = Set(messages.map(\.id))
            messages = page.items.filter { !known.contains($0.id) } + messages; hasMore = page.hasMore
        } catch { self.error = AppError.from(error) }
    }

    /// Runs for the lifetime of the screen (cancelled with the SwiftUI task).
    func observe() async {
        for await event in await chat.events(conversationID) {
            apply(event)
            if case .message(let m) = event, m.senderID != meID { try? await chat.markRead(conversationID) }
        }
    }

    func apply(_ event: ChatEvent) {
        switch event {
        case .message(let m):
            if let cid = m.clientID, let i = messages.firstIndex(where: { $0.clientID == cid }) { messages[i] = m }     // our own echo
            else if !messages.contains(where: { $0.id == m.id }) { messages.append(m) }
        case .deleted(let id):
            if let i = messages.firstIndex(where: { $0.id == id }) { messages[i].isDeleted = true; messages[i].text = ""; messages[i].attachment = nil }
        }
    }

    func setImage(_ data: Data?) { pendingImage = data }

    func send() async {
        guard canSend else { return }
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines), image = pendingImage, clientID = UUID().uuidString
        draft = ""; pendingImage = nil
        if let image { pendingImages[clientID] = image }
        messages.append(ChatMessage(id: "local-\(clientID)", conversationID: conversationID, senderID: meID, senderName: "You", text: text, sentAt: Date(), state: .sending, clientID: clientID))
        await deliver(clientID: clientID, text: text, image: image)
    }

    func retry(_ m: ChatMessage) async {
        guard m.state == .failed, let cid = m.clientID, let i = messages.firstIndex(where: { $0.clientID == cid }) else { return }
        messages[i].state = .sending
        await deliver(clientID: cid, text: m.text, image: pendingImages[cid])
    }

    /// Drops a failed message the user doesn't want to retry.
    func discard(_ m: ChatMessage) { if m.state == .failed { messages.removeAll { $0.id == m.id }; if let c = m.clientID { pendingImages[c] = nil } } }

    private func deliver(clientID: String, text: String, image: Data?) async {
        do {
            let sent = try await chat.send(conversationID: conversationID, text: text, imageData: image, clientID: clientID)
            pendingImages[clientID] = nil
            if let i = messages.firstIndex(where: { $0.clientID == clientID }) { messages[i] = sent }
            else if !messages.contains(where: { $0.id == sent.id }) { messages.append(sent) }
            error = nil
        } catch {
            let e = AppError.from(error)
            if let i = messages.firstIndex(where: { $0.clientID == clientID }) { messages[i].state = .failed }
            self.error = e
        }
    }

    func delete(_ m: ChatMessage) async {
        guard m.senderID == meID, !m.isDeleted, let i = messages.firstIndex(where: { $0.id == m.id }) else { return }
        let original = messages[i]
        messages[i].isDeleted = true; messages[i].text = ""; messages[i].attachment = nil
        do { try await chat.deleteMessage(m) } catch { messages[i] = original; self.error = AppError.from(error) }
    }
}

// MARK: CHAT-004 Message requests

@MainActor @Observable
final class MessageRequestsViewModel: FormViewModel {
    let chat: ChatUseCases
    private(set) var state: LoadState<[Conversation]> = .idle
    init(chat: ChatUseCases) { self.chat = chat }
    func load() async {
        if state.value == nil { state = .loading }
        do { let r = try await chat.requests(); state = r.isEmpty ? .empty : .loaded(r) }
        catch { let e = AppError.from(error); if e != .cancelled, state.value == nil { state = .failed(e) } }
    }
    func respond(_ c: Conversation, accept: Bool, block: Bool = false) async -> Bool {
        guard await submit({ try await chat.respond(to: c.id, accept: accept, block: block) }) != nil else { return false }
        let rest = (state.value ?? []).filter { $0.id != c.id }; state = rest.isEmpty ? .empty : .loaded(rest)
        return true
    }
}

// MARK: CHAT-005 / 006 / 014 / 015 Details, members, notifications, leave

@MainActor @Observable
final class ConversationDetailsViewModel: FormViewModel {
    let conversationID: String
    let chat: ChatUseCases
    private(set) var state: LoadState<ConversationDetail> = .idle
    private(set) var mediaCount = 0
    var newName = ""
    init(conversationID: String, chat: ChatUseCases) { self.conversationID = conversationID; self.chat = chat }

    var detail: ConversationDetail? { state.value }
    var nameError: String? {
        let n = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        return n.isEmpty || ChatRules.groupNameRange.contains(n.count) ? nil : String(localized: "Group names need 3 to 50 characters.")
    }

    func load() async {
        if state.value == nil { state = .loading }
        do {
            let d = try await chat.detail(id: conversationID); state = .loaded(d)
            if newName.isEmpty { newName = d.conversation.title }
            mediaCount = (try? await chat.sharedMedia(conversationID).count) ?? 0
        } catch { let e = AppError.from(error); if e != .cancelled, state.value == nil { state = .failed(e) } }
    }
    func rename() async {
        guard nameError == nil, newName.trimmingCharacters(in: .whitespacesAndNewlines) != detail?.conversation.title else { return }
        if await submit({ try await chat.rename(conversationID: conversationID, name: newName) }) != nil { await load() }
    }
    func removeMember(_ m: ChatMember) async { if await submit({ try await chat.removeMember(conversationID: conversationID, member: m) }) != nil { await load() } }
    func setNotifications(_ s: ChatNotificationSetting) async -> Bool {
        guard await submit({ try await chat.setNotifications(conversationID, s) }) != nil else { return false }
        await load(); return true
    }
    func leave() async -> Bool { await submit { try await chat.leave(conversationID); return true } ?? false }
}

// MARK: CHAT-007 / 012 / 013 Contacts pickers

@MainActor @Observable
final class ContactPickerViewModel: FormViewModel {
    let chat: ChatUseCases
    /// People who can't be chosen (already in the group).
    let excluded: Set<String>
    private(set) var state: LoadState<[PersonSummary]> = .idle
    private(set) var selected: Set<String> = []
    var query = "" { didSet { if query != oldValue { searchTask?.cancel(); searchTask = Task { try? await Task.sleep(for: .milliseconds(250)); if !Task.isCancelled { await load() } } } } }
    private var searchTask: Task<Void, Never>?
    private var generation = 0
    init(chat: ChatUseCases, excluded: Set<String> = []) { self.chat = chat; self.excluded = excluded }

    func load() async {
        generation += 1; let g = generation
        if state.value == nil { state = .loading }
        do {
            let c = try await chat.contacts(query: query).filter { !excluded.contains($0.id) }
            guard g == generation else { return }
            state = c.isEmpty ? .empty : .loaded(c)
        } catch { let e = AppError.from(error); if g == generation, e != .cancelled { state = .failed(e) } }
    }
    func toggle(_ p: PersonSummary) {
        if selected.contains(p.id) { selected.remove(p.id) } else if selected.count + excluded.count < ChatRules.maxGroupMembers - 1 { selected.insert(p.id) }
    }
    func openDirect(_ p: PersonSummary) async -> String? { await submit { try await chat.openDirect(with: p.id) } }
}

@MainActor @Observable
final class GroupCreationViewModel: FormViewModel {
    let picker: ContactPickerViewModel
    var name = ""
    private let key = UUID().uuidString            // retries never create a second group
    init(chat: ChatUseCases) { picker = ContactPickerViewModel(chat: chat) }
    var nameError: String? { name.isEmpty || ChatRules.groupNameRange.contains(name.trimmingCharacters(in: .whitespacesAndNewlines).count) ? nil : String(localized: "Group names need 3 to 50 characters.") }
    var canCreate: Bool { ChatRules.groupNameRange.contains(name.trimmingCharacters(in: .whitespacesAndNewlines).count) && picker.selected.count >= ChatRules.minOtherMembers }
    func create() async -> String? { await submit { try await picker.chat.createGroup(name: name, memberIDs: picker.selected, idempotencyKey: key) } }
}

@MainActor @Observable
final class AddMembersViewModel: FormViewModel {
    let picker: ContactPickerViewModel
    let detail: ConversationDetail
    init(detail: ConversationDetail, chat: ChatUseCases) { self.detail = detail; picker = ContactPickerViewModel(chat: chat, excluded: Set(detail.members.map(\.id))) }
    func add() async -> Bool { await submit { try await picker.chat.addMembers(to: detail, ids: picker.selected); return true } ?? false }
}

// MARK: CHAT-008 Search

@MainActor @Observable
final class ChatSearchViewModel: FormViewModel {
    let chat: ChatUseCases
    private(set) var state: LoadState<[MessageHit]> = .idle
    var query = "" { didSet { if query != oldValue { searchTask?.cancel(); searchTask = Task { try? await Task.sleep(for: .milliseconds(300)); if !Task.isCancelled { await run() } } } } }
    private var searchTask: Task<Void, Never>?
    private var generation = 0
    init(chat: ChatUseCases) { self.chat = chat }

    func run() async {
        generation += 1; let g = generation
        let q = query.trimmingCharacters(in: .whitespaces)
        guard q.count >= ChatRules.minSearch else { state = .idle; return }
        state = .loading
        do { let h = try await chat.search(q); guard g == generation else { return }; state = h.isEmpty ? .empty : .loaded(h) }
        catch { let e = AppError.from(error); if g == generation, e != .cancelled { state = .failed(e) } }
    }
}

// MARK: CHAT-009 / 010 / 011 Media and message details

@MainActor @Observable
final class SharedMediaViewModel: FormViewModel {
    let conversationID: String
    let chat: ChatUseCases
    private(set) var state: LoadState<[ChatMessage]> = .idle
    init(conversationID: String, chat: ChatUseCases) { self.conversationID = conversationID; self.chat = chat }
    func load() async {
        if state.value == nil { state = .loading }
        do { let m = try await chat.sharedMedia(conversationID); state = m.isEmpty ? .empty : .loaded(m) }
        catch { let e = AppError.from(error); if e != .cancelled, state.value == nil { state = .failed(e) } }
    }
}

@MainActor @Observable
final class MessageDetailsViewModel: FormViewModel {
    let conversationID: String, messageID: String
    let chat: ChatUseCases
    private(set) var state: LoadState<(message: ChatMessage, isGroup: Bool)> = .idle
    init(conversationID: String, messageID: String, chat: ChatUseCases) { self.conversationID = conversationID; self.messageID = messageID; self.chat = chat }
    func load() async {
        state = .loading
        do {
            let m = try await chat.message(id: messageID)
            let d = try await chat.detail(id: conversationID)
            state = .loaded((m, d.conversation.isGroup))
        } catch { let e = AppError.from(error); if e != .cancelled { state = .failed(e) } }
    }
}
