import SwiftUI
import Observation

/// Base for Circle screens: carries the Circle id and use cases.
@MainActor @Observable
class CircleScopedViewModel: FormViewModel {
    let circleID: String
    let useCases: CircleUseCases
    init(circleID: String, useCases: CircleUseCases) { self.circleID = circleID; self.useCases = useCases }
}

// MARK: CIR-001 / 012 Circle details

@MainActor @Observable
final class CircleDetailViewModel: CircleScopedViewModel {
    private(set) var state: LoadState<CircleDetail> = .idle
    private(set) var previewPosts: [CirclePost] = []
    private(set) var invitation: CircleInvitation?

    var detail: CircleDetail? { state.value }
    var status: CircleMembershipStatus { detail?.myStatus ?? .none }

    func load() async {
        if state.value == nil { state = .loading }
        do {
            let d = try await useCases.detail(id: circleID)
            state = .loaded(d)
            previewPosts = d.contentVisible ? ((try? await useCases.feedPage(circleID: circleID, kind: nil).items) ?? []).prefix(3).map { $0 } : []
        } catch {
            let e = AppError.from(error)
            if e != .cancelled, state.value == nil { state = .failed(e) }
        }
    }

    /// Open Circles join immediately. Approval-only Circles go to the request screen instead (caller checks `needsRequest`).
    var needsRequest: Bool { (detail?.requiresApproval ?? false) && status == .none }

    func joinOpen() async {
        guard !needsRequest else { return }
        if await submit({ try await useCases.join(id: circleID, message: "") }) != nil { await load() }
    }

    func respondToInvite(accept: Bool) async {
        guard let inv = (try? await useCases.invitations())?.first(where: { $0.circle.id == circleID }) else { error = .data(.notFound); return }
        if await submit({ try await useCases.respond(inv, accept: accept) }) != nil { await load() }
    }

    func cancelRequest() async { if await submit({ try await useCases.leave(id: circleID) }) != nil { await load() } }

    func toggleNotifications() async {
        guard var d = detail else { return }
        let new = !d.settings.notificationsEnabled
        d.settings.notificationsEnabled = new
        let previous = detail
        state = .loaded(d)                                           // optimistic
        if await submit({ try await useCases.setNotifications(id: circleID, enabled: new) }) == nil, let previous { state = .loaded(previous) }
    }
}

// MARK: CIR-002 Join request

@MainActor @Observable
final class CircleJoinRequestViewModel: CircleScopedViewModel {
    var message = ""
    var messageError: String? { message.count > 300 ? String(localized: "Keep your message under 300 characters.") : nil }
    func send() async -> CircleMembershipStatus? { guard messageError == nil else { return nil }; return await submit { try await useCases.join(id: circleID, message: message) } }
}

// MARK: CIR-003 / 008 Feed and announcements

@MainActor @Observable
final class CircleFeedViewModel: CircleScopedViewModel {
    private(set) var state: LoadState<[CirclePost]> = .idle
    private(set) var nextOffset: Int?
    private(set) var isLoadingMore = false
    var kind: PostDraft.Kind?
    private var generation = 0

    func load(force: Bool = false) async {
        if !force, state.value != nil { return }
        generation += 1; let g = generation
        if state.value == nil { state = .loading }
        do {
            let page = try await useCases.feedPage(circleID: circleID, kind: kind)
            guard g == generation else { return }                    // a newer load (e.g. filter change) superseded this one
            nextOffset = page.nextOffset; state = page.items.isEmpty ? .empty : .loaded(page.items)
        } catch {
            let e = AppError.from(error)
            if g == generation, e != .cancelled, state.value == nil { state = .failed(e) } else if e != .cancelled { self.error = e }
        }
    }

    func setKind(_ k: PostDraft.Kind?) async { kind = k; state = .loading; nextOffset = nil; await load(force: true) }

    func loadMore() async {
        guard let off = nextOffset, !isLoadingMore, let current = state.value else { return }
        isLoadingMore = true; defer { isLoadingMore = false }
        do {
            let page = try await useCases.feedPage(circleID: circleID, kind: kind, offset: off)
            let known = Set(current.map(\.id))
            state = .loaded(current + page.items.filter { !known.contains($0.id) }); nextOffset = page.nextOffset
        } catch { self.error = AppError.from(error) }
    }

