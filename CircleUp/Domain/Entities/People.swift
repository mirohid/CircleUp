import Foundation

/// How the signed-in user is related to another person. Server-derived; never inferred on the client.
enum ConnectionState: Hashable, Sendable {
    case isSelf
    case none
    /// I sent a request that is still pending.
    case requestSent(requestID: String)
    /// They sent me a request.
    case requestReceived(requestID: String)
    case connected

    var isConnected: Bool { self == .connected }
}

struct PersonSummary: Identifiable, Hashable, Sendable {
    let id: String
    let name: String
    let headline: String
    /// City-level only. Exact location is never exposed for people.
    let city: String
    let interests: [String]
    var mutualCount: Int
    var connection: ConnectionState
    var isFollowing: Bool
}

struct PersonProfile: Hashable, Sendable {
    var summary: PersonSummary
    let bio: String
    let memberSince: Date
    let hostedCount: Int
    let sharedCircles: [String]
    var connectionCount: Int
    var followerCount: Int
    var followingCount: Int
    var followsMe: Bool
}

struct ConnectionRequest: Identifiable, Hashable, Sendable {
    let id: String
    let person: PersonSummary
    let message: String
    let createdAt: Date
}

struct ConnectionRequests: Hashable, Sendable {
    var received: [ConnectionRequest]
    var sent: [ConnectionRequest]
    var isEmpty: Bool { received.isEmpty && sent.isEmpty }
}

enum PeopleListKind: Hashable, Sendable { case connections, mutuals(of: String), followers(of: String), following(of: String) }

enum PeopleRules {
    static let maxRequestMessage = 200
    static let maxPendingOutgoing = 50
}
