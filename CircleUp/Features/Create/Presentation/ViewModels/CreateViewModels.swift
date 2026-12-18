import SwiftUI
import Observation

/// Shared by CRT-002 / 003 / 006 / 008 (create) and CRT-011 (edit). One instance per flow, passed through `FlowRef`.
@MainActor @Observable
final class ActivityWizardViewModel: FormViewModel {
    enum Mode: Equatable { case create, edit(id: String) }

    let mode: Mode
    var draft: ActivityDraft { didSet { if attempted { revalidate() } } }
    private(set) var errors: [DraftField: String] = [:]
    private(set) var loadState: LoadState<Void> = .idle
    private(set) var draftSavedAt: Date?
    private var attempted = false
    /// Stable for the whole flow, so a retried publish can never create a duplicate activity.
    private let idempotencyKey = UUID().uuidString

    private let useCases: ActivityCreationUseCases
    private let drafts: DraftUseCases
    private let places: PlaceUseCases
    private let now: @Sendable () -> Date

    // Place search (CRT-003)
    var placeQuery = ""
    private(set) var placeResults: LoadState<[DiscoveryPlace]> = .idle

    init(mode: Mode = .create, draft: ActivityDraft = ActivityDraft(), useCases: ActivityCreationUseCases, drafts: DraftUseCases,
         places: PlaceUseCases, now: @escaping @Sendable () -> Date = { Date() }) {
        self.mode = mode; self.draft = draft; self.useCases = useCases; self.drafts = drafts; self.places = places; self.now = now
    }

    var isEditing: Bool { if case .edit = mode { true } else { false } }
    var editedID: String? { if case .edit(let id) = mode { id } else { nil } }

    // MARK: Validation

    private func basicsErrors() -> [DraftField: String] { DraftValidator.activityBasics(draft, now: isEditing ? .distantPast : now()) }
    private func revalidate() { errors = basicsErrors().merging(DraftValidator.activityLogistics(draft)) { a, _ in a } }

    func validateBasics() -> Bool { attempted = true; revalidate(); return basicsErrors().isEmpty }
    func validateLogistics() -> Bool { attempted = true; revalidate(); return DraftValidator.activityLogistics(draft).isEmpty }

    // MARK: Convenience bindings

    var hasCapacityLimit: Bool {
        get { draft.capacity != nil }
        set { draft.capacity = newValue ? (draft.capacity ?? 10) : nil }
    }
    var isFree: Bool {
        get { (draft.price ?? 0) == 0 }
        set { draft.price = newValue ? nil : (draft.price ?? 5) }
    }

    // MARK: Cover image

    func setCover(_ data: Data?) {
        guard let data else { draft.coverImage = nil; return }
        do { draft.coverImage = try ImageProcessor.prepare(data); error = nil }
        catch { self.error = AppError.from(error) }       // keep the previous cover on failure
    }

    // MARK: Drafts

    /// Silent auto-save when moving between steps. Failure is logged, never blocks the user.
    func autosave() async {
        guard !isEditing, !draft.isBlank else { return }
        draft.updatedAt = now()
        do { try await drafts.save(.activity(draft)); draftSavedAt = now() } catch { AppLogger(.error).error(error, context: "autosave activity draft") }
    }

    func saveDraftExplicitly() async {
        guard !draft.isBlank else { return }
        draft.updatedAt = now()
        _ = await submit { try await drafts.save(.activity(draft)); return true }
        if error == nil { draftSavedAt = now() }
    }

    // MARK: Places

    func searchPlaces() async {
        let q = placeQuery.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { placeResults = .loaded(await places.popular()); return }
        placeResults = .loading
        try? await Task.sleep(for: .milliseconds(250))
        if Task.isCancelled { return }
        do { let r = try await places.search(q); placeResults = r.isEmpty ? .empty : .loaded(r) }
        catch { let e = AppError.from(error); if e != .cancelled { placeResults = .failed(e) } }
    }

    // MARK: Edit

    func loadForEdit() async {
        guard let id = editedID else { return }
        loadState = .loading
        do { draft = try await useCases.loadForEdit(id: id); loadState = .loaded(()) }
        catch { loadState = .failed(AppError.from(error)) }
    }

    // MARK: Submit

    /// Returns the new activity id. On failure the draft and all input are preserved and `error` is set.
    func publish() async -> String? {
        attempted = true; revalidate()
        guard errors.isEmpty else { return nil }
        let d = draft, key = idempotencyKey
        return await submit { try await useCases.publish(d, idempotencyKey: key) }
    }

    func saveChanges() async -> Bool {
        guard let id = editedID else { return false }
        attempted = true; revalidate()
        guard errors.isEmpty else { return false }
        let d = draft
        return await submit { try await useCases.update(id: id, d); return true } ?? false
    }
}

/// CRT-005 / 007 / 009 (create) and CRT-012 (edit).
@MainActor @Observable
final class CircleWizardViewModel: FormViewModel {
    enum Mode: Equatable { case create, edit(id: String) }

    let mode: Mode
    var draft: CircleDraft { didSet { if attempted { errors = DraftValidator.circle(draft) } } }
    private(set) var errors: [DraftField: String] = [:]
    private(set) var loadState: LoadState<Void> = .idle
    var newRule = ""
    private var attempted = false
    private let idempotencyKey = UUID().uuidString
    private let useCases: CircleCreationUseCases
    private let drafts: DraftUseCases

    init(mode: Mode = .create, draft: CircleDraft = CircleDraft(), useCases: CircleCreationUseCases, drafts: DraftUseCases) {
        self.mode = mode; self.draft = draft; self.useCases = useCases; self.drafts = drafts
    }

