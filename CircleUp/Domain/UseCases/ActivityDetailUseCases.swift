import Foundation

/// Activity business rules. The backend enforces the same rules; these give fast, friendly client errors.
struct ActivityDetailUseCases: Sendable {
    let repository: ActivityDetailRepository
    let now: @Sendable () -> Date

    init(repository: ActivityDetailRepository, now: @escaping @Sendable () -> Date = { Date() }) {
        self.repository = repository; self.now = now
    }

    func detail(id: String) async throws -> ActivityDetail { try await repository.detail(id: id) }
    func participants(id: String) async throws -> [Participant] { try await repository.participants(id: id) }
    func waitlist(id: String) async throws -> [Participant] { try await repository.waitlist(id: id) }
    func joinRequests(id: String) async throws -> [JoinRequest] { try await repository.joinRequests(id: id) }
    func reviews(id: String) async throws -> [ActivityReview] { try await repository.reviews(id: id) }

    func join(id: String, message: String) async throws -> MembershipStatus {
        let d = try await repository.detail(id: id)
        if d.isCancelled { throw AppError.business(.activityCancelled) }
        if d.phase(at: now()) == .ended { throw AppError.validation(String(localized: "This activity has already ended.")) }
        switch d.myStatus {
        case .joined, .hosting, .checkedIn, .attended, .missed: throw AppError.business(.alreadyJoined)
        case .requested, .waitlisted: throw AppError.business(.alreadyRequested)
        case .none, .declined: break
        }
        guard message.count <= 300 else { throw AppError.validation(String(localized: "Keep your message under 300 characters.")) }
        return try await repository.join(id: id, message: message.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    func leave(id: String) async throws { try await repository.leave(id: id) }

    func cancel(id: String, reason: String) async throws {
        let r = reason.trimmingCharacters(in: .whitespacesAndNewlines)
        guard r.count >= 5 else { throw AppError.validation(String(localized: "Tell attendees why (at least 5 characters).")) }
        try await repository.cancel(id: id, reason: r)
    }

    func decide(activityID: String, requestID: String, approve: Bool) async throws {
        try await repository.decide(activityID: activityID, requestID: requestID, approve: approve)
    }

    func submitReview(id: String, rating: Int, text: String) async throws -> ActivityReview {
        guard (1...5).contains(rating) else { throw AppError.validation(String(localized: "Choose a star rating.")) }
        guard text.count <= 500 else { throw AppError.validation(String(localized: "Reviews can be up to 500 characters.")) }
        let d = try await repository.detail(id: id)
        guard d.phase(at: now()) == .ended, [.checkedIn, .attended].contains(d.myStatus) else {
            throw AppError.validation(String(localized: "You can review an activity after you've attended it."))
        }
        return try await repository.submitReview(id: id, rating: rating, text: text.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    func submitFeedback(id: String, rating: Int, tags: Set<FeedbackTag>, comment: String) async throws {
        guard (1...5).contains(rating) else { throw AppError.validation(String(localized: "Choose a rating.")) }
        try await repository.submitFeedback(id: id, rating: rating, tags: tags, comment: comment.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    func checkIn(id: String, code: String) async throws {
        let d = try await repository.detail(id: id)
        guard d.isCheckInOpen(at: now()) else { throw AppError.validation(String(localized: "Check-in isn't open right now.")) }
        guard d.myStatus == .joined else { throw AppError.business(.permissionDenied) }
        guard code.trimmingCharacters(in: .whitespaces).count == 4 else { throw AppError.validation(String(localized: "Enter the 4-digit code from the host.")) }
        try await repository.checkIn(id: id, code: code)
    }

    func confirmAttendance(id: String, attended: Bool) async throws { try await repository.confirmAttendance(id: id, attended: attended) }

    func report(id: String, reason: ReportReason?, details: String) async throws {
        guard let reason else { throw AppError.validation(String(localized: "Choose a reason.")) }
        guard details.count <= 500 else { throw AppError.validation(String(localized: "Please keep details under 500 characters.")) }
        try await repository.report(id: id, reason: reason, details: details)
    }
}
