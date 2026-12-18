import Foundation

/// In-memory social graph. Enforces the rules the real backend must: no self-actions, no actions across a block,
/// duplicate requests rejected, outgoing-request cap, block severs every relationship.
/// People ids u1…u8 / p1…p6 match the Circle mock so profiles open from member lists.
actor MockPeopleRepository: PeopleRepository {
    static let meID = "me"
    private struct Seed { let id, name, bio, city: String; let interests: [String] }
    private let seeds: [Seed] = [
        .init(id: "u1", name: "Priya Nair", bio: "Trail runner and weekend hiker. Always up for a sunrise summit.", city: "San Francisco", interests: ["Outdoors", "Fitness"]),
        .init(id: "u2", name: "Marcus Lee", bio: "Board game collector. Ask me about Catan variants.", city: "Oakland", interests: ["Games", "Food & Drink"]),
        .init(id: "u3", name: "Sofia Alvarez", bio: "Photographer who loves meetups and new places.", city: "San Francisco", interests: ["Arts", "Outdoors"]),
        .init(id: "u4", name: "Tom Becker", bio: "Founder, coffee enthusiast, occasional climber.", city: "Berkeley", interests: ["Learning", "Fitness"]),
        .init(id: "u5", name: "Aiko Tanaka", bio: "Acoustic guitarist. Open mic regular.", city: "San Francisco", interests: ["Music", "Arts"]),
        .init(id: "u6", name: "Dana Okafor", bio: "Product designer, book club host.", city: "Oakland", interests: ["Learning", "Arts"]),
        .init(id: "u7", name: "Leo Rossi", bio: "Chef by day, trivia night captain.", city: "San Francisco", interests: ["Food & Drink", "Games"]),
        .init(id: "u8", name: "Hana Kim", bio: "Yoga teacher and trail-running newbie.", city: "Berkeley", interests: ["Fitness", "Outdoors"]),
        .init(id: "p1", name: "Alex Morgan", bio: "New in town, looking for a climbing crew.", city: "San Francisco", interests: ["Fitness"]),
        .init(id: "p2", name: "Bianca Rossi", bio: "Foodie and weekend cyclist.", city: "Oakland", interests: ["Food & Drink", "Fitness"]),
        .init(id: "p3", name: "Chris Oduya", bio: "Jazz fan. Piano on weekends.", city: "San Francisco", interests: ["Music"]),
        .init(id: "p4", name: "Dev Patel", bio: "Software engineer into board games and hiking.", city: "San Jose", interests: ["Games", "Outdoors"]),
        .init(id: "p5", name: "Elena Petrova", bio: "Language exchange organiser.", city: "San Francisco", interests: ["Learning"]),
        .init(id: "p6", name: "Farah Haddad", bio: "Painter, always sketching in the park.", city: "Berkeley", interests: ["Arts"]),
    ]
    private var connections: Set<String> = ["u1", "u3"]
    private var incoming: [(id: String, from: String, message: String, at: Date)] = [("rq1", "u5", "Hi, we met at the open mic last month!", Date().addingTimeInterval(-7200))]
    private var outgoing: [(id: String, to: String, message: String, at: Date)] = [("rq2", "p2", "Hey! Saw you at the food crawl.", Date().addingTimeInterval(-86400))]
    private var following: Set<String> = ["u2"]
    private var followers: Set<String> = ["u3", "u6"]
    private var blocked: Set<String> = []
    private var reported: Set<String> = []
    private var sentByKey: [String: ConnectionState] = [:]
    private var counter = 0
    private let latency: Duration

    init(latency: Duration = .milliseconds(350)) { self.latency = latency }
    private func pause() async throws { try await Task.sleep(for: latency) }

    // MARK: Helpers

    private func seed(_ id: String) throws -> Seed {
        guard let s = seeds.first(where: { $0.id == id }), !blocked.contains(id) else { throw AppError.data(.notFound) }   // blocked users look nonexistent
        return s
    }

    private func state(_ id: String) -> ConnectionState {
        if id == Self.meID { return .isSelf }
        if connections.contains(id) { return .connected }
        if let r = outgoing.first(where: { $0.to == id }) { return .requestSent(requestID: r.id) }
        if let r = incoming.first(where: { $0.from == id }) { return .requestReceived(requestID: r.id) }
        return .none
    }

    private func mutuals(of id: String) -> [Seed] {
        guard id != Self.meID else { return [] }
        return seeds.filter { connections.contains($0.id) && $0.id != id && !blocked.contains($0.id) }
    }

    private func summary(_ s: Seed) -> PersonSummary {
        PersonSummary(id: s.id, name: s.name, headline: s.bio, city: s.city, interests: s.interests, mutualCount: mutuals(of: s.id).count,
                      connection: state(s.id), isFollowing: following.contains(s.id))
    }

    private func visible() -> [Seed] { seeds.filter { !blocked.contains($0.id) } }

    /// Deterministic fake graph for other people so counts and lists always agree.
    private func othersFollowers(_ id: String) -> [Seed] {
        guard let i = seeds.firstIndex(where: { $0.id == id }) else { return [] }
        let others = visible().filter { $0.id != id }
        let n = 3 + i % 3
        return Array((others.rotatedLeft(by: i)).prefix(n))
    }
    private func othersFollowing(_ id: String) -> [Seed] {
        guard let i = seeds.firstIndex(where: { $0.id == id }) else { return [] }
        let others = visible().filter { $0.id != id }
        return Array(others.rotatedLeft(by: i + 2).prefix(2 + i % 4))
    }

    private func page(_ items: [PersonSummary], _ offset: Int, _ limit: Int) -> Page<PersonSummary> {
        Page(items: Array(items.dropFirst(offset).prefix(limit)), nextOffset: offset + limit < items.count ? offset + limit : nil)
    }

    // MARK: Reads

    func profile(id: String) async throws -> PersonProfile {
        try await pause()
        let s = try seed(id)
        let idx = seeds.firstIndex { $0.id == id } ?? 0
        let followerCount = othersFollowers(id).count + (following.contains(id) ? 1 : 0)
        return PersonProfile(summary: summary(s), bio: s.bio, memberSince: Date().addingTimeInterval(-86400 * Double(60 + idx * 25)),
                             hostedCount: idx % 4, sharedCircles: idx % 2 == 0 ? ["Bay Area Hikers"] : ["Board Game Society"],
                             connectionCount: 4 + idx % 5, followerCount: followerCount, followingCount: othersFollowing(id).count,
                             followsMe: followers.contains(id))
    }

    func discover(query: String, offset: Int, limit: Int) async throws -> Page<PersonSummary> {
        try await pause()
        let q = query.lowercased()
        let hits = visible().filter { q.isEmpty || $0.name.lowercased().contains(q) || $0.interests.contains { $0.lowercased().contains(q) } || $0.city.lowercased().contains(q) }
        return page(hits.map(summary), offset, limit)
    }

    func suggestions() async throws -> [PersonSummary] {
        try await pause()
        // People you aren't connected to or waiting on, ranked by shared interests with your connections.
        let mine = Set(seeds.filter { connections.contains($0.id) }.flatMap(\.interests))
        return visible().filter { state($0.id) == .none }
            .sorted { Set($0.interests).intersection(mine).count > Set($1.interests).intersection(mine).count }
            .prefix(8).map(summary)
    }

    func list(_ kind: PeopleListKind, offset: Int, limit: Int) async throws -> Page<PersonSummary> {
        try await pause()
        let seedsList: [Seed]
        switch kind {
        case .connections: seedsList = seeds.filter { connections.contains($0.id) }
        case .mutuals(let id): _ = try seed(id); seedsList = mutuals(of: id)
        case .followers(let id): if id == Self.meID { seedsList = seeds.filter { followers.contains($0.id) && !blocked.contains($0.id) } } else { _ = try seed(id); seedsList = othersFollowers(id) }
        case .following(let id): if id == Self.meID { seedsList = seeds.filter { following.contains($0.id) } } else { _ = try seed(id); seedsList = othersFollowing(id) }
        }
        return page(seedsList.map(summary), offset, limit)
    }

    func requests() async throws -> ConnectionRequests {
        try await pause()
        func req(_ id: String, _ other: String, _ msg: String, _ at: Date) -> ConnectionRequest? {
            seeds.first { $0.id == other && !blocked.contains(other) }.map { ConnectionRequest(id: id, person: summary($0), message: msg, createdAt: at) }
        }
        return ConnectionRequests(received: incoming.compactMap { req($0.id, $0.from, $0.message, $0.at) }.sorted { $0.createdAt > $1.createdAt },
                                  sent: outgoing.compactMap { req($0.id, $0.to, $0.message, $0.at) }.sorted { $0.createdAt > $1.createdAt })
    }

    // MARK: Writes

    func sendRequest(to id: String, message: String, idempotencyKey: String) async throws -> ConnectionState {
        try await pause()
        if let done = sentByKey[idempotencyKey] { return done }
        guard id != Self.meID else { throw AppError.validation(String(localized: "You can't connect with yourself.")) }
        if blocked.contains(id) { throw AppError.business(.userBlocked) }
        _ = try seed(id)
        switch state(id) {
        case .connected, .requestSent: throw AppError.business(.connectionExists)
        case .requestReceived(let rid):                       // they already asked: connecting is mutual consent
            incoming.removeAll { $0.id == rid }; connections.insert(id); sentByKey[idempotencyKey] = .connected
            return .connected
        default: break
        }
        guard outgoing.count < PeopleRules.maxPendingOutgoing else { throw AppError.validation(String(localized: "You have too many pending requests. Wait for replies before sending more.")) }
        counter += 1
        let rid = "rq-new\(counter)"
        outgoing.insert((rid, id, message, Date()), at: 0)
        let s = ConnectionState.requestSent(requestID: rid)
        sentByKey[idempotencyKey] = s
        return s
    }

    func cancelRequest(id: String) async throws {
        try await pause()
        guard outgoing.contains(where: { $0.id == id }) else { throw AppError.data(.notFound) }
        outgoing.removeAll { $0.id == id }
    }

    func respond(requestID: String, accept: Bool) async throws {
        try await pause()
        guard let r = incoming.first(where: { $0.id == requestID }) else { throw AppError.data(.notFound) }
        incoming.removeAll { $0.id == requestID }
        if accept { connections.insert(r.from) }
    }

    func removeConnection(id: String) async throws {
        try await pause()
        guard connections.remove(id) != nil else { throw AppError.data(.notFound) }
    }

    func setFollowing(_ on: Bool, id: String) async throws {
        try await pause()
        guard id != Self.meID else { throw AppError.validation(String(localized: "You can't follow yourself.")) }
        _ = try seed(id)
        if on { following.insert(id) } else { following.remove(id) }
    }

    func block(id: String) async throws {
        try await pause()
        guard id != Self.meID else { throw AppError.validation(String(localized: "You can't block yourself.")) }
        guard seeds.contains(where: { $0.id == id }) else { throw AppError.data(.notFound) }
        // Blocking severs everything in both directions.
        blocked.insert(id); connections.remove(id); following.remove(id); followers.remove(id)
        incoming.removeAll { $0.from == id }; outgoing.removeAll { $0.to == id }
    }

    func unblock(id: String) async throws { try await pause(); blocked.remove(id) }       // relationships are not restored

    func blockedUsers() async throws -> [PersonSummary] {
        try await pause()
        return seeds.filter { blocked.contains($0.id) }.map { s in
            PersonSummary(id: s.id, name: s.name, headline: s.bio, city: s.city, interests: s.interests, mutualCount: 0, connection: .none, isFollowing: false)
        }
    }

    func report(id: String, reason: ReportReason, details: String) async throws {
        try await pause()
        guard id != Self.meID else { throw AppError.validation(String(localized: "You can't report yourself.")) }
        guard seeds.contains(where: { $0.id == id }) else { throw AppError.data(.notFound) }
        reported.insert(id)            // second report of the same person is a no-op
    }
    var reportedIDs: Set<String> { reported }
}

private extension Array {
    func rotatedLeft(by n: Int) -> [Element] { isEmpty ? self : Array(self[(n % count)...] + self[..<(n % count)]) }
}
