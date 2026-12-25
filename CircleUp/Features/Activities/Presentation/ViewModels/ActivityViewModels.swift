import Foundation
import Observation

/// Base for every screen scoped to one activity: loads the detail and exposes typed state.
@MainActor @Observable
class ActivityScopedViewModel: FormViewModel {
    let activityID: String
    let useCases: ActivityDetailUseCases
    fileprivate(set) var detailState: LoadState<ActivityDetail> = .idle

    init(activityID: String, useCases: ActivityDetailUseCases) { self.activityID = activityID; self.useCases = useCases }

    var detail: ActivityDetail? { detailState.value }

    /// First load shows a skeleton; later calls refresh silently and keep stale content on failure.
    func loadDetail() async {
        if detail == nil { detailState = .loading }
        do { detailState = .loaded(try await useCases.detail(id: activityID)) }
        catch {
            let e = AppError.from(error)
            if e != .cancelled, detail == nil { detailState = .failed(e) }
        }
    }
}

/// ACT-001 Activity Details (+ previews of participants and reviews).
@MainActor @Observable
final class ActivityDetailViewModel: ActivityScopedViewModel {
    private(set) var participantsPreview: [Participant] = []
    private(set) var reviewsPreview: [ActivityReview] = []
    private(set) var previewsFailed = false
    private let setSaved: SetActivitySavedUseCase
    /// Raised after a successful save so the view can present ACT-017.
    var justSaved = false

    init(activityID: String, useCases: ActivityDetailUseCases, setSaved: SetActivitySavedUseCase) {
        self.setSaved = setSaved; super.init(activityID: activityID, useCases: useCases)
    }

    func load() async {
        await loadDetail()
        guard detail != nil else { return }
        // Partial content: previews failing must not break the whole screen.
        async let p = try? useCases.participants(id: activityID)
        async let r = try? useCases.reviews(id: activityID)
        let (people, reviews) = await (p, r)
        previewsFailed = people == nil || reviews == nil
        participantsPreview = Array((people ?? []).prefix(6)); reviewsPreview = Array((reviews ?? []).prefix(2))
    }

    func toggleSave() async {
        guard let d = detail else { return }
        let target = !d.activity.isSaved
        patch(saved: target)
        do { _ = try await setSaved(target, activityID: activityID); justSaved = target } catch {
            patch(saved: !target); self.error = AppError.from(error)
        }
    }

    private func patch(saved: Bool) {
        guard let d = detail else { return }
        var a = d.activity; a.isSaved = saved
        detailState = .loaded(ActivityDetail(activity: a, about: d.about, host: d.host, endsAt: d.endsAt, exactAddress: d.exactAddress,
            requiresApproval: d.requiresApproval, waitlistCount: d.waitlistCount, rules: d.rules, myStatus: d.myStatus,
            cancellationReason: d.cancellationReason, averageRating: d.averageRating, reviewCount: d.reviewCount,
            checkInCode: d.checkInCode, isCancelled: d.isCancelled))
    }
}

/// ACT-003 Join Confirmation and ACT-004 Join Request Status.
@MainActor @Observable
final class JoinViewModel: ActivityScopedViewModel {
    var message = ""
    var agreedToRules = false
    private(set) var result: MembershipStatus?

    var canSubmit: Bool { agreedToRules && message.count <= 300 }

    func join() async -> MembershipStatus? {
        guard canSubmit else { return nil }
        let m = message
        let status = await submit { try await useCases.join(id: activityID, message: m) }
        if let status { result = status; await loadDetail() }
        return status
    }

    func withdraw() async -> Bool {
        let ok: Bool? = await submit { try await useCases.leave(id: activityID); return true }
        if ok == true { await loadDetail() }
        return ok ?? false
    }
}

/// ACT-005 Participants and ACT-011 Waitlist.
@MainActor @Observable
final class ParticipantListViewModel: ActivityScopedViewModel {
    enum Kind { case participants, waitlist }
    private(set) var state: LoadState<[Participant]> = .idle
    let kind: Kind

    init(activityID: String, kind: Kind, useCases: ActivityDetailUseCases) { self.kind = kind; super.init(activityID: activityID, useCases: useCases) }

    func load() async {
        if state.value == nil { state = .loading }
        do {
            let list = kind == .participants ? try await useCases.participants(id: activityID) : try await useCases.waitlist(id: activityID)
            state = list.isEmpty ? .empty : .loaded(list)
        } catch { let e = AppError.from(error); if e != .cancelled, state.value == nil { state = .failed(e) } }
    }
}