    func toggleLike(_ post: CirclePost) async {
        guard var list = state.value, let i = list.firstIndex(where: { $0.id == post.id }) else { return }
        let original = list[i], want = !original.likedByMe
        list[i].likedByMe = want; list[i].likeCount += want ? 1 : -1; state = .loaded(list)       // optimistic
        do {
            let server = try await useCases.setLiked(want, post: original)
            if var l = state.value, let j = l.firstIndex(where: { $0.id == post.id }) { l[j] = server; state = .loaded(l) }
        } catch {
            if var l = state.value, let j = l.firstIndex(where: { $0.id == post.id }) { l[j] = original; state = .loaded(l) }   // roll back
            self.error = AppError.from(error)
        }
    }
}

// MARK: CIR-004 / 011 Post details and polls

@MainActor @Observable
final class PostDetailViewModel: CircleScopedViewModel {
    let postID: String
    private(set) var state: LoadState<CirclePost> = .idle
    init(postID: String, circleID: String, useCases: CircleUseCases) { self.postID = postID; super.init(circleID: circleID, useCases: useCases) }

    func load() async {
        if state.value == nil { state = .loading }
        do { state = .loaded(try await useCases.post(id: postID)) }
        catch { let e = AppError.from(error); if e != .cancelled, state.value == nil { state = .failed(e) } }
    }

    func toggleLike() async {
        guard let p = state.value else { return }
        let want = !p.likedByMe
        var o = p; o.likedByMe = want; o.likeCount += want ? 1 : -1; state = .loaded(o)
        do { state = .loaded(try await useCases.setLiked(want, post: p)) } catch { state = .loaded(p); self.error = AppError.from(error) }
    }

    func vote(_ optionID: String) async {
        guard let p = state.value, p.poll != nil else { return }
        if let updated = await submit({ try await useCases.vote(post: p, optionID: optionID) }) { state = .loaded(updated) }
    }
}

// MARK: CIR-006 Comments

@MainActor @Observable
final class CommentsViewModel: CircleScopedViewModel {
    let postID: String
    private(set) var state: LoadState<[PostComment]> = .idle
    var draft = ""
    var replyTo: PostComment?
    private var key = UUID().uuidString               // stable across retries of one comment; renewed after success
    init(postID: String, circleID: String, useCases: CircleUseCases) { self.postID = postID; super.init(circleID: circleID, useCases: useCases) }

    var canSend: Bool { !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && draft.count <= 500 && !isSubmitting }
    var remaining: Int { 500 - draft.count }

    func load() async {
        if state.value == nil { state = .loading }
        do { let c = try await useCases.comments(postID: postID); state = c.isEmpty ? .empty : .loaded(c) }
        catch { let e = AppError.from(error); if e != .cancelled, state.value == nil { state = .failed(e) } }
    }

    /// Top-level comments with replies flattened beneath them (one level, like the design).
    var threaded: [(comment: PostComment, isReply: Bool)] {
        let all = state.value ?? []
        let ids = Set(all.map(\.id))
        let tops = all.filter { $0.parentID == nil || !ids.contains($0.parentID ?? "") }
        return tops.flatMap { top -> [(comment: PostComment, isReply: Bool)] in
            [(top, false)] + all.filter { $0.parentID == top.id }.map { ($0, true) }
        }
    }

    func send() async {
        let text = draft, parent = replyTo?.parentID ?? replyTo?.id
        guard let c = await submit({ try await useCases.addComment(postID: postID, body: text, parentID: parent, idempotencyKey: key) }) else { return }
        key = UUID().uuidString; draft = ""; replyTo = nil
        state = .loaded((state.value ?? []) + [c])
    }

    func toggleLike(_ c: PostComment) async {
        guard var list = state.value, let i = list.firstIndex(where: { $0.id == c.id }) else { return }
        let want = !c.likedByMe
        list[i].likedByMe = want; list[i].likeCount += want ? 1 : -1; state = .loaded(list)
        do {
            let s = try await useCases.setLiked(want, comment: c)
            if var l = state.value, let j = l.firstIndex(where: { $0.id == c.id }) { l[j] = s; state = .loaded(l) }
        } catch {
            if var l = state.value, let j = l.firstIndex(where: { $0.id == c.id }) { l[j] = c; state = .loaded(l) }
            self.error = AppError.from(error)
        }
    }
}

// MARK: CIR-005 Members

