import Foundation

protocol PeopleRepository: Sendable {
    func profile(id: String) async throws -> PersonProfile
    func discover(query: String, offset: Int, limit: Int) async throws -> Page<PersonSummary>
    func suggestions() async throws -> [PersonSummary]
    func list(_ kind: PeopleListKind, offset: Int, limit: Int) async throws -> Page<PersonSummary>
    func requests() async throws -> ConnectionRequests
    /// Idempotent per key. If the other person already asked to connect, this accepts theirs and returns `.connected`.
    func sendRequest(to id: String, message: String, idempotencyKey: String) async throws -> ConnectionState
    func cancelRequest(id: String) async throws
    func respond(requestID: String, accept: Bool) async throws
    func removeConnection(id: String) async throws
    func setFollowing(_ following: Bool, id: String) async throws
    func block(id: String) async throws
    func unblock(id: String) async throws
    func blockedUsers() async throws -> [PersonSummary]
    func report(id: String, reason: ReportReason, details: String) async throws
}
