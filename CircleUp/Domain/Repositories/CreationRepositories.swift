import Foundation

protocol MediaUploadRepository: Sendable {
    /// Uploads already-compressed image data; returns the stored object's URL.
    func upload(_ data: Data, purpose: String) async throws -> URL
}

/// `idempotencyKey` makes retries safe: the same key never creates a second record.
protocol ActivityCreationRepository: Sendable {
    func create(_ draft: ActivityDraft, coverURL: URL?, idempotencyKey: String) async throws -> String
    func update(id: String, _ draft: ActivityDraft, coverURL: URL?) async throws
    func editableDraft(id: String) async throws -> ActivityDraft
}

protocol CircleCreationRepository: Sendable {
    func create(_ draft: CircleDraft, coverURL: URL?, idempotencyKey: String) async throws -> String
    func update(id: String, _ draft: CircleDraft, coverURL: URL?) async throws
    func editableDraft(id: String) async throws -> CircleDraft
}

protocol PostRepository: Sendable {
    func canAnnounce(circleID: String) async -> Bool
    func publish(_ draft: PostDraft, imageURL: URL?, idempotencyKey: String) async throws -> String
}

/// Local, per-user unpublished work. Cleared on sign out.
protocol DraftRepository: Sendable {
    func drafts() async throws -> [Draft]
    func save(_ draft: Draft) async throws
    func delete(id: String) async throws
    func clear() async
}