@MainActor @Observable
final class MembersViewModel: CircleScopedViewModel {
    let myStatus: CircleMembershipStatus
    private(set) var state: LoadState<[CircleMember]> = .idle
    private(set) var nextOffset: Int?
    var query = ""
    init(circleID: String, myStatus: CircleMembershipStatus, useCases: CircleUseCases) { self.myStatus = myStatus; super.init(circleID: circleID, useCases: useCases) }

    var visible: [CircleMember] {
        let all = state.value ?? []
        let q = query.trimmingCharacters(in: .whitespaces)
        return q.isEmpty ? all : all.filter { $0.name.localizedCaseInsensitiveContains(q) }
    }

    func load(force: Bool = false) async {
        if !force, state.value != nil { return }
        if state.value == nil { state = .loading }
        do { let p = try await useCases.members(id: circleID); nextOffset = p.nextOffset; state = p.items.isEmpty ? .empty : .loaded(p.items) }
        catch { let e = AppError.from(error); if e != .cancelled, state.value == nil { state = .failed(e) } }
    }

    func loadMore() async {
        guard let off = nextOffset, let cur = state.value else { return }
        do { let p = try await useCases.members(id: circleID, offset: off); let known = Set(cur.map(\.id)); state = .loaded(cur + p.items.filter { !known.contains($0.id) }); nextOffset = p.nextOffset }
        catch { self.error = AppError.from(error) }
    }

    /// Who may act on whom (mirrors server rules; the server is authoritative).
    func canRemove(_ m: CircleMember) -> Bool {
        guard !m.isCurrentUser else { return false }
        return myStatus.isAdmin || (myStatus == .moderator && m.role == .member)
    }
    func canChangeRole(_ m: CircleMember) -> Bool { myStatus.isAdmin && !m.isCurrentUser }

    /// Both return whether the change was made, so the screen only closes on success.
    @discardableResult func remove(_ m: CircleMember) async -> Bool {
        guard canRemove(m), await submit({ try await useCases.removeMember(circleID: circleID, member: m) }) != nil else { return false }
        await load(force: true); return true
    }
    @discardableResult func setRole(_ m: CircleMember, _ role: CircleRole) async -> Bool {
        guard canChangeRole(m), await submit({ try await useCases.setRole(circleID: circleID, member: m, role: role) }) != nil else { return false }
        await load(force: true); return true
    }
}

// MARK: CIR-007 Circle activities

@MainActor @Observable
final class CircleActivitiesViewModel: CircleScopedViewModel {
    private(set) var state: LoadState<[Activity]> = .idle
    func load() async {
        if state.value == nil { state = .loading }
        do { let a = try await useCases.activities(id: circleID); state = a.isEmpty ? .empty : .loaded(a) }
        catch { let e = AppError.from(error); if e != .cancelled, state.value == nil { state = .failed(e) } }
    }
}

// MARK: CIR-009 Invite members

@MainActor @Observable
final class InviteMembersViewModel: CircleScopedViewModel {
    private(set) var state: LoadState<[InvitablePerson]> = .idle
    var query = "" { didSet { if query != oldValue { searchTask?.cancel(); searchTask = Task { try? await Task.sleep(for: .milliseconds(300)); if !Task.isCancelled { await load() } } } } }
    private(set) var selected: Set<String> = []
    private var searchTask: Task<Void, Never>?
    private var generation = 0

    func load() async {
        generation += 1; let g = generation
        if state.value == nil { state = .loading }
        do {
            let p = try await useCases.invitablePeople(circleID: circleID, query: query)
            guard g == generation else { return }
            state = p.isEmpty ? .empty : .loaded(p)
        } catch { let e = AppError.from(error); if g == generation, e != .cancelled { state = .failed(e) } }
    }
    func toggle(_ p: InvitablePerson) { if selected.contains(p.id) { selected.remove(p.id) } else if selected.count < 50 { selected.insert(p.id) } }
    func send() async -> Bool { await submit { try await useCases.invite(circleID: circleID, people: selected); return true } ?? false }
}

// MARK: CIR-010 Invitations

@MainActor @Observable
final class InvitationsViewModel: FormViewModel {
    private(set) var state: LoadState<[CircleInvitation]> = .idle
    let useCases: CircleUseCases
    init(useCases: CircleUseCases) { self.useCases = useCases }
    func load() async {
        if state.value == nil { state = .loading }
        do { let i = try await useCases.invitations(); state = i.isEmpty ? .empty : .loaded(i) }
        catch { let e = AppError.from(error); if e != .cancelled, state.value == nil { state = .failed(e) } }
    }
    func respond(_ i: CircleInvitation, accept: Bool) async {
        if await submit({ try await useCases.respond(i, accept: accept) }) != nil {
            let rest = (state.value ?? []).filter { $0.id != i.id }; state = rest.isEmpty ? .empty : .loaded(rest)
        }
    }
}

