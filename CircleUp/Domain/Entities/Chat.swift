import Foundation

enum ChatNotificationSetting: Hashable, Sendable {
    case all
    case mutedUntil(Date)
    case mutedForever

    func isMuted(at now: Date = Date()) -> Bool {
        switch self { case .all: false; case .mutedUntil(let d): d > now; case .mutedForever: true }
    }
}

enum RequestState: Hashable, Sendable {
    case none
    /// Someone outside my connections wrote to me; I must accept before replying.
    case incoming
    /// I wrote to someone outside my connections; one message is allowed until they accept.
    case outgoingPending
}

struct Conversation: Identifiable, Hashable, Sendable {
    let id: String
    var title: String
    var lastMessage: String
    var lastMessageAt: Date
    var unreadCount: Int
    let isGroup: Bool
    var peerID: String? = nil
    var requestState: RequestState = .none
    var notifications: ChatNotificationSetting = .all
}

enum DeliveryState: Hashable, Sendable { case sending, sent, read, failed }

struct ChatAttachment: Hashable, Sendable {
    let id: String
    /// Remote (signed) URL in the real app.
    let remoteURL: URL
    /// Locally available bytes, used for instant display and by the mock (which has no real storage).
    var preview: Data?
}

struct ChatMessage: Identifiable, Hashable, Sendable {
    let id: String
    let conversationID: String
    let senderID: String
    let senderName: String
    var text: String
    var attachment: ChatAttachment?
    let sentAt: Date
    var state: DeliveryState
    var isDeleted = false
    var isSystem = false
    var readBy: [String] = []
    /// Client-generated id used for idempotent retries; also identifies an unsent message in the UI.
    var clientID: String? = nil
}

struct ChatMember: Identifiable, Hashable, Sendable {
    let id: String
    let name: String
    var isAdmin: Bool
    var isMe: Bool = false
}

struct ConversationDetail: Hashable, Sendable {
    var conversation: Conversation
    var members: [ChatMember]
    let createdAt: Date
    /// Non-nil when the user can't send, with the reason to show in place of the composer.
    var sendRestriction: String?
    var amAdmin: Bool { members.contains { $0.isMe && $0.isAdmin } }
}

struct MessagePage: Sendable { let items: [ChatMessage]; let hasMore: Bool }

struct MessageHit: Identifiable, Hashable, Sendable {
    var id: String { message.id }
    let message: ChatMessage
    let conversationTitle: String
}

enum ChatEvent: Sendable { case message(ChatMessage), deleted(messageID: String) }

enum ChatRules {
    static let maxText = 2000
    static let groupNameRange = 3...50
    static let maxGroupMembers = 50
    static let minOtherMembers = 2
    static let minSearch = 2
}
