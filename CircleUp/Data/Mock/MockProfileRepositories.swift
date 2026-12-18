import Foundation

/// In-memory profile backend. Enforces what the real server must: unique usernames, validation, interest limits.
actor MockProfileRepository: ProfileRepository {
    private var me: MyProfile
    private let auth: MockAuthRepository
    private let latency: Duration
    /// Usernames that already belong to someone else.
    static let takenUsernames: Set<String> = ["admin", "circleup", "maya", "leo", "priya", "support"]

    init(auth: MockAuthRepository, latency: Duration = .milliseconds(300)) {
        self.auth = auth; self.latency = latency
        me = MyProfile(displayName: "Demo User", username: "demo.user", bio: "Weekend hiker, board-game loser, coffee enthusiast.",
                       city: "San Francisco, CA", avatarData: nil, interestIDs: ["hiking", "coffee", "games"],
                       joinedAt: Date().addingTimeInterval(-86400 * 120))
    }

    func profile() async throws -> MyProfile {
        try await Task.sleep(for: latency)
        // The display name lives on the account, so it follows sign-ins as other accounts are used.
        if let name = await auth.currentUser()?.displayName { me.displayName = name }
        return me
    }

    func update(_ u: ProfileUpdate) async throws -> MyProfile {
        try await Task.sleep(for: latency)
        if let e = ProfileRules.nameError(u.displayName) ?? ProfileRules.usernameError(u.username) ?? ProfileRules.bioError(u.bio) ?? ProfileRules.cityError(u.city) {
            throw AppError.validation(e)
        }
        guard u.username == me.username || !Self.takenUsernames.contains(u.username) else { throw AppError.data(.duplicate) }
        me.displayName = u.displayName; me.username = u.username; me.bio = u.bio; me.city = u.city
        switch u.avatar {
        case .keep: break
        case .remove: me.avatarData = nil
        case .replace(_, let preview): me.avatarData = preview
        }
        await auth.updateDisplayName(u.displayName)
        return me
    }

    func setInterests(_ ids: Set<String>) async throws {
        try await Task.sleep(for: latency)
        guard (SaveInterestsUseCase.minimum...ProfileRules.maxInterests).contains(ids.count) else { throw AppError.validation(String(localized: "Choose a valid number of interests.")) }
        me.interestIDs = ids
    }

    func accountInfo() async throws -> AccountInfo {
        try await Task.sleep(for: latency)
        guard let u = await auth.currentUser() else { throw AppError.auth(.sessionExpired) }
        return AccountInfo(userID: u.id.rawValue, email: u.email, isEmailVerified: true, joinedAt: me.joinedAt,
                           signInMethod: u.email.hasPrefix("apple.") ? String(localized: "Sign in with Apple") : String(localized: "Email and password"))
    }
}

