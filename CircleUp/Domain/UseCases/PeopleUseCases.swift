import Foundation

struct PeopleUseCases: Sendable {
    let repository: PeopleRepository
    static let pageSize = 20

    func profile(id: String) async throws -> PersonProfile { try await repository.profile(id: id) }

    func discover(query: String, offset: Int = 0) async throws -> Page<PersonSummary> {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard q.count <= 60 else { throw AppError.validation(String(localized: "Search is limited to 60 characters.")) }
        return try await repository.discover(query: q, offset: offset, limit: Self.pageSize)
    }

    func suggestions() async throws -> [PersonSummary] { try await repository.suggestions() }
    func list(_ kind: PeopleListKind, offset: Int = 0) async throws -> Page<PersonSummary> { try await repository.list(kind, offset: offset, limit: Self.pageSize) }
    func requests() async throws -> ConnectionRequests { try await repository.requests() }

    func sendRequest(to person: PersonSummary, message: String, idempotencyKey: String) async throws -> ConnectionState {
        let m = message.trimmingCharacters(in: .whitespacesAndNewlines)
        guard person.connection != .isSelf else { throw AppError.validation(String(localized: "You can't connect with yourself.")) }
        guard m.count <= PeopleRules.maxRequestMessage else {
            throw AppError.validation(String(localized: "Keep your message under \(PeopleRules.maxRequestMessage) characters."))
        }
        return try await repository.sendRequest(to: person.id, message: m, idempotencyKey: idempotencyKey)
    }

    func cancelRequest(id: String) async throws { try await repository.cancelRequest(id: id) }
    func respond(requestID: String, accept: Bool) async throws { try await repository.respond(requestID: requestID, accept: accept) }
    func removeConnection(_ p: PersonSummary) async throws { try await repository.removeConnection(id: p.id) }
    func setFollowing(_ on: Bool, person: PersonSummary) async throws {
        guard person.connection != .isSelf else { throw AppError.validation(String(localized: "You can't follow yourself.")) }
        try await repository.setFollowing(on, id: person.id)
    }
    func block(_ id: String) async throws { try await repository.block(id: id) }
    func unblock(_ id: String) async throws { try await repository.unblock(id: id) }
    func blockedUsers() async throws -> [PersonSummary] { try await repository.blockedUsers() }

    func report(id: String, reason: ReportReason?, details: String) async throws {
        guard let reason else { throw AppError.validation(String(localized: "Choose a reason.")) }
        guard details.count <= 500 else { throw AppError.validation(String(localized: "Please keep details under 500 characters.")) }
        try await repository.report(id: id, reason: reason, details: details)
    }
}
