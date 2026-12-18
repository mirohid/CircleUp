import Foundation

protocol ChatRepository: Sendable {
    func conversations() async throws -> [Conversation]
    func requests() async throws -> [Conversation]
    func detail(id: String) async throws -> ConversationDetail
    /// Messages older than `beforeID` (or the newest page), oldest first.
    func messages(conversationID: String, beforeID: String?, limit: Int) async throws -> MessagePage
    func message(id: String) async throws -> ChatMessage
    /// Idempotent per `clientID`: a retry returns the original message.
    func send(conversationID: String, text: String, attachment: ChatAttachment?, clientID: String) async throws -> ChatMessage
    func deleteMessage(id: String) async throws
    func markRead(conversationID: String) async throws
    /// Returns an existing conversation id or creates one (a message request when not connected).
    func openDirect(with personID: String) async throws -> String
    func respondToRequest(id: String, accept: Bool, block: Bool) async throws
    func createGroup(name: String, memberIDs: [String], idempotencyKey: String) async throws -> String
    func contacts(query: String) async throws -> [PersonSummary]
    func addMembers(conversationID: String, memberIDs: [String]) async throws
    func removeMember(conversationID: String, memberID: String) async throws
    func rename(conversationID: String, name: String) async throws
    func leave(conversationID: String) async throws
    func setNotifications(conversationID: String, _ setting: ChatNotificationSetting) async throws
    func sharedMedia(conversationID: String) async throws -> [ChatMessage]
    func search(query: String) async throws -> [MessageHit]
    /// Live updates while subscribed (Supabase Realtime in Phase 2).
    func events(conversationID: String) async -> AsyncStream<ChatEvent>
}