actor MockNotificationRepository: NotificationRepository {
    private var items: [AppNotification]
    private var prefs = NotificationPreferences()
    private let latency: Duration

    init(latency: Duration = .milliseconds(300), now: Date = Date()) {
        self.latency = latency
        func n(_ id: String, _ c: NotificationCategory, _ title: String, _ body: String, mins: Double, read: Bool = false, _ t: NotificationTarget) -> AppNotification {
            AppNotification(id: id, category: c, title: title, body: body, createdAt: now.addingTimeInterval(-mins * 60), isRead: read, target: t)
        }
        items = [
            n("n1", .activity, "Reminder: 5K Social Run", "Starts in 1 hour at Embarcadero.", mins: 8, .activity("a2")),
            n("n2", .connection, "Priya Nair wants to connect", "“Loved your hike post!”", mins: 25, .connectionRequests),
            n("n3", .circle, "New post in Sunrise Hikers", "Hana shared the route for Saturday.", mins: 70, .circle("c1")),
            n("n4", .activity, "Board Game Night has new requests", "2 people asked to join.", mins: 150, .activity("a3")),
            n("n5", .circle, "You're invited to Bay Area Hikers", "Maya invited you to join.", mins: 300, .circleInvitations),
            n("n6", .connection, "Sofia Alvarez accepted your request", "You're now connected.", mins: 600, read: true, .user("u3")),
            n("n7", .activity, "Lunchtime Table Tennis is today", "Check in opens an hour before.", mins: 900, read: true, .activity("a16")),
            n("n8", .circle, "Poll closing soon", "Vote in “Next trail?” before it ends.", mins: 1500, read: true, .circle("c1")),
            n("n9", .activity, "Leave a review for Farmers Market Walk", "Tell others how it went.", mins: 2200, read: true, .activity("a15")),
            n("n10", .connection, "Marcus Lee started following you", "", mins: 3000, read: true, .user("u2")),
        ] + (11...30).map { i in
            n("n\(i)", [.activity, .connection, .circle][i % 3], "Earlier update \(i)", "Something happened a while ago.", mins: Double(3000 + i * 400), read: true, .none)
        }
    }

    private func filtered(_ c: NotificationCategory?) -> [AppNotification] {
        items.filter { c == nil || $0.category == c }.sorted { $0.createdAt > $1.createdAt }
    }

    func notifications(category: NotificationCategory?, offset: Int, limit: Int) async throws -> Page<AppNotification> {
        try await Task.sleep(for: latency)
        let all = filtered(category)
        return Page(items: Array(all.dropFirst(offset).prefix(limit)), nextOffset: offset + limit < all.count ? offset + limit : nil)
    }

    func unreadCounts() async throws -> [NotificationCategory: Int] {
        var out: [NotificationCategory: Int] = [:]
        for n in items where !n.isRead { out[n.category, default: 0] += 1 }
        return out
    }

    func markRead(id: String) async throws {
        guard let i = items.firstIndex(where: { $0.id == id }) else { throw AppError.data(.notFound) }
        items[i].isRead = true
    }
    func markAllRead(category: NotificationCategory?) async throws {
        try await Task.sleep(for: latency)
        for i in items.indices where category == nil || items[i].category == category { items[i].isRead = true }
    }
    func delete(id: String) async throws {
        guard let i = items.firstIndex(where: { $0.id == id }) else { throw AppError.data(.notFound) }
        items.remove(at: i)
    }
    func preferences() async throws -> NotificationPreferences { try await Task.sleep(for: latency); return prefs }
    func update(_ p: NotificationPreferences) async throws { try await Task.sleep(for: latency); prefs = p }

    /// Test hook: simulates a server push arriving.
    func inject(_ n: AppNotification) { items.append(n) }
}

actor MockSettingsRepository: SettingsRepository {
    private var privacySettings = PrivacySettings()
    private var submitted: Set<String> = []
    private(set) var supportRequestCount = 0
    private let latency: Duration
    init(latency: Duration = .milliseconds(300)) { self.latency = latency }

    func privacy() async throws -> PrivacySettings { try await Task.sleep(for: latency); return privacySettings }
    func update(_ p: PrivacySettings) async throws { try await Task.sleep(for: latency); privacySettings = p }

    func faqs() async throws -> [FAQ] {
        try await Task.sleep(for: latency)
        return [
            FAQ(id: "f1", question: String(localized: "How do I join an activity?"), answer: String(localized: "Open an activity and tap Join. Some hosts approve requests first, and full activities offer a waitlist.")),
            FAQ(id: "f2", question: String(localized: "Who can see my exact location?"), answer: String(localized: "Public discovery only shows an approximate area. The exact address is shared only with people who have joined the activity.")),
            FAQ(id: "f3", question: String(localized: "How do I block or report someone?"), answer: String(localized: "Open their profile, tap the menu and choose Block or Report. Blocked people can't message you or see your profile.")),
            FAQ(id: "f4", question: String(localized: "How do I cancel an activity I host?"), answer: String(localized: "Open the activity as host, then choose Cancel activity. Participants are notified.")),
            FAQ(id: "f5", question: String(localized: "Can I change who messages me?"), answer: String(localized: "Yes. Go to Settings → Privacy → Who can message you.")),
            FAQ(id: "f6", question: String(localized: "How do I delete my account?"), answer: String(localized: "Go to Settings → Delete account. This is permanent and removes your profile, drafts and messages.")),
        ]
    }

    func submitSupportRequest(topic: SupportTopic, message: String, idempotencyKey: String) async throws {
        try await Task.sleep(for: latency)
        guard submitted.insert(idempotencyKey).inserted else { return }   // a retry never files a duplicate ticket
        supportRequestCount += 1
    }
}
