import Foundation

struct UserID: Hashable, Sendable, RawRepresentable, Codable {
    let rawValue: String
    init(rawValue: String) { self.rawValue = rawValue }
    init(_ value: String) { rawValue = value }
}

struct User: Equatable, Identifiable, Sendable {
    let id: UserID
    var email: String
    var displayName: String
    var onboardingCompleted: Bool
}

struct Interest: Equatable, Identifiable, Hashable, Sendable {
    let id: String
    let name: String
    /// SF Symbol name.
    let symbol: String
}

struct ProfileSetup: Equatable, Sendable {
    var displayName: String
    var username: String
    var bio: String
    var avatarData: Data?
}

/// Why an OTP is being verified.
enum OTPPurpose: String, Sendable { case emailVerification, passwordReset }

enum SocialProvider: String, Sendable { case apple }
