import Foundation

/// Mock creation backend. Mirrors the server contract: the same idempotency key never creates a second record.
actor MockActivityCreationRepository: ActivityCreationRepository {
    private let activities: MockActivityRepository
    private let details: MockActivityDetailRepository
    private let latency: Duration
    private var createdByKey: [String: String] = [:]
    private var stored: [String: ActivityDraft] = [:]
    private(set) var createCalls = 0

    init(activities: MockActivityRepository, details: MockActivityDetailRepository, latency: Duration = .milliseconds(500)) {
        self.activities = activities; self.details = details; self.latency = latency
    }

    func create(_ d: ActivityDraft, coverURL: URL?, idempotencyKey: String) async throws -> String {
        try await Task.sleep(for: latency)
        createCalls += 1
        if let existing = createdByKey[idempotencyKey] { return existing }
        guard let place = d.place else { throw AppError.validation(String(localized: "Choose a city or area.")) }
        let id = "u-" + UUID().uuidString.prefix(8).lowercased()
        await activities.insert(Self.activity(id: id, d, place: place))
        await details.registerHosted(id: id, requiresApproval: d.requiresApproval, durationMinutes: d.durationMinutes, exactAddress: d.exactAddress, about: d.description)
        var saved = d; saved.id = id
        stored[id] = saved; createdByKey[idempotencyKey] = id
        return id
    }

    func update(id: String, _ d: ActivityDraft, coverURL: URL?) async throws {
        try await Task.sleep(for: latency)
        guard await details.isHosting(id) else { throw AppError.business(.permissionDenied) }
        guard let place = d.place else { throw AppError.validation(String(localized: "Choose a city or area.")) }
        let updated = Self.activity(id: id, d, place: place)
        try await activities.update(id: id) { old in
            Activity(id: id, title: updated.title, summary: updated.summary, category: updated.category, startsAt: updated.startsAt,
                     locationName: updated.locationName, coordinate: updated.coordinate, hostName: old.hostName,
                     attendeeCount: old.attendeeCount, capacity: updated.capacity, priceText: updated.priceText, isSaved: old.isSaved, distanceKm: nil)
        }
        await details.updateHosted(id: id, requiresApproval: d.requiresApproval, durationMinutes: d.durationMinutes, exactAddress: d.exactAddress, about: d.description)
        var saved = d; saved.id = id; stored[id] = saved
    }

    func editableDraft(id: String) async throws -> ActivityDraft {
        try await Task.sleep(for: latency)
        guard await details.isHosting(id) else { throw AppError.business(.permissionDenied) }
        if let d = stored[id] { return d }
        let a = try await activities.activity(id: id), s = await details.hostedSettings(id)
        var d = ActivityDraft()
        d.id = id; d.title = a.title; d.description = a.summary; d.category = a.category; d.startsAt = a.startsAt; d.durationMinutes = s.duration
        d.venueName = a.locationName; d.place = MockPlaceRepository.places[0]; d.exactAddress = s.address
        d.capacity = a.capacity; d.requiresApproval = s.approval
        return d
    }

    private static func activity(id: String, _ d: ActivityDraft, place: DiscoveryPlace) -> Activity {
        // Public discovery gets an approximate point (~1 km) — never the exact address.
        func round2(_ v: Double) -> Double { (v * 100).rounded() / 100 }
        let price = d.price.flatMap { $0 > 0 ? "$" + $0.formatted(.number.precision(.fractionLength(0...2))) : nil }
        return Activity(id: id, title: d.title.trimmingCharacters(in: .whitespacesAndNewlines), summary: d.description, category: d.category,
                        startsAt: d.startsAt, locationName: "\(d.venueName), \(place.name)",
                        coordinate: Coordinate(latitude: round2(place.coordinate.latitude), longitude: round2(place.coordinate.longitude)),
                        hostName: "You", attendeeCount: 0, capacity: d.capacity, priceText: price, isSaved: false, distanceKm: nil)
    }
}

