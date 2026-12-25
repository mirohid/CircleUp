import Foundation

struct ProfileStats: Equatable, Hashable, Sendable {
    var hosted = 0, attended = 0, circles = 0, connections = 0
}

/// The signed-in user's own profile.
struct MyProfile: Equatable, Hashable, Sendable {
    var displayName: String
    var username: String
    var bio: String
    var city: String
    /// Mock-only convenience; a real backend returns an avatar URL.
    var avatarData: Data?
    var interestIDs: Set<String>
    let joinedAt: Date
}

enum AvatarChange: Equatable, Sendable { case keep, remove, replace(url: URL, preview: Data) }

/// What the edit form submits.
struct ProfileUpdate: Equatable, Sendable {
    var displayName: String
    var username: String
    var bio: String
    var city: String
    var avatar: AvatarChange = .keep
}

enum ProfileRules {
    static let nameRange = 2...50
    static let usernameRange = 3...20
    static let maxBio = 160
    static let maxCity = 60
    static let maxInterests = 12

    static func nameError(_ v: String) -> String? {
        nameRange.contains(v.trimmingCharacters(in: .whitespacesAndNewlines).count) ? nil : String(localized: "Use \(nameRange.lowerBound)–\(nameRange.upperBound) characters.")
    }
    /// Usernames are stored trimmed and lowercased; the same rule applies at sign-up and when editing.
    static func normalizedUsername(_ v: String) -> String { v.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }

    static func usernameError(_ v: String) -> String? {
        let u = v.trimmingCharacters(in: .whitespacesAndNewlines)
        guard usernameRange.contains(u.count) else { return String(localized: "Use \(usernameRange.lowerBound)–\(usernameRange.upperBound) characters.") }
        guard u.range(of: #"^[a-z0-9_.]+$"#, options: .regularExpression) != nil else { return String(localized: "Use lowercase letters, numbers, dots and underscores.") }
        guard !u.hasPrefix("."), !u.hasSuffix(".") else { return String(localized: "Can't start or end with a dot.") }
        return nil
    }
    static func bioError(_ v: String) -> String? { v.count > maxBio ? String(localized: "Keep your bio under \(maxBio) characters.") : nil }
    static func cityError(_ v: String) -> String? { v.count > maxCity ? String(localized: "Keep the city under \(maxCity) characters.") : nil }
}

/// An activity the user hosts or has joined, with their relationship to it.
struct MyActivity: Identifiable, Hashable, Sendable {
    let activity: Activity
    let status: MembershipStatus
    let endsAt: Date
    var id: String { activity.id }
    var isHosting: Bool { status == .hosting }
    func isPast(at now: Date) -> Bool { endsAt <= now }
}

struct Achievement: Identifiable, Hashable, Sendable {
    let id: String
    let title: String
    let detail: String
    let symbol: String
    let progress: Int
    let target: Int
    var isUnlocked: Bool { progress >= target }
    var fraction: Double { target == 0 ? 1 : min(1, Double(progress) / Double(target)) }
}

struct AccountInfo: Equatable, Sendable {
    let userID: String
    let email: String
    let isEmailVerified: Bool
    let joinedAt: Date
    let signInMethod: String
}

/// Who may see parts of the profile / contact the user.
enum Audience: String, CaseIterable, Identifiable, Sendable {
    case everyone, connections, nobody
    var id: String { rawValue }
    var name: String {
        switch self {
        case .everyone: String(localized: "Everyone")
        case .connections: String(localized: "Connections only")
        case .nobody: String(localized: "Only me")
        }
    }
}

struct PrivacySettings: Equatable, Sendable {
    var profileVisibility: Audience = .everyone
    var whoCanMessage: Audience = .connections
    var showCity = true
    var showActivityHistory = true
    var appearInSearch = true
    /// Public discovery only ever uses an approximate area; this only controls whether hosts see your area on join requests.
    var shareApproximateArea = true
}
