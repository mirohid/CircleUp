import Foundation

extension MediaUploadRepository {
    func uploadIfPresent(_ data: Data?, purpose: String) async throws -> URL? {
        guard let data else { return nil }
        return try await upload(data, purpose: purpose)
    }
}

struct ActivityCreationUseCases: Sendable {
    let repository: ActivityCreationRepository
    let media: MediaUploadRepository
    let drafts: DraftRepository
    let now: @Sendable () -> Date

    init(repository: ActivityCreationRepository, media: MediaUploadRepository, drafts: DraftRepository, now: @escaping @Sendable () -> Date = { Date() }) {
        self.repository = repository; self.media = media; self.drafts = drafts; self.now = now
    }

    func validateBasics(_ d: ActivityDraft) -> [DraftField: String] { DraftValidator.activityBasics(d, now: now()) }
    func validateLogistics(_ d: ActivityDraft) -> [DraftField: String] { DraftValidator.activityLogistics(d) }

    /// Re-validates everything, uploads the cover, creates the activity and removes the draft.
    func publish(_ d: ActivityDraft, idempotencyKey: String) async throws -> String {
        let errors = validateBasics(d).merging(validateLogistics(d)) { a, _ in a }
        if let first = errors.values.sorted().first { throw AppError.validation(first) }
        let cover = try await media.uploadIfPresent(d.coverImage, purpose: "activity-cover")
        let id = try await repository.create(d, coverURL: cover, idempotencyKey: idempotencyKey)
        try? await drafts.delete(id: d.id)       // best effort: a stale draft is harmless
        return id
    }

    func update(id: String, _ d: ActivityDraft) async throws {
        let errors = validateLogistics(d).merging(DraftValidator.activityBasics(d, now: .distantPast)) { a, _ in a }
        if let first = errors.values.sorted().first { throw AppError.validation(first) }
        let cover = try await media.uploadIfPresent(d.coverImage, purpose: "activity-cover")
        try await repository.update(id: id, d, coverURL: cover)
    }

    func loadForEdit(id: String) async throws -> ActivityDraft { try await repository.editableDraft(id: id) }
}

struct CircleCreationUseCases: Sendable {
    let repository: CircleCreationRepository
    let media: MediaUploadRepository
    let drafts: DraftRepository

    func validate(_ d: CircleDraft) -> [DraftField: String] { DraftValidator.circle(d) }

    func publish(_ d: CircleDraft, idempotencyKey: String) async throws -> String {
        if let first = validate(d).values.sorted().first { throw AppError.validation(first) }
        let cover = try await media.uploadIfPresent(d.coverImage, purpose: "circle-cover")
        let id = try await repository.create(d, coverURL: cover, idempotencyKey: idempotencyKey)
        try? await drafts.delete(id: d.id)
        return id
    }

    func update(id: String, _ d: CircleDraft) async throws {
        if let first = validate(d).values.sorted().first { throw AppError.validation(first) }
        let cover = try await media.uploadIfPresent(d.coverImage, purpose: "circle-cover")
        try await repository.update(id: id, d, coverURL: cover)
    }

    func loadForEdit(id: String) async throws -> CircleDraft { try await repository.editableDraft(id: id) }
}

struct PostUseCases: Sendable {
    let repository: PostRepository
    let media: MediaUploadRepository

    func canAnnounce(circleID: String) async -> Bool { await repository.canAnnounce(circleID: circleID) }
    func validate(_ d: PostDraft) -> [DraftField: String] { DraftValidator.post(d) }

    func publish(_ d: PostDraft, idempotencyKey: String) async throws -> String {
        if let first = validate(d).values.sorted().first { throw AppError.validation(first) }
        if d.kind == .announcement, let c = d.circleID, !(await repository.canAnnounce(circleID: c)) { throw AppError.business(.permissionDenied) }
        let url = try await media.uploadIfPresent(d.image, purpose: "post-image")
        return try await repository.publish(d, imageURL: url, idempotencyKey: idempotencyKey)
    }
}

struct DraftUseCases: Sendable {
    let repository: DraftRepository
    func list() async throws -> [Draft] { try await repository.drafts().sorted { $0.updatedAt > $1.updatedAt } }
    func save(_ draft: Draft) async throws { try await repository.save(draft) }
    func delete(id: String) async throws { try await repository.delete(id: id) }
    func clear() async { await repository.clear() }
}
