import Foundation

protocol ActivityDetailRepository: Sendable {
    func detail(id: String) async throws -> ActivityDetail
    func participants(id: String) async throws -> [Participant]
    func waitlist(id: String) async throws -> [Participant]
    func joinRequests(id: String) async throws -> [JoinRequest]
    func reviews(id: String) async throws -> [ActivityReview]
    /// Resolves to `.joined`, `.requested` (approval needed) or `.waitlisted` (full).
    func join(id: String, message: String) async throws -> MembershipStatus
    func leave(id: String) async throws
    func cancel(id: String, reason: String) async throws
    func decide(activityID: String, requestID: String, approve: Bool) async throws
    func submitReview(id: String, rating: Int, text: String) async throws -> ActivityReview
    func submitFeedback(id: String, rating: Int, tags: Set<FeedbackTag>, comment: String) async throws
    func checkIn(id: String, code: String) async throws
    func confirmAttendance(id: String, attended: Bool) async throws
    func report(id: String, reason: ReportReason, details: String) async throws
    /// Activities the user hosts or has a membership in.
    func myActivities() async throws -> [MyActivity]
}