    var isEditing: Bool { if case .edit = mode { true } else { false } }
    var editedID: String? { if case .edit(let id) = mode { id } else { nil } }
    var canAddRule: Bool { draft.rules.count < 5 && !newRule.trimmingCharacters(in: .whitespaces).isEmpty && newRule.count <= 100 }

    func addRule() { guard canAddRule else { return }; draft.rules.append(newRule.trimmingCharacters(in: .whitespaces)); newRule = "" }
    func removeRule(at offsets: IndexSet) { draft.rules.remove(atOffsets: offsets) }

    func validate() -> Bool { attempted = true; errors = DraftValidator.circle(draft); return errors.isEmpty }

    func setCover(_ data: Data?) {
        guard let data else { draft.coverImage = nil; return }
        do { draft.coverImage = try ImageProcessor.prepare(data); error = nil } catch { self.error = AppError.from(error) }
    }

    func autosave() async {
        guard !isEditing, !draft.isBlank else { return }
        draft.updatedAt = Date()
        do { try await drafts.save(.circle(draft)) } catch { AppLogger(.error).error(error, context: "autosave circle draft") }
    }

    func saveDraftExplicitly() async {
        guard !draft.isBlank else { return }
        draft.updatedAt = Date()
        _ = await submit { try await drafts.save(.circle(draft)); return true }
    }

    func loadForEdit() async {
        guard let id = editedID else { return }
        loadState = .loading
        do { draft = try await useCases.loadForEdit(id: id); loadState = .loaded(()) } catch { loadState = .failed(AppError.from(error)) }
    }

    func publish() async -> String? {
        guard validate() else { return nil }
        let d = draft, key = idempotencyKey
        return await submit { try await useCases.publish(d, idempotencyKey: key) }
    }

    func saveChanges() async -> Bool {
        guard let id = editedID, validate() else { return false }
        let d = draft
        return await submit { try await useCases.update(id: id, d); return true } ?? false
    }
}

/// CRT-004 Create Post (post, poll or announcement).
@MainActor @Observable
final class CreatePostViewModel: FormViewModel {
    var draft: PostDraft { didSet { if attempted { errors = DraftValidator.post(draft) } } }
    private(set) var circles: LoadState<[CircleSummary]> = .idle
    private(set) var canAnnounce = false
    private(set) var errors: [DraftField: String] = [:]
    private var attempted = false
    private let idempotencyKey = UUID().uuidString
    private let getCircles: GetCirclesUseCase
    private let posts: PostUseCases

    init(circleID: String? = nil, getCircles: GetCirclesUseCase, posts: PostUseCases) {
        draft = PostDraft(circleID: circleID); self.getCircles = getCircles; self.posts = posts
    }

    func load() async {
        circles = .loading
        do {
            let mine = try await getCircles().filter(\.isMember)
            circles = mine.isEmpty ? .empty : .loaded(mine)
            if draft.circleID == nil, mine.count == 1 { draft.circleID = mine[0].id }
            await refreshAnnouncePermission()
        } catch { circles = .failed(AppError.from(error)) }
    }

    func select(_ circleID: String) async { draft.circleID = circleID; await refreshAnnouncePermission() }

    private func refreshAnnouncePermission() async {
        guard let id = draft.circleID else { canAnnounce = false; return }
        canAnnounce = await posts.canAnnounce(circleID: id)
        if !canAnnounce, draft.kind == .announcement { draft.kind = .post }
    }

    func setImage(_ data: Data?) {
        guard let data else { draft.image = nil; return }
        do { draft.image = try ImageProcessor.prepare(data); error = nil } catch { self.error = AppError.from(error) }
    }

    var canAddOption: Bool { draft.pollOptions.count < 4 }
    func addOption() { if canAddOption { draft.pollOptions.append("") } }
    func removeOption(at i: Int) { if draft.pollOptions.count > 2 { draft.pollOptions.remove(at: i) } }

    func publish() async -> Bool {
        attempted = true; errors = DraftValidator.post(draft)
        guard errors.isEmpty else { return false }
        let d = draft, key = idempotencyKey
        return await submit { _ = try await posts.publish(d, idempotencyKey: key); return true } ?? false
    }
}

/// CRT-010 Drafts.
@MainActor @Observable
final class DraftsViewModel {
    private(set) var state: LoadState<[Draft]> = .idle
    var error: AppError?
    private let drafts: DraftUseCases
    init(drafts: DraftUseCases) { self.drafts = drafts }

    func load() async {
        if state.value == nil { state = .loading }
        do { let l = try await drafts.list(); state = l.isEmpty ? .empty : .loaded(l) }
        catch { let e = AppError.from(error); if e != .cancelled { state = .failed(e) } }
    }

    func delete(_ draft: Draft) async {
        do {
            try await drafts.delete(id: draft.id)
            let rest = (state.value ?? []).filter { $0.id != draft.id }
            state = rest.isEmpty ? .empty : .loaded(rest)
        } catch { self.error = AppError.from(error) }
    }
}

extension AppContainer {
    func makeActivityWizard(mode: ActivityWizardViewModel.Mode = .create, draft: ActivityDraft = ActivityDraft()) -> ActivityWizardViewModel {
        ActivityWizardViewModel(mode: mode, draft: draft, useCases: createActivity, drafts: self.drafts, places: places)
    }
    func makeCircleWizard(mode: CircleWizardViewModel.Mode = .create, draft: CircleDraft = CircleDraft()) -> CircleWizardViewModel {
        CircleWizardViewModel(mode: mode, draft: draft, useCases: createCircle, drafts: self.drafts)
    }
}
