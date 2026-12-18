import Foundation

/// Circle business rules. The backend enforces the same rules (RLS + RPC); these give fast, friendly client errors.
struct CircleUseCases: Sendable {
    let details: CircleDetailRepository
    let feed: CircleFeedRepository
    let admin: CircleAdminRepository
    static let feedPageSize = 10

    func detail(id: String) async throws -> CircleDetail { try await details.detail(id: id) }

    func join(id: String, message: String) async throws -> CircleMembershipStatus {
        let d = try await details.detail(id: id)
        switch d.myStatus {
        case .member, .moderator, .admin: throw AppError.business(.alreadyMember)
        case .requested: throw AppError.business(.alreadyRequested)
        case .none, .invited: break
        }
        guard message.count <= 300 else { throw AppError.validation(String(localized: "Keep your message under 300 characters.")) }
        return try await details.join(id: id, message: message.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    func leave(id: String) async throws { try await details.leave(id: id) }
    func members(id: String, offset: Int = 0) async throws -> Page<CircleMember> { try await details.members(id: id, offset: offset, limit: 20) }
    func activities(id: String) async throws -> [Activity] { try await details.activities(id: id) }
    func setNotifications(id: String, enabled: Bool) async throws { try await details.updateNotifications(id: id, enabled: enabled) }
    func invitations() async throws -> [CircleInvitation] { try await details.invitations() }
    func respond(_ invitation: CircleInvitation, accept: Bool) async throws { try await details.respond(invitationID: invitation.id, accept: accept) }

    func feedPage(circleID: String, kind: PostDraft.Kind?, offset: Int = 0) async throws -> Page<CirclePost> {
        try await feed.feed(circleID: circleID, kind: kind, offset: offset, limit: Self.feedPageSize)
    }
    func post(id: String) async throws -> CirclePost { try await feed.post(id: id) }
    func comments(postID: String) async throws -> [PostComment] { try await feed.comments(postID: postID) }

    func addComment(postID: String, body: String, parentID: String?, idempotencyKey: String) async throws -> PostComment {
        let b = body.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !b.isEmpty else { throw AppError.validation(String(localized: "Write a comment first.")) }
        guard b.count <= 500 else { throw AppError.validation(String(localized: "Comments can be up to 500 characters.")) }
        return try await feed.addComment(postID: postID, body: b, parentID: parentID, idempotencyKey: idempotencyKey)
    }
    func setLiked(_ liked: Bool, post: CirclePost) async throws -> CirclePost { try await feed.setPostLiked(liked, postID: post.id) }
    func setLiked(_ liked: Bool, comment: PostComment) async throws -> PostComment { try await feed.setCommentLiked(liked, commentID: comment.id) }
    func vote(post: CirclePost, optionID: String) async throws -> CirclePost {
        guard let poll = post.poll, poll.options.contains(where: { $0.id == optionID }) else { throw AppError.data(.notFound) }
        return try await feed.vote(postID: post.id, optionID: optionID)
    }

    func report(target: ReportTarget, circleID: String, reason: ReportReason?, details: String) async throws {
        guard let reason else { throw AppError.validation(String(localized: "Choose a reason.")) }
        guard details.count <= 500 else { throw AppError.validation(String(localized: "Please keep details under 500 characters.")) }
        try await feed.report(target: target, circleID: circleID, reason: reason, details: details)
    }

    // Admin
    func joinRequests(circleID: String) async throws -> [MembershipRequest] { try await admin.joinRequests(circleID: circleID) }
    func decide(circleID: String, requestID: String, approve: Bool) async throws { try await admin.decide(circleID: circleID, requestID: requestID, approve: approve) }
    func reports(circleID: String) async throws -> [ContentReport] { try await admin.reports(circleID: circleID) }
    func resolve(_ report: ContentReport, action: ModerationAction) async throws { try await admin.resolve(reportID: report.id, circleID: report.circleID, action: action) }
    func moderationLog(circleID: String) async throws -> [ModerationLogEntry] { try await admin.moderationLog(circleID: circleID) }

    func setRole(circleID: String, member: CircleMember, role: CircleRole) async throws {
        try await admin.setRole(circleID: circleID, memberID: member.id, role: role)
    }
    func removeMember(circleID: String, member: CircleMember) async throws { try await admin.removeMember(circleID: circleID, memberID: member.id) }
    func updateSettings(circleID: String, _ s: CircleSettings) async throws { try await admin.updateSettings(circleID: circleID, s) }
    func invitablePeople(circleID: String, query: String) async throws -> [InvitablePerson] { try await admin.invitablePeople(circleID: circleID, query: query) }

    func invite(circleID: String, people: Set<String>) async throws {
        guard !people.isEmpty else { throw AppError.validation(String(localized: "Choose at least one person.")) }
        guard people.count <= 50 else { throw AppError.validation(String(localized: "You can invite up to 50 people at a time.")) }
        try await admin.invite(circleID: circleID, personIDs: Array(people))
    }
}