/// ACT-020 Manage Join Requests (host).
@MainActor @Observable
final class JoinRequestsViewModel: ActivityScopedViewModel {
    private(set) var state: LoadState<[JoinRequest]> = .idle
    private(set) var deciding: Set<String> = []

    func load() async {
        if state.value == nil { state = .loading }
        do { let l = try await useCases.joinRequests(id: activityID); state = l.isEmpty ? .empty : .loaded(l) }
        catch { let e = AppError.from(error); if e != .cancelled, state.value == nil { state = .failed(e) } }
    }

    func decide(_ request: JoinRequest, approve: Bool) async {
        guard !deciding.contains(request.id) else { return }   // no duplicate decisions
        deciding.insert(request.id); error = nil
        defer { deciding.remove(request.id) }
        do {
            try await useCases.decide(activityID: activityID, requestID: request.id, approve: approve)
            let rest = (state.value ?? []).filter { $0.id != request.id }
            state = rest.isEmpty ? .empty : .loaded(rest)
        } catch { self.error = AppError.from(error) }
    }
}

/// ACT-008 Activity Reviews.
@MainActor @Observable
final class ReviewsViewModel: ActivityScopedViewModel {
    private(set) var state: LoadState<[ActivityReview]> = .idle

    func load() async {
        await loadDetail()
        if state.value == nil { state = .loading }
        do { let r = try await useCases.reviews(id: activityID); state = r.isEmpty ? .empty : .loaded(r) }
        catch { let e = AppError.from(error); if e != .cancelled, state.value == nil { state = .failed(e) } }
    }
}

/// ACT-009 Write Review.
@MainActor @Observable
final class WriteReviewViewModel: ActivityScopedViewModel {
    var rating = 0
    var text = ""
    var canSubmit: Bool { rating > 0 && text.count <= 500 }

    func submit() async -> Bool {
        let (r, t) = (rating, text)
        return await submit { _ = try await useCases.submitReview(id: activityID, rating: r, text: t); return true } ?? false
    }
}

/// ACT-010 Host Dashboard.
@MainActor @Observable
final class HostDashboardViewModel: ActivityScopedViewModel {
    private(set) var pendingRequests = 0

    func load() async {
        await loadDetail()
        guard detail?.isHost == true else { return }
        pendingRequests = (try? await useCases.joinRequests(id: activityID).count) ?? pendingRequests
    }
}

/// ACT-012 Cancellation: hosts cancel the activity, attendees leave it.
@MainActor @Observable
final class CancellationViewModel: ActivityScopedViewModel {
    var reason = ""

    func confirm() async -> Bool {
        guard let d = detail else { return false }
        let r = reason
        let isHost = d.isHost
        return await submit {
            if isHost { try await useCases.cancel(id: activityID, reason: r) } else { try await useCases.leave(id: activityID) }
            return true
        } ?? false
    }
}

/// ACT-013 Check-In.
@MainActor @Observable
final class CheckInViewModel: ActivityScopedViewModel {
    static let codeLength = 4
    var code = "" { didSet { let clean = CodeField.sanitize(code, length: Self.codeLength); if clean != code { code = clean } } }
    var canSubmit: Bool { code.count == Self.codeLength && !isSubmitting }
    func checkIn() async -> Bool {
        guard canSubmit else { return false }
        let c = code
        let ok: Bool? = await submit { try await useCases.checkIn(id: activityID, code: c); return true }
        if ok == true { await loadDetail() }
        return ok ?? false
    }
}

/// ACT-014 Attendance Confirmation.
@MainActor @Observable
final class AttendanceViewModel: ActivityScopedViewModel {
    func confirm(attended: Bool) async -> Bool {
        let ok: Bool? = await submit { try await useCases.confirmAttendance(id: activityID, attended: attended); return true }
        if ok == true { await loadDetail() }
        return ok ?? false
    }
}

/// ACT-015 Feedback.
@MainActor @Observable
final class FeedbackViewModel: ActivityScopedViewModel {
    var rating = 0
    var tags: Set<FeedbackTag> = []
    var comment = ""

    func toggle(_ t: FeedbackTag) { if tags.contains(t) { tags.remove(t) } else { tags.insert(t) } }

    func submit() async -> Bool {
        let (r, t, c) = (rating, tags, comment)
        return await submit { try await useCases.submitFeedback(id: activityID, rating: r, tags: t, comment: c); return true } ?? false
    }
}

/// ACT-016 Report Activity.
@MainActor @Observable
final class ReportActivityViewModel: ActivityScopedViewModel {
    var reason: ReportReason?
    var details = ""

    func submit() async -> Bool {
        let (r, d) = (reason, details)
        return await submit { try await useCases.report(id: activityID, reason: r, details: d); return true } ?? false
    }
}