// MARK: CIR-013 Report content

@MainActor @Observable
final class ReportContentViewModel: CircleScopedViewModel {
    let target: ReportTarget
    var reason: ReportReason?
    var details = ""
    init(circleID: String, target: ReportTarget, useCases: CircleUseCases) { self.target = target; super.init(circleID: circleID, useCases: useCases) }
    func send() async -> Bool { let (r, d) = (reason, details); return await submit { try await useCases.report(target: target, circleID: circleID, reason: r, details: d); return true } ?? false }
}

// MARK: CIR-014 Moderation / CIR-015 Join requests

@MainActor @Observable
final class ModerationViewModel: CircleScopedViewModel {
    private(set) var reports: LoadState<[ContentReport]> = .idle
    private(set) var log: LoadState<[ModerationLogEntry]> = .idle
    var showResolved = false

    var visibleReports: [ContentReport] { (reports.value ?? []).filter { showResolved || $0.status == .open } }

    func load() async {
        if reports.value == nil { reports = .loading }
        do { let r = try await useCases.reports(circleID: circleID); reports = r.isEmpty ? .empty : .loaded(r) }
        catch { let e = AppError.from(error); if e != .cancelled, reports.value == nil { reports = .failed(e) } }
        log = (try? await useCases.moderationLog(circleID: circleID)).map { $0.isEmpty ? .empty : .loaded($0) } ?? .empty
    }

    func resolve(_ r: ContentReport, hide: Bool) async {
        if await submit({ try await useCases.resolve(r, action: hide ? .hideContent : .dismissReport) }) != nil { await load() }
    }
}

@MainActor @Observable
final class CircleJoinRequestsViewModel: CircleScopedViewModel {
    private(set) var state: LoadState<[MembershipRequest]> = .idle
    func load() async {
        if state.value == nil { state = .loading }
        do { let r = try await useCases.joinRequests(circleID: circleID); state = r.isEmpty ? .empty : .loaded(r) }
        catch { let e = AppError.from(error); if e != .cancelled, state.value == nil { state = .failed(e) } }
    }
    func decide(_ r: MembershipRequest, approve: Bool) async {
        if await submit({ try await useCases.decide(circleID: circleID, requestID: r.id, approve: approve) }) != nil {
            let rest = (state.value ?? []).filter { $0.id != r.id }; state = rest.isEmpty ? .empty : .loaded(rest)
        }
    }
}

// MARK: CIR-016 Settings

@MainActor @Observable
final class CircleSettingsViewModel: CircleScopedViewModel {
    private(set) var state: LoadState<CircleDetail> = .idle
    var settings = CircleSettings()
    private var original = CircleSettings()
    var isDirty: Bool { settings != original }
    var isAdmin: Bool { state.value?.myStatus.isAdmin ?? false }

    func load() async {
        state = .loading
        do { let d = try await useCases.detail(id: circleID); state = .loaded(d); settings = d.settings; original = d.settings }
        catch { let e = AppError.from(error); if e != .cancelled { state = .failed(e) } }
    }
    func save() async -> Bool {
        guard isAdmin, isDirty else { return false }
        let s = settings
        guard await submit({ try await useCases.updateSettings(circleID: circleID, s) }) != nil else { return false }
        original = s; return true
    }
    func setNotifications(_ on: Bool) async {
        let before = settings.notificationsEnabled
        settings.notificationsEnabled = on; original.notificationsEnabled = on
        if await submit({ try await useCases.setNotifications(id: circleID, enabled: on) }) == nil { settings.notificationsEnabled = before; original.notificationsEnabled = before }
    }
}

// MARK: CIR-018 Leave

@MainActor @Observable
final class LeaveCircleViewModel: CircleScopedViewModel {
    func leave() async -> Bool { await submit { try await useCases.leave(id: circleID); return true } ?? false }
}

extension AppContainer {
    func circleScope<T: CircleScopedViewModel>(_ make: (String, CircleUseCases) -> T, id: String) -> T { make(id, circleCommunity) }
}