actor MockCircleRepository: CircleRepository, CircleCreationRepository {
    private var circles: [CircleSummary]
    private var stored: [String: CircleDraft] = [:]
    private var adminIDs: Set<String> = ["k1"]
    private var createdByKey: [String: String] = [:]
    private let latency: Duration

    init(latency: Duration = .milliseconds(400)) {
        self.latency = latency
        circles = [
            CircleSummary(id: "k1", name: "Bay Area Hikers", summary: "Weekend trails for every level.", category: .outdoors, memberCount: 1240, isMember: true),
            CircleSummary(id: "k2", name: "Board Game Society", summary: "Weekly game nights and tournaments.", category: .games, memberCount: 480, isMember: true),
            CircleSummary(id: "k3", name: "SF Run Club", summary: "Easy-pace social runs.", category: .fitness, memberCount: 2210, isMember: false),
            CircleSummary(id: "k4", name: "Founders Coffee", summary: "Early-stage builders swapping notes.", category: .learning, memberCount: 760, isMember: false),
            CircleSummary(id: "k5", name: "Acoustic Sessions", summary: "Jams, open mics and songwriting.", category: .music, memberCount: 330, isMember: false),
        ]
    }

    func circles() async throws -> [CircleSummary] { try await Task.sleep(for: latency); return circles }
    func isAdmin(_ id: String) -> Bool { adminIDs.contains(id) }
    func summary(id: String) -> CircleSummary? { circles.first { $0.id == id } }
    /// Keeps the list/summary view consistent with community membership changes.
    func setMembership(id: String, isMember: Bool) {
        guard let i = circles.firstIndex(where: { $0.id == id }), circles[i].isMember != isMember else { return }
        let c = circles[i]
        circles[i] = CircleSummary(id: c.id, name: c.name, summary: c.summary, category: c.category, memberCount: max(0, c.memberCount + (isMember ? 1 : -1)), isMember: isMember)
        if !isMember { adminIDs.remove(id) }
    }
    func adjustMemberCount(id: String, by delta: Int) {
        guard let i = circles.firstIndex(where: { $0.id == id }) else { return }
        let c = circles[i]
        circles[i] = CircleSummary(id: c.id, name: c.name, summary: c.summary, category: c.category, memberCount: max(0, c.memberCount + delta), isMember: c.isMember)
    }
    func storedRules(id: String) -> [String]? { stored[id]?.rules }
    func storedPrivacy(id: String) -> (isPrivate: Bool, approval: Bool)? { stored[id].map { ($0.isPrivate, $0.requiresApproval) } }

    func create(_ d: CircleDraft, coverURL: URL?, idempotencyKey: String) async throws -> String {
        try await Task.sleep(for: latency)
        if let existing = createdByKey[idempotencyKey] { return existing }
        if circles.contains(where: { $0.name.caseInsensitiveCompare(d.name.trimmingCharacters(in: .whitespaces)) == .orderedSame }) { throw AppError.data(.duplicate) }
        let id = "k-" + UUID().uuidString.prefix(8).lowercased()
        circles.insert(CircleSummary(id: id, name: d.name.trimmingCharacters(in: .whitespaces), summary: d.summary, category: d.category, memberCount: 1, isMember: true), at: 0)
        adminIDs.insert(id)
        var saved = d; saved.id = id; stored[id] = saved; createdByKey[idempotencyKey] = id
        return id
    }

    func update(id: String, _ d: CircleDraft, coverURL: URL?) async throws {
        try await Task.sleep(for: latency)
        guard adminIDs.contains(id), let i = circles.firstIndex(where: { $0.id == id }) else { throw AppError.business(.permissionDenied) }
        let old = circles[i]
        circles[i] = CircleSummary(id: id, name: d.name.trimmingCharacters(in: .whitespaces), summary: d.summary, category: d.category, memberCount: old.memberCount, isMember: true)
        var saved = d; saved.id = id; stored[id] = saved
    }

    func editableDraft(id: String) async throws -> CircleDraft {
        try await Task.sleep(for: latency)
        guard adminIDs.contains(id), let c = circles.first(where: { $0.id == id }) else { throw AppError.business(.permissionDenied) }
        if let d = stored[id] { return d }
        var d = CircleDraft(); d.id = id; d.name = c.name; d.summary = c.summary; d.category = c.category
        return d
    }
}

actor MockPostRepository: PostRepository {
    private let circles: MockCircleRepository
    private let community: MockCircleCommunityRepository?
    private var byKey: [String: String] = [:]
    init(circles: MockCircleRepository, community: MockCircleCommunityRepository? = nil) { self.circles = circles; self.community = community }

    func canAnnounce(circleID: String) async -> Bool { await circles.isAdmin(circleID) }

    func publish(_ draft: PostDraft, imageURL: URL?, idempotencyKey: String) async throws -> String {
        try await Task.sleep(for: .milliseconds(400))
        if let id = byKey[idempotencyKey] { return id }
        let id = "p-" + UUID().uuidString.prefix(8).lowercased()
        byKey[idempotencyKey] = id
        if let cid = draft.circleID, let community {
            let poll = draft.kind == .poll ? Poll(options: draft.pollOptions.enumerated().map { PollOption(id: "o\($0.offset)", text: $0.element, votes: 0) }, myVoteID: nil) : nil
            await community.addPublished(circleID: cid, post: CirclePost(id: id, circleID: cid, authorID: MockCircleCommunityRepository.currentUserID,
                authorName: MockCircleCommunityRepository.currentUserName, kind: draft.kind, body: draft.body, createdAt: Date(), likeCount: 0,
                likedByMe: false, commentCount: 0, isPinned: draft.kind == .announcement, poll: poll, isHidden: false))
        }
        return id
    }
}

/// Mock only: returns a placeholder URL. The real implementation uploads to Supabase Storage with per-user access policies.
struct MockMediaUploadRepository: MediaUploadRepository {
    func upload(_ data: Data, purpose: String) async throws -> URL {
        guard !data.isEmpty else { throw AppError.upload(.unsupportedFormat) }
        try await Task.sleep(for: .milliseconds(250))
        return URL(string: "https://example.invalid/uploads/\(purpose)/\(UUID().uuidString).jpg")!
    }
}
