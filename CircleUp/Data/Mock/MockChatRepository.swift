import Foundation

/// In-memory chat "server". Enforces the rules the real backend must: membership checks on every call, one message
/// until a request is accepted, no messaging across a block, own-message-only deletion, admin-only group management,
/// idempotent sends. People ids match `MockPeopleRepository` so chats open real profiles.
actor MockChatRepository: ChatRepository {
    static let meID = "me"
    private struct Meta { var title: String; let isGroup: Bool; var peerID: String?; var unread: Int; let createdAt: Date; var request: RequestState }

    private let people: PeopleRepository
    private let latency: Duration
    private var meta: [String: Meta] = [:]
    private var members: [String: [ChatMember]] = [:]
    private var messages: [String: [ChatMessage]] = [:]
    private var notifications: [String: ChatNotificationSetting] = [:]
    private var sentByClient: [String: ChatMessage] = [:]
    private var groupByKey: [String: String] = [:]
    private var streams: [String: [UUID: AsyncStream<ChatEvent>.Continuation]] = [:]
    private var counter = 0

    init(people: PeopleRepository, latency: Duration = .milliseconds(300)) {
        self.people = people; self.latency = latency
    }

    private var seeded = false
    /// Seed data is created on first use (actor state can't be touched from a nonisolated init).
    private func seedIfNeeded() {
        guard !seeded else { return }
        seeded = true
        let now = Date()
        func seedConv(_ id: String, _ title: String, group: Bool, peer: String? = nil, unread: Int, request: RequestState = .none, members m: [(String, String, Bool)], texts: [(String, String)], ago: TimeInterval) {
            meta[id] = Meta(title: title, isGroup: group, peerID: peer, unread: unread, createdAt: now.addingTimeInterval(-ago - 86400 * 7), request: request)
            members[id] = m.map { ChatMember(id: $0.0, name: $0.1, isAdmin: $0.2, isMe: $0.0 == Self.meID) }
            var list: [ChatMessage] = []
            for (i, t) in texts.enumerated() {
                let sender = t.0
                let name = sender == Self.meID ? "You" : (m.first { $0.0 == sender }?.1 ?? "Someone")
                list.append(ChatMessage(id: "\(id)-m\(i + 1)", conversationID: id, senderID: sender, senderName: name, text: t.1,
                                        sentAt: now.addingTimeInterval(-ago + Double(i) * 60), state: sender == Self.meID ? .read : .sent))
            }
            messages[id] = list
        }
        // 1: Sunrise Hikers (group, I'm a member, Priya is admin) — long enough to exercise paging
        var hike: [(String, String)] = []
        for i in 1...34 { hike.append((i % 3 == 0 ? Self.meID : (i % 3 == 1 ? "u1" : "u8"), "Trail chat message \(i)")) }
        hike.append(("u1", "See you all at 6:30!"))
        seedConv("c1", "Sunrise Hikers", group: true, unread: 3, members: [("u1", "Priya Nair", true), ("u8", "Hana Kim", false), ("u3", "Sofia Alvarez", false), (Self.meID, "You", false)], texts: hike, ago: 3600 * 40)
        seedConv("d-u1", "Priya Nair", group: false, peer: "u1", unread: 0, members: [("u1", "Priya Nair", false), (Self.meID, "You", false)],
                 texts: [(Self.meID, "Thanks for hosting yesterday!"), ("u1", "Anytime! Same time next week?")], ago: 7200)
        seedConv("c3", "Board Game Night", group: true, unread: 1, members: [(Self.meID, "You", true), ("u2", "Marcus Lee", false), ("u7", "Leo Rossi", false)],
                 texts: [("u2", "Who's bringing Catan?"), (Self.meID, "I can bring it"), ("u7", "Who's bringing Catan?")], ago: 86400)
        seedConv("d-u3", "Sofia Alvarez", group: false, peer: "u3", unread: 0, members: [("u3", "Sofia Alvarez", false), (Self.meID, "You", false)],
                 texts: [("u3", "Count me in for the 5K")], ago: 172800)
        seedConv("d-p3", "Chris Oduya", group: false, peer: "p3", unread: 1, request: .incoming, members: [("p3", "Chris Oduya", false), (Self.meID, "You", false)],
                 texts: [("p3", "Hi! Saw your post in Acoustic Sessions — want to jam sometime?")], ago: 1800)
        // an image message in the hikers chat for shared-media
        let img = ChatAttachment(id: "att1", remoteURL: URL(string: "https://example.invalid/chat/att1.jpg")!, preview: nil)
        messages["c1"]?.insert(ChatMessage(id: "c1-img1", conversationID: "c1", senderID: "u8", senderName: "Hana Kim", text: "Summit view", attachment: img, sentAt: now.addingTimeInterval(-3600 * 40 + 270), state: .sent), at: 5)
    }

    private func pause() async throws { seedIfNeeded(); try await Task.sleep(for: latency) }

    // MARK: Helpers

    private func conv(_ id: String) -> Conversation? {
        guard let m = meta[id] else { return nil }
        let last = messages[id]?.last
        let text: String
        if let last { text = last.isDeleted ? String(localized: "Message deleted") : (last.text.isEmpty && last.attachment != nil ? String(localized: "📷 Photo") : last.text) } else { text = "" }
        return Conversation(id: id, title: m.title, lastMessage: text, lastMessageAt: last?.sentAt ?? m.createdAt, unreadCount: m.unread, isGroup: m.isGroup,
                            peerID: m.peerID, requestState: m.request, notifications: notifications[id] ?? .all)
    }

    private func requireMember(_ id: String) throws {
        guard meta[id] != nil, members[id]?.contains(where: { $0.isMe }) == true else { throw AppError.data(.notFound) }   // non-members can't even tell it exists
    }
    private func requireAdmin(_ id: String) throws {
        try requireMember(id)
        guard members[id]?.contains(where: { $0.isMe && $0.isAdmin }) == true else { throw AppError.business(.permissionDenied) }
    }
    private func blockedIDs() async -> Set<String> { Set((try? await people.blockedUsers())?.map(\.id) ?? []) }

    private func restriction(_ id: String) async -> String? {
        guard let m = meta[id] else { return nil }
        if let peer = m.peerID, await blockedIDs().contains(peer) { return String(localized: "You can't message this person.") }
        switch m.request {
        case .incoming: return String(localized: "Accept the message request to reply.")
        case .outgoingPending:
            if messages[id]?.contains(where: { $0.senderID == Self.meID }) == true { return String(localized: "Waiting for \(m.title) to accept your request.") }
            return nil
        case .none: return nil
        }
    }

    private func emit(_ e: ChatEvent, _ id: String) { streams[id]?.values.forEach { $0.yield(e) } }

    private func append(_ m: ChatMessage) {
        messages[m.conversationID, default: []].append(m)
        emit(.message(m), m.conversationID)
    }
    private func systemMessage(_ conv: String, _ text: String) {
        counter += 1
        append(ChatMessage(id: "\(conv)-s\(counter)", conversationID: conv, senderID: "system", senderName: "", text: text, sentAt: Date(), state: .sent, isSystem: true))
    }

    // MARK: Reads

    func conversations() async throws -> [Conversation] {
        try await pause()
        let blocked = await blockedIDs()
        return meta.keys.compactMap { id -> Conversation? in
            guard members[id]?.contains(where: { $0.isMe }) == true, let c = conv(id), c.requestState != .incoming else { return nil }
            if let p = c.peerID, blocked.contains(p) { return nil }
            return c
        }
    }

    func requests() async throws -> [Conversation] {
        try await pause()
        let blocked = await blockedIDs()
        return meta.keys.compactMap { id in conv(id).flatMap { $0.requestState == .incoming && !blocked.contains($0.peerID ?? "") ? $0 : nil } }
    }

    func detail(id: String) async throws -> ConversationDetail {
        try await pause(); try requireMember(id)
        guard let c = conv(id), let m = meta[id] else { throw AppError.data(.notFound) }
        return ConversationDetail(conversation: c, members: members[id] ?? [], createdAt: m.createdAt, sendRestriction: await restriction(id))
    }

    func messages(conversationID: String, beforeID: String?, limit: Int) async throws -> MessagePage {
        try await pause(); try requireMember(conversationID)
        let all = messages[conversationID] ?? []
        let end: Int
        if let beforeID { guard let i = all.firstIndex(where: { $0.id == beforeID }) else { throw AppError.business(.messageUnavailable) }; end = i } else { end = all.count }
        let start = max(0, end - limit)
        return MessagePage(items: Array(all[start..<end]), hasMore: start > 0)
    }

    func message(id: String) async throws -> ChatMessage {
        try await pause()
        for (cid, list) in messages { if let m = list.first(where: { $0.id == id }) { try requireMember(cid); return m } }
        throw AppError.business(.messageUnavailable)
    }

    // MARK: Writes

    func send(conversationID: String, text: String, attachment: ChatAttachment?, clientID: String) async throws -> ChatMessage {
        try await pause(); try requireMember(conversationID)
        let key = conversationID + "|" + clientID
        if let done = sentByClient[key] { return done }                           // idempotent retry
        if let r = await restriction(conversationID) {
            if let p = meta[conversationID]?.peerID, await blockedIDs().contains(p) { throw AppError.business(.userBlocked) }
            throw AppError.validation(r)
        }
        guard !text.isEmpty || attachment != nil else { throw AppError.validation(String(localized: "Write a message first.")) }
        counter += 1
        let m = ChatMessage(id: "\(conversationID)-n\(counter)", conversationID: conversationID, senderID: Self.meID, senderName: "You", text: text,
                            attachment: attachment, sentAt: Date(), state: .sent, clientID: clientID)
        sentByClient[key] = m
        append(m)
        return m
    }

    func deleteMessage(id: String) async throws {
        try await pause()
        for (cid, list) in messages {
            guard let i = list.firstIndex(where: { $0.id == id }) else { continue }
            try requireMember(cid)
            guard list[i].senderID == Self.meID, !list[i].isSystem else { throw AppError.business(.permissionDenied) }
            messages[cid]![i].isDeleted = true; messages[cid]![i].text = ""; messages[cid]![i].attachment = nil
            emit(.deleted(messageID: id), cid)
            return
        }
        throw AppError.business(.messageUnavailable)
    }

    func markRead(conversationID: String) async throws {
        seedIfNeeded()
        try requireMember(conversationID)
        meta[conversationID]?.unread = 0
    }

    func openDirect(with personID: String) async throws -> String {
        try await pause()
        guard personID != Self.meID else { throw AppError.validation(String(localized: "You can't message yourself.")) }
        if await blockedIDs().contains(personID) { throw AppError.business(.userBlocked) }
        let id = "d-\(personID)"
        if meta[id] != nil, members[id]?.contains(where: { $0.isMe }) == true { return id }
        let p = try await people.profile(id: personID)
        let connected = p.summary.connection.isConnected
        meta[id] = Meta(title: p.summary.name, isGroup: false, peerID: personID, unread: 0, createdAt: Date(), request: connected ? .none : .outgoingPending)
        members[id] = [ChatMember(id: personID, name: p.summary.name, isAdmin: false), ChatMember(id: Self.meID, name: "You", isAdmin: false, isMe: true)]
        messages[id] = []
        return id
    }

    func respondToRequest(id: String, accept: Bool, block: Bool) async throws {
        try await pause(); try requireMember(id)
        guard meta[id]?.request == .incoming else { throw AppError.data(.notFound) }
        if block, let peer = meta[id]?.peerID { try await people.block(id: peer) }
        if accept && !block { meta[id]?.request = RequestState.none; return }
        meta[id] = nil; members[id] = nil; messages[id] = nil           // declined / blocked: the thread disappears
    }

    func contacts(query: String) async throws -> [PersonSummary] {
        try await pause()
        let all = try await people.list(.connections, offset: 0, limit: 100).items
        return query.isEmpty ? all : all.filter { $0.name.localizedCaseInsensitiveContains(query) }
    }

    func createGroup(name: String, memberIDs: [String], idempotencyKey: String) async throws -> String {
        try await pause()
        if let existing = groupByKey[idempotencyKey] { return existing }
        let connections = try await people.list(.connections, offset: 0, limit: 100).items
        let chosen = connections.filter { memberIDs.contains($0.id) }
        guard chosen.count == Set(memberIDs).count else { throw AppError.business(.permissionDenied) }     // only people you're connected to
        counter += 1
        let id = "g-new\(counter)"
        meta[id] = Meta(title: name, isGroup: true, peerID: nil, unread: 0, createdAt: Date(), request: .none)
        members[id] = chosen.map { ChatMember(id: $0.id, name: $0.name, isAdmin: false) } + [ChatMember(id: Self.meID, name: "You", isAdmin: true, isMe: true)]
        messages[id] = []
        systemMessage(id, String(localized: "You created the group"))
        groupByKey[idempotencyKey] = id
        return id
    }

    func addMembers(conversationID: String, memberIDs: [String]) async throws {
        try await pause(); try requireAdmin(conversationID)
        guard meta[conversationID]?.isGroup == true else { throw AppError.business(.permissionDenied) }
        let connections = try await people.list(.connections, offset: 0, limit: 100).items
        let existing = Set(members[conversationID]?.map(\.id) ?? [])
        let add = connections.filter { memberIDs.contains($0.id) && !existing.contains($0.id) }
        guard !add.isEmpty else { throw AppError.business(.connectionExists) }
        members[conversationID]!.append(contentsOf: add.map { ChatMember(id: $0.id, name: $0.name, isAdmin: false) })
        for p in add { systemMessage(conversationID, String(localized: "\(p.name) was added")) }
    }

    func removeMember(conversationID: String, memberID: String) async throws {
        try await pause(); try requireAdmin(conversationID)
        guard memberID != Self.meID else { throw AppError.validation(String(localized: "Use Leave group to remove yourself.")) }
        guard let m = members[conversationID]?.first(where: { $0.id == memberID }) else { throw AppError.data(.notFound) }
        members[conversationID]?.removeAll { $0.id == memberID }
        systemMessage(conversationID, String(localized: "\(m.name) was removed"))
    }

    func rename(conversationID: String, name: String) async throws {
        try await pause(); try requireAdmin(conversationID)
        guard meta[conversationID]?.isGroup == true else { throw AppError.business(.permissionDenied) }
        meta[conversationID]?.title = name
    }

    func leave(conversationID: String) async throws {
        try await pause(); try requireMember(conversationID)
        guard meta[conversationID]?.isGroup == true else { throw AppError.business(.permissionDenied) }
        let others = members[conversationID]?.filter { !$0.isMe } ?? []
        // Last admin leaving hands admin to the longest-standing member so the group is never unmanaged.
        if members[conversationID]?.contains(where: { $0.isMe && $0.isAdmin }) == true, !others.contains(where: \.isAdmin), let heir = others.first,
           let i = members[conversationID]?.firstIndex(where: { $0.id == heir.id }) { members[conversationID]![i].isAdmin = true }
        members[conversationID]?.removeAll { $0.isMe }
        notifications[conversationID] = nil
        if !others.isEmpty { systemMessage(conversationID, String(localized: "You left")) }
    }

    func setNotifications(conversationID: String, _ setting: ChatNotificationSetting) async throws {
        try await pause(); try requireMember(conversationID)
        notifications[conversationID] = setting
    }

    func sharedMedia(conversationID: String) async throws -> [ChatMessage] {
        try await pause(); try requireMember(conversationID)
        return (messages[conversationID] ?? []).filter { $0.attachment != nil && !$0.isDeleted }.reversed()
    }

    func search(query: String) async throws -> [MessageHit] {
        try await pause()
        let q = query.lowercased()
        let blocked = await blockedIDs()
        var hits: [MessageHit] = []
        for (cid, list) in messages {
            guard members[cid]?.contains(where: { $0.isMe }) == true, let m = meta[cid], m.request != .incoming else { continue }
            if let p = m.peerID, blocked.contains(p) { continue }
            hits += list.filter { !$0.isDeleted && !$0.isSystem && $0.text.lowercased().contains(q) }.map { MessageHit(message: $0, conversationTitle: m.title) }
        }
        return hits.sorted { $0.message.sentAt > $1.message.sentAt }.prefix(50).map { $0 }
    }

    func events(conversationID: String) async -> AsyncStream<ChatEvent> {
        seedIfNeeded()
        let token = UUID()
        return AsyncStream { continuation in
            streams[conversationID, default: [:]][token] = continuation
            continuation.onTermination = { [weak self] _ in Task { await self?.removeStream(conversationID, token) } }
        }
    }
    private func removeStream(_ cid: String, _ token: UUID) { streams[cid]?[token] = nil }

    // MARK: Test / debug hooks (stand in for the other side of the conversation)

    /// Simulates a message arriving from someone else, including realtime delivery and unread counts.
    func injectIncoming(conversationID: String, from senderID: String, text: String) {
        seedIfNeeded()
        guard let name = members[conversationID]?.first(where: { $0.id == senderID })?.name else { return }
        counter += 1
        append(ChatMessage(id: "\(conversationID)-i\(counter)", conversationID: conversationID, senderID: senderID, senderName: name, text: text, sentAt: Date(), state: .sent))
        meta[conversationID]?.unread += 1
    }
    /// Simulates the recipient accepting my message request.
    func simulateAccepted(conversationID: String) { seedIfNeeded(); meta[conversationID]?.request = RequestState.none }
}
