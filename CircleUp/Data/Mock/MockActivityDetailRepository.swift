import Foundation

/// Mock activity membership backend. Rules mirror what the real server must enforce atomically.
/// Preset scenarios: a2 joined · a3 hosting (with requests + waitlist) · a5/a9 need approval · a16 check-in open ·
/// a15 ended (joined, awaiting attendance/review) · a17 full (join → waitlist).
actor MockActivityDetailRepository: ActivityDetailRepository {
    static let checkInCode = "4242"
    private let activities: MockActivityRepository
    private let now: @Sendable () -> Date
    private let latency: Duration

    private var status: [String: MembershipStatus] = ["a2": .joined, "a3": .hosting, "a15": .joined, "a16": .joined]
    private var countAdjustment: [String: Int] = [:]
    private var cancelled: [String: String] = [:]
    private var waitlistExtra: [String: Int] = [:]
    private var requests: [String: [JoinRequest]]
    private var reviewsByActivity: [String: [ActivityReview]]
    private var reports: [String] = []
    private var approvalRequired: Set<String> = ["a5", "a9"]
    private var durations: [String: Int] = [:]
    private var addresses: [String: String] = [:]
    private var aboutOverride: [String: String] = [:]
    private static let names = ["Maya Chen", "Leo Park", "Priya Nair", "Sam Ortiz", "Linh Tran", "Dana Cole", "Ava Brooks", "Ravi Rao", "Jo Kim", "Elena Rossi", "Ty Jones", "Zoe Adams"]

    init(activities: MockActivityRepository, latency: Duration = .milliseconds(350), now: @escaping @Sendable () -> Date = { Date() }) {
        self.activities = activities; self.latency = latency; self.now = now
        let n = now()
        func person(_ i: Int) -> Participant {
            Participant(id: "u\(i)", name: Self.names[i % Self.names.count], role: .attendee,
                        bio: "Loves meeting new people and trying new things.", interests: ["Hiking", "Coffee", "Board games"])
        }
        requests = ["a3": [
            JoinRequest(id: "r1", participant: person(1), message: "Hi! Would love to join, I'm new to the city.", createdAt: n.addingTimeInterval(-3600)),
            JoinRequest(id: "r2", participant: person(4), message: "", createdAt: n.addingTimeInterval(-9000)),
        ]]
        reviewsByActivity = [
            "a15": [ActivityReview(id: "v1", authorName: "Leo Park", rating: 5, text: "Lovely morning and great company.", createdAt: n.addingTimeInterval(-86400 * 30))],
            "a2": [ActivityReview(id: "v2", authorName: "Maya Chen", rating: 4, text: "Well organised run, nice pace.", createdAt: n.addingTimeInterval(-86400 * 9)),
                   ActivityReview(id: "v3", authorName: "Sam Ortiz", rating: 5, text: "Best way to start the weekend!", createdAt: n.addingTimeInterval(-86400 * 16))],
        ]
    }

    // MARK: Hosting hooks used by the creation repository

    func registerHosted(id: String, requiresApproval: Bool, durationMinutes: Int, exactAddress: String, about: String) {
        status[id] = .hosting
        updateHosted(id: id, requiresApproval: requiresApproval, durationMinutes: durationMinutes, exactAddress: exactAddress, about: about)
    }

    func updateHosted(id: String, requiresApproval: Bool, durationMinutes: Int, exactAddress: String, about: String) {
        if requiresApproval { approvalRequired.insert(id) } else { approvalRequired.remove(id) }
        durations[id] = durationMinutes
        if !exactAddress.isEmpty { addresses[id] = exactAddress }
        if !about.isEmpty { aboutOverride[id] = about }
    }

    func isHosting(_ id: String) -> Bool { status[id] == .hosting }

    func hostedSettings(_ id: String) -> (approval: Bool, duration: Int, address: String) {
        (approvalRequired.contains(id), durations[id] ?? 120, addresses[id] ?? "")
    }

    // MARK: Reads

    func detail(id: String) async throws -> ActivityDetail {
        try await Task.sleep(for: latency)
        return try await buildDetail(id)
    }

    private func buildDetail(_ id: String) async throws -> ActivityDetail {
        var a = try await activities.activity(id: id)
        let st = status[id] ?? .none
        a = Activity(id: a.id, title: a.title, summary: a.summary, category: a.category, startsAt: a.startsAt, locationName: a.locationName,
                     coordinate: a.coordinate, hostName: id == "a3" ? "You" : a.hostName,
                     attendeeCount: a.attendeeCount + (countAdjustment[id] ?? 0), capacity: a.capacity, priceText: a.priceText,
                     isSaved: a.isSaved, distanceKm: a.distanceKm)
        let reviews = reviewsByActivity[id] ?? []
        let avg = reviews.isEmpty ? nil : Double(reviews.map(\.rating).reduce(0, +)) / Double(reviews.count)
        let host = Participant(id: id == "a3" ? "demo-user" : "host-\(id)", name: a.hostName, role: .host,
                               bio: "Organises friendly meetups around the city.", interests: ["Community", "Outdoors"])
        return ActivityDetail(
            activity: a,
            about: aboutOverride[id] ?? "\(a.summary)\n\nWe'll meet at the start point, say hello, and head off together. All levels welcome — no experience needed.",
            host: host, endsAt: a.startsAt.addingTimeInterval(Double(durations[id] ?? 120) * 60),
            exactAddress: st.canSeeExactAddress ? (addresses[id] ?? "\(a.locationName) — meet by the main entrance") : nil,
            requiresApproval: approvalRequired.contains(id),
            waitlistCount: (id == "a3" ? 2 : 0) + (waitlistExtra[id] ?? 0),
            rules: ["Be kind and respectful", "Arrive 5 minutes early", "Let the host know if you can't make it"],
            myStatus: st, cancellationReason: cancelled[id], averageRating: avg, reviewCount: reviews.count,
            checkInCode: st == .hosting ? Self.checkInCode : nil, isCancelled: cancelled[id] != nil)
    }

    func myActivities() async throws -> [MyActivity] {
        try await Task.sleep(for: latency)
        var out: [MyActivity] = []
        for (id, st) in status where st != .none && st != .declined {
            guard cancelled[id] == nil, let d = try? await buildDetail(id) else { continue }
            out.append(MyActivity(activity: d.activity, status: st, endsAt: d.endsAt))
        }
        return out
    }

    func participants(id: String) async throws -> [Participant] {
        try await Task.sleep(for: latency)
        let d = try await buildDetail(id)
        let count = min(d.activity.attendeeCount, Self.names.count)
        let people = (0..<count).map { Participant(id: "u\($0)", name: Self.names[$0], role: .attendee,
                                                   bio: "Loves meeting new people and trying new things.", interests: ["Hiking", "Coffee", "Board games"],
                                                   checkedIn: d.phase(at: now()) != .upcoming && $0 % 2 == 0) }
        return [d.host] + people
    }

    func waitlist(id: String) async throws -> [Participant] {
        try await Task.sleep(for: latency)
        let n = (id == "a3" ? 2 : 0) + (waitlistExtra[id] ?? 0)
        return (0..<n).map { Participant(id: "w\($0)", name: Self.names[($0 + 6) % Self.names.count], role: .attendee, bio: "", interests: []) }
    }

    func joinRequests(id: String) async throws -> [JoinRequest] {
        try await Task.sleep(for: latency)
        guard status[id] == .hosting else { throw AppError.business(.permissionDenied) }
        return requests[id] ?? []
    }

    func reviews(id: String) async throws -> [ActivityReview] {
        try await Task.sleep(for: latency)
        return (reviewsByActivity[id] ?? []).sorted { $0.createdAt > $1.createdAt }
    }

    // MARK: Mutations (each is atomic on the real backend)

    func join(id: String, message: String) async throws -> MembershipStatus {
        try await Task.sleep(for: latency)
        let d = try await buildDetail(id)
        if d.isCancelled { throw AppError.business(.activityCancelled) }
        if [.joined, .hosting, .checkedIn].contains(status[id] ?? .none) { throw AppError.business(.alreadyJoined) }
        if [.requested, .waitlisted].contains(status[id] ?? .none) { throw AppError.business(.alreadyRequested) }
        if d.activity.isFull { status[id] = .waitlisted; waitlistExtra[id, default: 0] += 1; return .waitlisted }
        if d.requiresApproval { status[id] = .requested; return .requested }
        status[id] = .joined; countAdjustment[id, default: 0] += 1
        return .joined
    }

    func leave(id: String) async throws {
        try await Task.sleep(for: latency)
        switch status[id] ?? .none {
        case .joined, .checkedIn: countAdjustment[id, default: 0] -= 1
        case .waitlisted: waitlistExtra[id, default: 0] -= 1
        case .requested: break
        default: throw AppError.business(.permissionDenied)
        }
        status[id] = MembershipStatus.none
    }

    func cancel(id: String, reason: String) async throws {
        try await Task.sleep(for: latency)
        guard status[id] == .hosting else { throw AppError.business(.permissionDenied) }
        cancelled[id] = reason
    }

    func decide(activityID: String, requestID: String, approve: Bool) async throws {
        try await Task.sleep(for: latency)
        guard status[activityID] == .hosting else { throw AppError.business(.permissionDenied) }
        guard var list = requests[activityID], list.contains(where: { $0.id == requestID }) else { throw AppError.data(.notFound) }
        let d = try await buildDetail(activityID)
        if approve, d.activity.isFull { throw AppError.business(.activityFull) }
        list.removeAll { $0.id == requestID }
        requests[activityID] = list
        if approve { countAdjustment[activityID, default: 0] += 1 }
    }

    func submitReview(id: String, rating: Int, text: String) async throws -> ActivityReview {
        try await Task.sleep(for: latency)
        if reviewsByActivity[id]?.contains(where: { $0.authorName == "You" }) == true { throw AppError.data(.duplicate) }
        let r = ActivityReview(id: UUID().uuidString, authorName: "You", rating: rating, text: text, createdAt: now())
        reviewsByActivity[id, default: []].append(r)
        return r
    }

    func submitFeedback(id: String, rating: Int, tags: Set<FeedbackTag>, comment: String) async throws { try await Task.sleep(for: latency) }

    func checkIn(id: String, code: String) async throws {
        try await Task.sleep(for: latency)
        guard code == Self.checkInCode else { throw AppError.validation(String(localized: "That check-in code isn't right.")) }
        guard status[id] == .joined else { throw AppError.business(.permissionDenied) }
        status[id] = .checkedIn
    }

    func confirmAttendance(id: String, attended: Bool) async throws {
        try await Task.sleep(for: latency)
        guard [.joined, .checkedIn].contains(status[id] ?? .none) else { throw AppError.business(.permissionDenied) }
        status[id] = attended ? .attended : .missed
    }

    func report(id: String, reason: ReportReason, details: String) async throws {
        try await Task.sleep(for: latency)
        reports.append("\(id):\(reason.rawValue)")
    }
}
