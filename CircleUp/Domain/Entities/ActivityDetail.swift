import Foundation

/// The current user's relationship to an activity.
enum MembershipStatus: String, Hashable, Sendable {
    case none, requested, declined, waitlisted, joined, hosting, checkedIn, attended, missed

    /// Unknown server values degrade to `.none` instead of crashing.
    init(serverValue: String) { self = MembershipStatus(rawValue: serverValue) ?? .none }

    /// Participants (and hosts) may see the exact address.
    var canSeeExactAddress: Bool { [.joined, .hosting, .checkedIn, .attended, .missed].contains(self) }
    var isParticipant: Bool { [.joined, .checkedIn, .attended, .missed].contains(self) }
}

enum ActivityPhase: Sendable { case upcoming, live, ended }

struct Participant: Identifiable, Hashable, Sendable {
    enum Role: Sendable { case host, attendee }
    let id: String
    let name: String
    let role: Role
    let bio: String
    let interests: [String]
    var checkedIn: Bool = false
}

struct ActivityDetail: Hashable, Sendable {
    let activity: Activity
    let about: String
    let host: Participant
    let endsAt: Date
    /// `nil` unless the viewer is a participant or the host.
    let exactAddress: String?
    let requiresApproval: Bool
    let waitlistCount: Int
    let rules: [String]
    let myStatus: MembershipStatus
    let cancellationReason: String?
    let averageRating: Double?
    let reviewCount: Int
    /// Only present for the host.
    let checkInCode: String?
    let isCancelled: Bool

    var isHost: Bool { myStatus == .hosting }

    func phase(at now: Date) -> ActivityPhase {
        if now >= endsAt { return .ended }
        return now >= activity.startsAt.addingTimeInterval(-3600) ? .live : .upcoming
    }
    /// Check-in opens one hour before start and closes at the end.
    func isCheckInOpen(at now: Date) -> Bool { phase(at: now) == .live && !isCancelled }
}

struct JoinRequest: Identifiable, Hashable, Sendable {
    let id: String
    let participant: Participant
    let message: String
    let createdAt: Date
}

struct ActivityReview: Identifiable, Hashable, Sendable {
    let id: String
    let authorName: String
    let rating: Int
    let text: String
    let createdAt: Date
}

enum ReportReason: String, CaseIterable, Identifiable, Sendable {
    case spam, unsafe, inappropriate, misleading, harassment, other
    var id: String { rawValue }
    var name: String {
        switch self {
        case .spam: String(localized: "Spam or scam")
        case .unsafe: String(localized: "Unsafe or dangerous")
        case .inappropriate: String(localized: "Inappropriate content")
        case .misleading: String(localized: "Misleading information")
        case .harassment: String(localized: "Harassment or hate")
        case .other: String(localized: "Something else")
        }
    }
}

enum FeedbackTag: String, CaseIterable, Identifiable, Sendable {
    case welcoming, organised, funny, goodValue, wellLocated, wouldRepeat
    var id: String { rawValue }
    var name: String {
        switch self {
        case .welcoming: String(localized: "Welcoming")
        case .organised: String(localized: "Well organised")
        case .funny: String(localized: "Fun")
        case .goodValue: String(localized: "Good value")
        case .wellLocated: String(localized: "Great location")
        case .wouldRepeat: String(localized: "Would go again")
        }
    }
}
