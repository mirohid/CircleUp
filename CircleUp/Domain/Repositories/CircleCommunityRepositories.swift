import Foundation

protocol CircleDetailRepository: Sendable {
    func detail(id: String) async throws -> CircleDetail
    /// `.member` for open Circles, `.requested` when admins must approve.
    func join(id: String, message: String) async throws -> CircleMembershipStatus
    /// Also cancels a pending request.
    func leave(id: String) async throws
    func members(id: String, offset: Int, limit: Int) async throws -> Page<CircleMember>
    func activities(id: String) async throws -> [Activity]
    func updateNotifications(id: String, enabled: Bool) async throws
    func invitations() async throws -> [CircleInvitation]
    func respond(invitationID: String, accept: Bool) async throws
}

protocol CircleFeedRepository: Sendable {
    func feed(circleID: String, kind: PostDraft.Kind?, offset: Int, limit: Int) async throws -> Page<CirclePost>
    func post(id: String) async throws -> CirclePost
    func comments(postID: String) async throws -> [PostComment]
    func addComment(postID: String, body: String, parentID: String?, idempotencyKey: String) async throws -> PostComment
    func setPostLiked(_ liked: Bool, postID: String) async throws -> CirclePost
    func setCommentLiked(_ liked: Bool, commentID: String) async throws -> PostComment
    func vote(postID: String, optionID: String) async throws -> CirclePost
    func report(target: ReportTarget, circleID: String, reason: ReportReason, details: String) async throws
}

protocol CircleAdminRepository: Sendable {
    func joinRequests(circleID: String) async throws -> [MembershipRequest]
    func decide(circleID: String, requestID: String, approve: Bool) async throws
    func reports(circleID: String) async throws -> [ContentReport]
    func resolve(reportID: String, circleID: String, action: ModerationAction) async throws
    func moderationLog(circleID: String) async throws -> [ModerationLogEntry]
    func setRole(circleID: String, memberID: String, role: CircleRole) async throws
    func removeMember(circleID: String, memberID: String) async throws
    func updateSettings(circleID: String, _ settings: CircleSettings) async throws
    func invitablePeople(circleID: String, query: String) async throws -> [InvitablePerson]
    func invite(circleID: String, personIDs: [String]) async throws
}
