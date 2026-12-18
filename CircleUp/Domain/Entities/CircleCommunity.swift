import Foundation

enum CircleRole: Int, Comparable, Hashable, Sendable {
    case member, moderator, admin
    static func < (l: CircleRole, r: CircleRole) -> Bool { l.rawValue < r.rawValue }
    var name: String {
        switch self { case .member: String(localized: "Member"); case .moderator: String(localized: "Moderator"); case .admin: String(localized: "Admin") }
    }
}

/// The current user's relationship to a Circle.
enum CircleMembershipStatus: String, Hashable, Sendable {
    case none, requested, invited, member, moderator, admin

    /// Unknown server values degrade to `.none` rather than crashing or granting access.
    init(serverValue: String) { self = CircleMembershipStatus(rawValue: serverValue) ?? .none }

    var isMember: Bool { [.member, .moderator, .admin].contains(self) }
    var canModerate: Bool { self == .moderator || self == .admin }
    var isAdmin: Bool { self == .admin }
}

enum PostingPolicy: String, CaseIterable, Identifiable, Sendable {
    case everyone, moderatorsAndAdmins
    var id: String { rawValue }
    var name: String { self == .everyone ? String(localized: "All members") : String(localized: "Moderators and admins only") }
}

struct CircleSettings: Hashable, Sendable {
    var postingPolicy: PostingPolicy = .everyone
    var requiresApproval = false
    var isPrivate = false
    /// Per-user preference.
    var notificationsEnabled = true
}

struct CircleMember: Identifiable, Hashable, Sendable {
    let id: String
    let name: String
    var role: CircleRole
    let joinedAt: Date
    let bio: String
    let interests: [String]
    var isCurrentUser = false
}

struct CircleDetail: Hashable, Sendable {
    let summary: CircleSummary
    let about: String
    let rules: [String]
    let isPrivate: Bool
    let requiresApproval: Bool
    let myStatus: CircleMembershipStatus
    let activityCount: Int
    let createdAt: Date
    let invitedBy: String?
    var settings: CircleSettings

    /// Private Circle content is hidden from non-members.
    var contentVisible: Bool { !isPrivate || myStatus.isMember }
}

struct PollOption: Identifiable, Hashable, Sendable { let id: String; let text: String; var votes: Int }

struct Poll: Hashable, Sendable {
    var options: [PollOption]
    var myVoteID: String?
    var totalVotes: Int { options.map(\.votes).reduce(0, +) }
}

struct CirclePost: Identifiable, Hashable, Sendable {
    let id: String
    let circleID: String
    let authorID: String
    let authorName: String
    let kind: PostDraft.Kind
    let body: String
    let createdAt: Date
    var likeCount: Int
    var likedByMe: Bool
    var commentCount: Int
    var isPinned: Bool
    var poll: Poll?
    var isHidden: Bool
}

struct PostComment: Identifiable, Hashable, Sendable {
    let id: String
    let postID: String
    let parentID: String?
    let authorID: String
    let authorName: String
    let body: String
    let createdAt: Date
    var likeCount: Int
    var likedByMe: Bool
    var isHidden: Bool
}

struct MembershipRequest: Identifiable, Hashable, Sendable { let id: String; let name: String; let message: String; let createdAt: Date }

struct CircleInvitation: Identifiable, Hashable, Sendable { let id: String; let circle: CircleSummary; let invitedBy: String; let createdAt: Date }

struct InvitablePerson: Identifiable, Hashable, Sendable { let id: String; let name: String; let mutuals: Int }

enum ReportTarget: Hashable, Sendable { case post(String), comment(String), member(String) }

struct ContentReport: Identifiable, Hashable, Sendable {
    enum Status: Sendable { case open, resolved }
    let id: String
    let circleID: String
    let target: ReportTarget
    let preview: String
    let reason: ReportReason
    let details: String
    let reporterName: String
    let createdAt: Date
    var status: Status
}

enum ModerationAction: String, Sendable {
    case hideContent, restoreContent, removeMember, dismissReport, promote, demote
    var name: String {
        switch self {
        case .hideContent: String(localized: "Hid content"); case .restoreContent: String(localized: "Restored content")
        case .removeMember: String(localized: "Removed member"); case .dismissReport: String(localized: "Dismissed report")
        case .promote: String(localized: "Promoted member"); case .demote: String(localized: "Demoted member")
        }
    }
}

struct ModerationLogEntry: Identifiable, Hashable, Sendable { let id: String; let action: ModerationAction; let summary: String; let moderatorName: String; let createdAt: Date }
