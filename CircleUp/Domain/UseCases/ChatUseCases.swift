import Foundation

struct ChatUseCases: Sendable {
    let repository: ChatRepository
    let media: MediaUploadRepository
    static let pageSize = 20

    func inbox() async throws -> [Conversation] { try await repository.conversations().sorted { $0.lastMessageAt > $1.lastMessageAt } }
    func requests() async throws -> [Conversation] { try await repository.requests().sorted { $0.lastMessageAt > $1.lastMessageAt } }
    func detail(id: String) async throws -> ConversationDetail { try await repository.detail(id: id) }
    func messages(conversationID: String, beforeID: String? = nil) async throws -> MessagePage {
        try await repository.messages(conversationID: conversationID, beforeID: beforeID, limit: Self.pageSize)
    }
    func message(id: String) async throws -> ChatMessage { try await repository.message(id: id) }

    func send(conversationID: String, text: String, imageData: Data?, clientID: String) async throws -> ChatMessage {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty || imageData != nil else { throw AppError.validation(String(localized: "Write a message first.")) }
        guard t.count <= ChatRules.maxText else { throw AppError.validation(String(localized: "Messages can be up to \(ChatRules.maxText) characters.")) }
        var attachment: ChatAttachment?
        if let imageData {
            let processed = try ImageProcessor.prepare(imageData)                     // validate, resize, strip EXIF
            let url = try await media.upload(processed, purpose: "chat-image")
            attachment = ChatAttachment(id: UUID().uuidString, remoteURL: url, preview: processed)
        }
        return try await repository.send(conversationID: conversationID, text: t, attachment: attachment, clientID: clientID)
    }

    func deleteMessage(_ m: ChatMessage) async throws { try await repository.deleteMessage(id: m.id) }
    func markRead(_ id: String) async throws { try await repository.markRead(conversationID: id) }
    func openDirect(with personID: String) async throws -> String { try await repository.openDirect(with: personID) }
    func respond(to id: String, accept: Bool, block: Bool = false) async throws { try await repository.respondToRequest(id: id, accept: accept, block: block) }
    func contacts(query: String) async throws -> [PersonSummary] { try await repository.contacts(query: query.trimmingCharacters(in: .whitespaces)) }

    func createGroup(name: String, memberIDs: Set<String>, idempotencyKey: String) async throws -> String {
        let n = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard ChatRules.groupNameRange.contains(n.count) else { throw AppError.validation(String(localized: "Group names need 3 to 50 characters.")) }
        guard memberIDs.count >= ChatRules.minOtherMembers else { throw AppError.validation(String(localized: "Choose at least 2 people. For one person, send a direct message.")) }
        guard memberIDs.count < ChatRules.maxGroupMembers else { throw AppError.validation(String(localized: "Groups can have up to \(ChatRules.maxGroupMembers) members.")) }
        return try await repository.createGroup(name: n, memberIDs: Array(memberIDs), idempotencyKey: idempotencyKey)
    }

    func addMembers(to detail: ConversationDetail, ids: Set<String>) async throws {
        guard !ids.isEmpty else { throw AppError.validation(String(localized: "Choose at least one person.")) }
        guard detail.members.count + ids.count <= ChatRules.maxGroupMembers else { throw AppError.validation(String(localized: "Groups can have up to \(ChatRules.maxGroupMembers) members.")) }
        try await repository.addMembers(conversationID: detail.conversation.id, memberIDs: Array(ids))
    }
    func removeMember(conversationID: String, member: ChatMember) async throws { try await repository.removeMember(conversationID: conversationID, memberID: member.id) }

    func rename(conversationID: String, name: String) async throws {
        let n = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard ChatRules.groupNameRange.contains(n.count) else { throw AppError.validation(String(localized: "Group names need 3 to 50 characters.")) }
        try await repository.rename(conversationID: conversationID, name: n)
    }
    func leave(_ id: String) async throws { try await repository.leave(conversationID: id) }
    func setNotifications(_ id: String, _ s: ChatNotificationSetting) async throws { try await repository.setNotifications(conversationID: id, s) }
    func sharedMedia(_ id: String) async throws -> [ChatMessage] { try await repository.sharedMedia(conversationID: id) }

    func search(_ q: String) async throws -> [MessageHit] {
        let t = q.trimmingCharacters(in: .whitespacesAndNewlines)
        guard t.count >= ChatRules.minSearch else { return [] }
        guard t.count <= 60 else { throw AppError.validation(String(localized: "Search is limited to 60 characters.")) }
        return try await repository.search(query: t)
    }
    func events(_ id: String) async -> AsyncStream<ChatEvent> { await repository.events(conversationID: id) }
}
