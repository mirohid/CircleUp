import Foundation

struct ProfileUseCases: Sendable {
    let repository: ProfileRepository
    let onboarding: OnboardingRepository
    let activities: ActivityRepository
    let details: ActivityDetailRepository
    let circles: CircleRepository
    let people: PeopleRepository
    let media: MediaUploadRepository

    func profile() async throws -> MyProfile { try await repository.profile() }
    func accountInfo() async throws -> AccountInfo { try await repository.accountInfo() }
    func allInterests() async throws -> [Interest] { try await onboarding.fetchInterests() }

    func update(_ u: ProfileUpdate, avatarData: Data?) async throws -> MyProfile {
        var u = u
        u.displayName = u.displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        u.username = u.username.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        u.bio = u.bio.trimmingCharacters(in: .whitespacesAndNewlines)
        u.city = u.city.trimmingCharacters(in: .whitespacesAndNewlines)
        if let e = ProfileRules.nameError(u.displayName) ?? ProfileRules.usernameError(u.username) ?? ProfileRules.bioError(u.bio) ?? ProfileRules.cityError(u.city) {
            throw AppError.validation(e)
        }
        if let avatarData {
            let prepared = try ImageProcessor.prepare(avatarData, maxDimension: 800)
            u.avatar = .replace(url: try await media.upload(prepared, purpose: "avatar"), preview: prepared)
        }
        return try await repository.update(u)
    }

    func setInterests(_ ids: Set<String>) async throws {
        guard ids.count >= SaveInterestsUseCase.minimum else { throw AppError.validation(String(localized: "Pick at least \(SaveInterestsUseCase.minimum) interests.")) }
        guard ids.count <= ProfileRules.maxInterests else { throw AppError.validation(String(localized: "Pick up to \(ProfileRules.maxInterests) interests.")) }
        try await repository.setInterests(ids)
    }

    // MARK: Activities

    func myActivities() async throws -> [MyActivity] { try await details.myActivities() }
    /// Hosting or joined, not yet finished — soonest first.
    func upcoming(now: Date = Date()) async throws -> [MyActivity] {
        try await myActivities().filter { !$0.isPast(at: now) && $0.status != .declined && $0.status != .none }.sorted { $0.activity.startsAt < $1.activity.startsAt }
    }
    /// Finished activities — most recent first.
    func history(now: Date = Date()) async throws -> [MyActivity] {
        try await myActivities().filter { $0.isPast(at: now) && ($0.isHosting || $0.status.isParticipant) }.sorted { $0.activity.startsAt > $1.activity.startsAt }
    }
    func saved() async throws -> [Activity] { try await activities.savedActivities().sorted { $0.startsAt < $1.startsAt } }
    func unsave(_ id: String) async throws { _ = try await activities.setSaved(false, activityID: id) }
    func myCircles() async throws -> [CircleSummary] { try await circles.circles().filter(\.isMember).sorted { $0.name < $1.name } }

    func stats(now: Date = Date()) async throws -> ProfileStats {
        async let mine = myActivities()
        async let mineCircles = myCircles()
        async let connections = people.list(.connections, offset: 0, limit: 500)
        let (acts, cs, conns) = try await (mine, mineCircles, connections)
        return ProfileStats(hosted: acts.filter(\.isHosting).count,
                            attended: acts.filter { $0.isPast(at: now) && ($0.status == .attended || $0.status == .checkedIn) }.count,
                            circles: cs.count, connections: conns.items.count)
    }

    func achievements(stats s: ProfileStats) -> [Achievement] {
        [
            Achievement(id: "first-step", title: String(localized: "First step"), detail: String(localized: "Attend your first activity"), symbol: "figure.walk", progress: s.attended, target: 1),
            Achievement(id: "regular", title: String(localized: "Regular"), detail: String(localized: "Attend 5 activities"), symbol: "flame", progress: s.attended, target: 5),
            Achievement(id: "host", title: String(localized: "Host"), detail: String(localized: "Host an activity"), symbol: "megaphone", progress: s.hosted, target: 1),
            Achievement(id: "community", title: String(localized: "Community builder"), detail: String(localized: "Join 3 Circles"), symbol: "circle.grid.3x3.fill", progress: s.circles, target: 3),
            Achievement(id: "connector", title: String(localized: "Connector"), detail: String(localized: "Make 5 connections"), symbol: "person.2.fill", progress: s.connections, target: 5),
        ]
    }
}

struct NotificationUseCases: Sendable {
    let repository: NotificationRepository
    static let pageSize = 20

    func list(_ category: NotificationCategory?, offset: Int = 0) async throws -> Page<AppNotification> {
        try await repository.notifications(category: category, offset: offset, limit: Self.pageSize)
    }
    func unreadCounts() async throws -> [NotificationCategory: Int] { try await repository.unreadCounts() }
    func totalUnread() async -> Int { ((try? await repository.unreadCounts()) ?? [:]).values.reduce(0, +) }
    func markRead(_ id: String) async throws { try await repository.markRead(id: id) }
    func markAllRead(_ category: NotificationCategory?) async throws { try await repository.markAllRead(category: category) }
    func delete(_ id: String) async throws { try await repository.delete(id: id) }
    func preferences() async throws -> NotificationPreferences { try await repository.preferences() }
    func update(_ p: NotificationPreferences) async throws {
        guard (0...23).contains(p.quietStart), (0...23).contains(p.quietEnd) else { throw AppError.validation(String(localized: "Choose valid quiet hours.")) }
        try await repository.update(p)
    }
}

struct SettingsUseCases: Sendable {
    let repository: SettingsRepository
    let auth: AuthRepository

    func privacy() async throws -> PrivacySettings { try await repository.privacy() }
    func update(_ p: PrivacySettings) async throws { try await repository.update(p) }
    func faqs() async throws -> [FAQ] { try await repository.faqs() }

    func submitSupport(topic: SupportTopic?, message: String, idempotencyKey: String) async throws {
        guard let topic else { throw AppError.validation(String(localized: "Choose a topic.")) }
        let m = message.trimmingCharacters(in: .whitespacesAndNewlines)
        guard m.count >= SupportRules.minMessage else { throw AppError.validation(String(localized: "Tell us a little more (at least \(SupportRules.minMessage) characters).")) }
        guard m.count <= SupportRules.maxMessage else { throw AppError.validation(String(localized: "Please keep it under \(SupportRules.maxMessage) characters.")) }
        try await repository.submitSupportRequest(topic: topic, message: m, idempotencyKey: idempotencyKey)
    }

    func changePassword(current: String, new: String, confirm: String) async throws {
        guard !current.isEmpty else { throw AppError.validation(String(localized: "Enter your current password.")) }
        if let e = Validators.password(new) { throw AppError.validation(e) }
        guard new == confirm else { throw AppError.validation(String(localized: "The passwords don't match.")) }
        guard new != current else { throw AppError.validation(String(localized: "Choose a password you haven't used here before.")) }
        try await auth.changePassword(current: current, new: new)
    }
    func signOutEverywhere() async throws { try await auth.signOutEverywhere() }
    func deleteAccount(password: String) async throws {
        guard !password.isEmpty else { throw AppError.validation(String(localized: "Enter your password to confirm.")) }
        try await auth.deleteAccount(password: password)
    }
}
