import Foundation

/// One in-memory "server" for everything inside a Circle. Enforces the same permission rules the real backend (RLS/RPC) must enforce.
/// Mock only: seed content is generated here, never in views.
actor MockCircleCommunityRepository: CircleDetailRepository, CircleFeedRepository, CircleAdminRepository {
    static let currentUserID = "me"
    static let currentUserName = "You"

    private let circles: MockCircleRepository
    private let activities: ActivityRepository
    private let latency: Duration

    private var status: [String: CircleMembershipStatus] = ["k2": .member, "k4": .invited]
    private var seeded: Set<String> = []
    private var members: [String: [CircleMember]] = [:]
    private var posts: [String: [CirclePost]] = [:]
    private var comments: [String: [PostComment]] = [:]
    private var requests: [String: [MembershipRequest]] = [:]
    private var reports: [String: [ContentReport]] = [:]
    private var log: [String: [ModerationLogEntry]] = [:]
    private var settings: [String: CircleSettings] = [:]
    private var invitations: [CircleInvitation] = []
    private var invited: [String: Set<String>] = [:]
    private var commentKeys: [String: String] = [:]
    private var blocked: Set<String> = []

    init(circles: MockCircleRepository, activities: ActivityRepository, latency: Duration = .milliseconds(350)) {
        self.circles = circles; self.activities = activities; self.latency = latency
    }

    private func pause() async throws { try await Task.sleep(for: latency) }

    // MARK: Roles

    private func myStatus(_ id: String) async -> CircleMembershipStatus {
        if await circles.isAdmin(id) { return .admin }
        return status[id] ?? .none
    }

    private func requireMember(_ id: String) async throws {
        guard await myStatus(id).isMember else { throw AppError.business(.permissionDenied) }
    }
    private func requireModerator(_ id: String) async throws {
        guard await myStatus(id).canModerate else { throw AppError.business(.permissionDenied) }
    }
    private func requireAdmin(_ id: String) async throws {
        guard await myStatus(id).isAdmin else { throw AppError.business(.permissionDenied) }
    }

    // MARK: Seeding

    private func seedIfNeeded(_ id: String) async throws {
        guard !seeded.contains(id) else { return }
        guard let c = await circles.summary(id: id) else { throw AppError.data(.notFound) }
        seeded.insert(id)
        let now = Date()
        let isDemo = !id.hasPrefix("k-")          // circles created in-app start empty: just you, as admin
        let names = ["Priya Nair", "Marcus Lee", "Sofia Alvarez", "Tom Becker", "Aiko Tanaka", "Dana Okafor", "Leo Rossi", "Hana Kim"]
        var list = (isDemo ? names : []).enumerated().map { i, n in
            CircleMember(id: "u\(i + 1)", name: n, role: i == 0 ? .admin : i == 1 ? .moderator : .member,
                         joinedAt: now.addingTimeInterval(-Double(i + 1) * 86400 * 9), bio: "Loves \(c.category.name.lowercased()) and good company.",
                         interests: [c.category.name, "Community"])
        }
        if await myStatus(id).isMember {
            list.append(CircleMember(id: Self.currentUserID, name: Self.currentUserName, role: await myStatus(id) == .admin ? .admin : .member,
                                     joinedAt: now, bio: "", interests: [], isCurrentUser: true))
        }
        members[id] = list

        let announcement = CirclePost(id: "\(id)-p1", circleID: id, authorID: "u1", authorName: "Priya Nair", kind: .announcement,
            body: "Welcome to \(c.name)! Please read the community rules and introduce yourself.", createdAt: now.addingTimeInterval(-86400 * 3),
            likeCount: 24, likedByMe: false, commentCount: 2, isPinned: true, poll: nil, isHidden: false)
        let poll = CirclePost(id: "\(id)-p2", circleID: id, authorID: "u2", authorName: "Marcus Lee", kind: .poll, body: "When should we meet next?",
            createdAt: now.addingTimeInterval(-3600 * 20), likeCount: 6, likedByMe: false, commentCount: 0, isPinned: false,
            poll: Poll(options: [PollOption(id: "o1", text: "Saturday morning", votes: 14), PollOption(id: "o2", text: "Sunday afternoon", votes: 9), PollOption(id: "o3", text: "Weekday evening", votes: 5)], myVoteID: nil), isHidden: false)
        let plain = CirclePost(id: "\(id)-p3", circleID: id, authorID: "u3", authorName: "Sofia Alvarez", kind: .post,
            body: "Had a great time at last week's meetup. Thanks everyone who came — the next one will be even better!", createdAt: now.addingTimeInterval(-3600 * 5),
            likeCount: 11, likedByMe: false, commentCount: 1, isPinned: false, poll: nil, isHidden: false)
        posts[id] = isDemo ? [announcement, poll, plain] : []
        comments[id] = !isDemo ? [] : [
            PostComment(id: "\(id)-c1", postID: announcement.id, parentID: nil, authorID: "u3", authorName: "Sofia Alvarez", body: "Thanks for organising this!", createdAt: now.addingTimeInterval(-86400 * 2), likeCount: 3, likedByMe: false, isHidden: false),
            PostComment(id: "\(id)-c2", postID: announcement.id, parentID: "\(id)-c1", authorID: "u1", authorName: "Priya Nair", body: "Glad to have you here.", createdAt: now.addingTimeInterval(-86400), likeCount: 1, likedByMe: false, isHidden: false),
            PostComment(id: "\(id)-c3", postID: plain.id, parentID: nil, authorID: "u4", authorName: "Tom Becker", body: "Count me in for the next one.", createdAt: now.addingTimeInterval(-3600 * 3), likeCount: 0, likedByMe: false, isHidden: false),
        ]
        let s = settings[id] ?? CircleSettings()
        var st = s
        if let p = await circles.storedPrivacy(id: id) { st.isPrivate = p.isPrivate; st.requiresApproval = p.approval }
        else if id == "k3" { st.requiresApproval = true }
        else if id == "k5" { st.isPrivate = true; st.requiresApproval = true }
        settings[id] = st
        if id == "k1" {
            requests[id] = [MembershipRequest(id: "r1", name: "Jordan Smith", message: "Hi! I just moved to the city and love hiking.", createdAt: now.addingTimeInterval(-7200)),
                            MembershipRequest(id: "r2", name: "Mei Chen", message: "", createdAt: now.addingTimeInterval(-86400))]
            reports[id] = [ContentReport(id: "rp1", circleID: id, target: .post("\(id)-p3"), preview: plain.body, reason: .spam, details: "Looks promotional.", reporterName: "Leo Rossi", createdAt: now.addingTimeInterval(-5400), status: .open),
                           ContentReport(id: "rp2", circleID: id, target: .comment("\(id)-c3"), preview: "Count me in for the next one.", reason: .harassment, details: "", reporterName: "Hana Kim", createdAt: now.addingTimeInterval(-86400), status: .open)]
            log[id] = [ModerationLogEntry(id: "l1", action: .removeMember, summary: "Removed a spam account", moderatorName: "Priya Nair", createdAt: now.addingTimeInterval(-86400 * 4))]
        }
        if id == "k4", invitations.isEmpty { invitations = [CircleInvitation(id: "inv1", circle: c, invitedBy: "Priya Nair", createdAt: now.addingTimeInterval(-3600))] }
    }

    // MARK: CircleDetailRepository

    func detail(id: String) async throws -> CircleDetail {
        try await pause()
        try await seedIfNeeded(id)
        guard let c = await circles.summary(id: id) else { throw AppError.data(.notFound) }
        let mine = await myStatus(id)
        let st = settings[id] ?? CircleSettings()
        let rules = await circles.storedRules(id: id) ?? ["Be kind and respectful.", "No spam or self-promotion.", "Keep activities safe and inclusive."]
        let acts = (try? await circleActivities(c)) ?? []
        return CircleDetail(summary: CircleSummary(id: c.id, name: c.name, summary: c.summary, category: c.category, memberCount: c.memberCount, isMember: mine.isMember),
                            about: c.summary + " We're a friendly community that meets regularly, online and in person.",
                            rules: rules, isPrivate: st.isPrivate, requiresApproval: st.requiresApproval, myStatus: mine,
                            activityCount: acts.count, createdAt: Date().addingTimeInterval(-86400 * 120),
                            invitedBy: mine == .invited ? "Priya Nair" : nil, settings: st)
    }

    func join(id: String, message: String) async throws -> CircleMembershipStatus {
        try await pause(); try await seedIfNeeded(id)
        let st = settings[id] ?? CircleSettings()
        let mine = await myStatus(id)
        if mine.isMember { throw AppError.business(.alreadyMember) }
        if mine == .requested { throw AppError.business(.alreadyRequested) }
        if st.requiresApproval && mine != .invited {
            status[id] = .requested
            requests[id, default: []].insert(MembershipRequest(id: "r-\(UUID().uuidString.prefix(6))", name: Self.currentUserName, message: message, createdAt: Date()), at: 0)
            return .requested
        }
        await becomeMember(id)
        return .member
    }

    private func becomeMember(_ id: String) async {
        status[id] = .member
        invitations.removeAll { $0.circle.id == id }
        if var list = members[id], !list.contains(where: { $0.id == Self.currentUserID }) {
            list.append(CircleMember(id: Self.currentUserID, name: Self.currentUserName, role: .member, joinedAt: Date(), bio: "", interests: [], isCurrentUser: true))
            members[id] = list
        }
        await circles.setMembership(id: id, isMember: true)
    }

    func leave(id: String) async throws {
        try await pause()
        let mine = await myStatus(id)
        if mine == .requested {
            status[id] = CircleMembershipStatus.none
            requests[id]?.removeAll { $0.name == Self.currentUserName }
            return
        }
        guard mine.isMember else { throw AppError.business(.permissionDenied) }
        // The last admin can't walk away and orphan the Circle.
        let otherAdmins = (members[id] ?? []).filter { $0.role == .admin && $0.id != Self.currentUserID }
        if mine == .admin, otherAdmins.isEmpty {
            throw AppError.validation(String(localized: "Make another member an admin before you leave."))
        }
        status[id] = CircleMembershipStatus.none
        members[id]?.removeAll { $0.id == Self.currentUserID }
        await circles.setMembership(id: id, isMember: false)
    }

    func members(id: String, offset: Int, limit: Int) async throws -> Page<CircleMember> {
        try await pause(); try await seedIfNeeded(id)
        let st = settings[id] ?? CircleSettings()
        if st.isPrivate { try await requireMember(id) }
        let sorted = (members[id] ?? []).filter { !blocked.contains($0.id) }.sorted { ($0.role, $0.name) > ($1.role, $1.name) }
        let slice = Array(sorted.dropFirst(offset).prefix(limit))
        return Page(items: slice, nextOffset: offset + limit < sorted.count ? offset + limit : nil)
    }

    private func circleActivities(_ c: CircleSummary) async throws -> [Activity] {
        var f = ActivityFilter(); f.categories = [c.category]; f.maxDistanceKm = 100
        let place = MockPlaceRepository.places[0]
        return try await activities.search(f, near: place, offset: 0, limit: 20).items
    }

    func activities(id: String) async throws -> [Activity] {
        try await pause(); try await seedIfNeeded(id)
        if (settings[id] ?? CircleSettings()).isPrivate { try await requireMember(id) }
        guard let c = await circles.summary(id: id) else { throw AppError.data(.notFound) }
        return try await circleActivities(c)
    }

    func updateNotifications(id: String, enabled: Bool) async throws {
        try await pause(); try await requireMember(id)
        settings[id, default: CircleSettings()].notificationsEnabled = enabled
    }

    func invitations() async throws -> [CircleInvitation] {
        try await pause()
        try await seedIfNeeded("k4")
        return invitations.filter { status[$0.circle.id] == .invited }
    }

    func respond(invitationID: String, accept: Bool) async throws {
        try await pause()
        guard let inv = invitations.first(where: { $0.id == invitationID }) else { throw AppError.data(.notFound) }
        invitations.removeAll { $0.id == invitationID }
        if accept { await becomeMember(inv.circle.id) } else { status[inv.circle.id] = CircleMembershipStatus.none }
    }

    // MARK: CircleFeedRepository

    private func visiblePosts(_ id: String) async -> [CirclePost] {
        let mod = await myStatus(id).canModerate
        return (posts[id] ?? []).filter { mod || !$0.isHidden }
    }

    func feed(circleID: String, kind: PostDraft.Kind?, offset: Int, limit: Int) async throws -> Page<CirclePost> {
        try await pause(); try await seedIfNeeded(circleID)
        if (settings[circleID] ?? CircleSettings()).isPrivate { try await requireMember(circleID) }
        let all = await visiblePosts(circleID).filter { kind == nil || $0.kind == kind }
            .sorted { ($0.isPinned ? 1 : 0, $0.createdAt) > ($1.isPinned ? 1 : 0, $1.createdAt) }
        let slice = Array(all.dropFirst(offset).prefix(limit))
        return Page(items: slice, nextOffset: offset + limit < all.count ? offset + limit : nil)
    }

    /// Finds a post, loading its Circle first when the app opens a post directly (deep link / notification).
    private func locate(_ postID: String) async -> (circle: String, index: Int)? {
        func search() -> (String, Int)? {
            for (cid, list) in posts { if let i = list.firstIndex(where: { $0.id == postID }) { return (cid, i) } }
            return nil
        }
        if let hit = search() { return hit }
        if let r = postID.range(of: "-p", options: .backwards) { try? await seedIfNeeded(String(postID[..<r.lowerBound])) }
        return search()
    }

    func post(id: String) async throws -> CirclePost {
        try await pause()
        guard let (cid, i) = await locate(id) else { throw AppError.data(.notFound) }
        if (settings[cid] ?? CircleSettings()).isPrivate { try await requireMember(cid) }
        let p = posts[cid]![i]
        if p.isHidden, !(await myStatus(cid).canModerate) { throw AppError.data(.notFound) }
        return p
    }

    func comments(postID: String) async throws -> [PostComment] {
        try await pause()
        guard let (cid, _) = await locate(postID) else { throw AppError.data(.notFound) }
        if (settings[cid] ?? CircleSettings()).isPrivate { try await requireMember(cid) }
        let mod = await myStatus(cid).canModerate
        return (comments[cid] ?? []).filter { $0.postID == postID && (mod || !$0.isHidden) }.sorted { $0.createdAt < $1.createdAt }
    }

    func addComment(postID: String, body: String, parentID: String?, idempotencyKey: String) async throws -> PostComment {
        try await pause()
        guard let (cid, i) = await locate(postID) else { throw AppError.data(.notFound) }
        try await requireMember(cid)
        if let existing = commentKeys[idempotencyKey], let c = comments[cid]?.first(where: { $0.id == existing }) { return c }
        let c = PostComment(id: "c-\(UUID().uuidString.prefix(8))", postID: postID, parentID: parentID, authorID: Self.currentUserID,
                            authorName: Self.currentUserName, body: body, createdAt: Date(), likeCount: 0, likedByMe: false, isHidden: false)
        comments[cid, default: []].append(c)
        posts[cid]![i].commentCount += 1
        commentKeys[idempotencyKey] = c.id
        return c
    }

    func setPostLiked(_ liked: Bool, postID: String) async throws -> CirclePost {
        try await pause()
        guard let (cid, i) = await locate(postID) else { throw AppError.data(.notFound) }
        try await requireMember(cid)
        var p = posts[cid]![i]
        if p.likedByMe != liked { p.likedByMe = liked; p.likeCount = max(0, p.likeCount + (liked ? 1 : -1)) }
        posts[cid]![i] = p
        return p
    }

    func setCommentLiked(_ liked: Bool, commentID: String) async throws -> PostComment {
        try await pause()
        for (cid, list) in comments {
            if let i = list.firstIndex(where: { $0.id == commentID }) {
                try await requireMember(cid)
                var c = list[i]
                if c.likedByMe != liked { c.likedByMe = liked; c.likeCount = max(0, c.likeCount + (liked ? 1 : -1)) }
                comments[cid]![i] = c
                return c
            }
        }
        throw AppError.data(.notFound)
    }

    func vote(postID: String, optionID: String) async throws -> CirclePost {
        try await pause()
        guard let (cid, i) = await locate(postID) else { throw AppError.data(.notFound) }
        try await requireMember(cid)
        var p = posts[cid]![i]
        guard var poll = p.poll, let new = poll.options.firstIndex(where: { $0.id == optionID }) else { throw AppError.data(.notFound) }
        if let old = poll.myVoteID, let oi = poll.options.firstIndex(where: { $0.id == old }) { poll.options[oi].votes -= 1 }
        if poll.myVoteID == optionID { poll.myVoteID = nil }          // tapping your vote again retracts it
        else { poll.options[new].votes += 1; poll.myVoteID = optionID }
        p.poll = poll
        posts[cid]![i] = p
        return p
    }

    func report(target: ReportTarget, circleID: String, reason: ReportReason, details: String) async throws {
        try await pause(); try await seedIfNeeded(circleID)
        try await requireMember(circleID)
        let preview: String
        switch target {
        case .post(let id): preview = posts[circleID]?.first { $0.id == id }?.body ?? ""
        case .comment(let id): preview = comments[circleID]?.first { $0.id == id }?.body ?? ""
        case .member(let id): preview = members[circleID]?.first { $0.id == id }?.name ?? ""
        }
        if case .member(let id) = target, id == Self.currentUserID { throw AppError.validation(String(localized: "You can't report yourself.")) }
        // Same reporter + target is a no-op, so retries and double taps never spam moderators.
        if reports[circleID]?.contains(where: { $0.target == target && $0.reporterName == Self.currentUserName && $0.status == .open }) == true { return }
        reports[circleID, default: []].insert(ContentReport(id: "rp-\(UUID().uuidString.prefix(6))", circleID: circleID, target: target, preview: preview, reason: reason,
                                                            details: details, reporterName: Self.currentUserName, createdAt: Date(), status: .open), at: 0)
    }

    // MARK: CircleAdminRepository

    func joinRequests(circleID: String) async throws -> [MembershipRequest] {
        try await pause(); try await seedIfNeeded(circleID); try await requireModerator(circleID)
        return requests[circleID] ?? []
    }

    func decide(circleID: String, requestID: String, approve: Bool) async throws {
        try await pause(); try await requireModerator(circleID)
        guard let r = requests[circleID]?.first(where: { $0.id == requestID }) else { throw AppError.data(.notFound) }
        requests[circleID]?.removeAll { $0.id == requestID }
        if approve {
            members[circleID, default: []].append(CircleMember(id: "n-\(requestID)", name: r.name, role: .member, joinedAt: Date(), bio: "", interests: []))
            await circles.adjustMemberCount(id: circleID, by: 1)
        }
    }

    func reports(circleID: String) async throws -> [ContentReport] {
        try await pause(); try await seedIfNeeded(circleID); try await requireModerator(circleID)
        return (reports[circleID] ?? []).sorted { $0.createdAt > $1.createdAt }
    }

    func resolve(reportID: String, circleID: String, action: ModerationAction) async throws {
        try await pause(); try await requireModerator(circleID)
        guard let i = reports[circleID]?.firstIndex(where: { $0.id == reportID }) else { throw AppError.data(.notFound) }
        let r = reports[circleID]![i]
        switch action {
        case .hideContent:
            switch r.target {
            case .post(let id): if let pi = posts[circleID]?.firstIndex(where: { $0.id == id }) { posts[circleID]![pi].isHidden = true }
            case .comment(let id): if let ci = comments[circleID]?.firstIndex(where: { $0.id == id }) { comments[circleID]![ci].isHidden = true }
            case .member: break
            }
        case .dismissReport: break
        default: throw AppError.validation(String(localized: "That action isn't available for reports."))
        }
        reports[circleID]![i].status = .resolved
        let who = (members[circleID] ?? []).first { $0.id == Self.currentUserID }?.name ?? Self.currentUserName
        log[circleID, default: []].insert(ModerationLogEntry(id: "l-\(UUID().uuidString.prefix(6))", action: action, summary: String(r.preview.prefix(60)), moderatorName: who, createdAt: Date()), at: 0)
    }

    func moderationLog(circleID: String) async throws -> [ModerationLogEntry] {
        try await pause(); try await seedIfNeeded(circleID); try await requireModerator(circleID)
        return log[circleID] ?? []
    }

    func setRole(circleID: String, memberID: String, role: CircleRole) async throws {
        try await pause(); try await requireAdmin(circleID)
        guard memberID != Self.currentUserID else { throw AppError.validation(String(localized: "You can't change your own role.")) }
        guard let i = members[circleID]?.firstIndex(where: { $0.id == memberID }) else { throw AppError.data(.notFound) }
        let old = members[circleID]![i].role
        members[circleID]![i].role = role
        log[circleID, default: []].insert(ModerationLogEntry(id: "l-\(UUID().uuidString.prefix(6))", action: role > old ? .promote : .demote,
                                                            summary: "\(members[circleID]![i].name) → \(role.name)", moderatorName: Self.currentUserName, createdAt: Date()), at: 0)
    }

    func removeMember(circleID: String, memberID: String) async throws {
        try await pause(); try await requireModerator(circleID)
        guard let m = members[circleID]?.first(where: { $0.id == memberID }) else { throw AppError.data(.notFound) }
        guard memberID != Self.currentUserID else { throw AppError.validation(String(localized: "Use Leave Circle to remove yourself.")) }
        // Moderators can only remove regular members; admins can remove anyone but themselves.
        if await myStatus(circleID) == .moderator, m.role != .member { throw AppError.business(.permissionDenied) }
        members[circleID]?.removeAll { $0.id == memberID }
        await circles.adjustMemberCount(id: circleID, by: -1)
        log[circleID, default: []].insert(ModerationLogEntry(id: "l-\(UUID().uuidString.prefix(6))", action: .removeMember, summary: m.name, moderatorName: Self.currentUserName, createdAt: Date()), at: 0)
    }

    func updateSettings(circleID: String, _ s: CircleSettings) async throws {
        try await pause(); try await requireAdmin(circleID)
        var next = s; next.notificationsEnabled = settings[circleID]?.notificationsEnabled ?? true
        settings[circleID] = next
    }

    func invitablePeople(circleID: String, query: String) async throws -> [InvitablePerson] {
        try await pause(); try await requireMember(circleID); try await seedIfNeeded(circleID)
        let all = [("p1", "Alex Morgan", 4), ("p2", "Bianca Rossi", 2), ("p3", "Chris Oduya", 6), ("p4", "Dev Patel", 1), ("p5", "Elena Petrova", 3), ("p6", "Farah Haddad", 0)]
        let already = Set(members[circleID]?.map(\.id) ?? []).union(invited[circleID] ?? [])
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        return all.filter { !already.contains($0.0) && (q.isEmpty || $0.1.lowercased().contains(q)) }.map { InvitablePerson(id: $0.0, name: $0.1, mutuals: $0.2) }
    }

    func invite(circleID: String, personIDs: [String]) async throws {
        try await pause()
        try await requireMember(circleID)
        let st = settings[circleID] ?? CircleSettings()
        // Private Circles: only moderators/admins may invite.
        if st.isPrivate, !(await myStatus(circleID).canModerate) { throw AppError.business(.permissionDenied) }
        invited[circleID, default: []].formUnion(personIDs)
    }

    /// Lets the Create flow's own post show up in the feed.
    func addPublished(circleID: String, post: CirclePost) async {
        try? await seedIfNeeded(circleID)          // seed first so the new post isn't overwritten later
        posts[circleID, default: []].insert(post, at: 0)
    }
}
