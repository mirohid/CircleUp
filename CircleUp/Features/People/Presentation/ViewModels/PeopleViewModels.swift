import SwiftUI
import Observation

// MARK: PPL-001 User profile

@MainActor @Observable
final class UserProfileViewModel: FormViewModel {
    let userID: String
    let useCases: PeopleUseCases
    private(set) var state: LoadState<PersonProfile> = .idle
    init(userID: String, useCases: PeopleUseCases) { self.userID = userID; self.useCases = useCases }

    var profile: PersonProfile? { state.value }

    func load() async {
        if state.value == nil { state = .loading }
        do { state = .loaded(try await useCases.profile(id: userID)) }
        catch { let e = AppError.from(error); if e != .cancelled, state.value == nil { state = .failed(e) } }
    }

    func cancelRequest(_ requestID: String) async { if await submit({ try await useCases.cancelRequest(id: requestID) }) != nil { await load() } }
    func respond(_ requestID: String, accept: Bool) async { if await submit({ try await useCases.respond(requestID: requestID, accept: accept) }) != nil { await load() } }
    func removeConnection() async {
        guard let p = profile?.summary else { return }
        if await submit({ try await useCases.removeConnection(p) }) != nil { await load() }
    }

    /// Opens (or starts) a direct chat. People you're not connected with receive it as a message request.
    func openChat(using chat: ChatUseCases) async -> String? {
        await submit { try await chat.openDirect(with: userID) }
    }

    func toggleFollow() async {
        guard var p = profile else { return }
        let original = p, want = !p.summary.isFollowing
        p.summary.isFollowing = want; p.followerCount += want ? 1 : -1
        state = .loaded(p)                                              // optimistic
        if await submit({ try await useCases.setFollowing(want, person: original.summary) }) == nil { state = .loaded(original) }
    }
}

// MARK: PPL-002 Discovery

@MainActor @Observable
final class PeopleDiscoveryViewModel: FormViewModel {
    let useCases: PeopleUseCases
    private(set) var state: LoadState<[PersonSummary]> = .idle
    private(set) var nextOffset: Int?
    var query = "" { didSet { if query != oldValue { searchTask?.cancel(); searchTask = Task { try? await Task.sleep(for: .milliseconds(300)); if !Task.isCancelled { await load() } } } } }
    private var searchTask: Task<Void, Never>?
    private var generation = 0
    init(useCases: PeopleUseCases) { self.useCases = useCases }

    func load() async {
        generation += 1; let g = generation
        if state.value == nil { state = .loading }
        do {
            let p = try await useCases.discover(query: query)
            guard g == generation else { return }
            nextOffset = p.nextOffset; state = p.items.isEmpty ? .empty : .loaded(p.items)
        } catch { let e = AppError.from(error); if g == generation, e != .cancelled { state = .failed(e) } }
    }

    func loadMore() async {
        guard let off = nextOffset, let cur = state.value else { return }
        do { let p = try await useCases.discover(query: query, offset: off); let known = Set(cur.map(\.id)); state = .loaded(cur + p.items.filter { !known.contains($0.id) }); nextOffset = p.nextOffset }
        catch { self.error = AppError.from(error) }
    }
}

// MARK: PPL-003 Send connection request

@MainActor @Observable
final class SendRequestViewModel: FormViewModel {
    let person: PersonSummary
    let useCases: PeopleUseCases
    var message = ""
    private let key = UUID().uuidString          // one key per screen: retries can never send twice
    init(person: PersonSummary, useCases: PeopleUseCases) { self.person = person; self.useCases = useCases }
    var messageError: String? { message.count > PeopleRules.maxRequestMessage ? String(localized: "Keep your message under \(PeopleRules.maxRequestMessage) characters.") : nil }
    func send() async -> ConnectionState? {
        guard messageError == nil else { return nil }
        return await submit { try await useCases.sendRequest(to: person, message: message, idempotencyKey: key) }
    }
}

// MARK: PPL-005 Requests

@MainActor @Observable
final class ConnectionRequestsViewModel: FormViewModel {
    enum Tab: Hashable { case received, sent }
    let useCases: PeopleUseCases
    private(set) var state: LoadState<ConnectionRequests> = .idle
    var tab: Tab = .received
    private(set) var busyID: String?
    init(useCases: PeopleUseCases) { self.useCases = useCases }

    var shown: [ConnectionRequest] { tab == .received ? (state.value?.received ?? []) : (state.value?.sent ?? []) }

    func load() async {
        if state.value == nil { state = .loading }
        do { let r = try await useCases.requests(); state = r.isEmpty ? .empty : .loaded(r) }
        catch { let e = AppError.from(error); if e != .cancelled, state.value == nil { state = .failed(e) } }
    }
    func respond(_ r: ConnectionRequest, accept: Bool) async { busyID = r.id; defer { busyID = nil }; if await submit({ try await useCases.respond(requestID: r.id, accept: accept) }) != nil { await reload() } }
    func cancel(_ r: ConnectionRequest) async { busyID = r.id; defer { busyID = nil }; if await submit({ try await useCases.cancelRequest(id: r.id) }) != nil { await reload() } }
    private func reload() async { state = .loading; await load() }
}

// MARK: PPL-006…009 People lists

@MainActor @Observable
final class PeopleListViewModel: FormViewModel {
    let kind: PeopleListKind
    let useCases: PeopleUseCases
    private(set) var state: LoadState<[PersonSummary]> = .idle
    private(set) var nextOffset: Int?
    var query = ""
    init(kind: PeopleListKind, useCases: PeopleUseCases) { self.kind = kind; self.useCases = useCases }

    var visible: [PersonSummary] {
        let all = state.value ?? []; let q = query.trimmingCharacters(in: .whitespaces)
        return q.isEmpty ? all : all.filter { $0.name.localizedCaseInsensitiveContains(q) }
    }

    func load(force: Bool = false) async {
        if !force, state.value != nil { return }
        if state.value == nil { state = .loading }
        do { let p = try await useCases.list(kind); nextOffset = p.nextOffset; state = p.items.isEmpty ? .empty : .loaded(p.items) }
        catch { let e = AppError.from(error); if e != .cancelled, state.value == nil { state = .failed(e) } }
    }
    func loadMore() async {
        guard let off = nextOffset, let cur = state.value else { return }
        do { let p = try await useCases.list(kind, offset: off); let known = Set(cur.map(\.id)); state = .loaded(cur + p.items.filter { !known.contains($0.id) }); nextOffset = p.nextOffset }
        catch { self.error = AppError.from(error) }
    }
    func remove(_ p: PersonSummary) async {
        guard kind == .connections else { return }
        if await submit({ try await useCases.removeConnection(p) }) != nil { await load(force: true) }
    }
}

// MARK: PPL-010 Suggestions

@MainActor @Observable
final class SuggestedFriendsViewModel: FormViewModel {
    let useCases: PeopleUseCases
    private(set) var state: LoadState<[PersonSummary]> = .idle
    private(set) var pending: Set<String> = []
    private var keys: [String: String] = [:]
    init(useCases: PeopleUseCases) { self.useCases = useCases }

    func load() async {
        if state.value == nil { state = .loading }
        do { let s = try await useCases.suggestions(); state = s.isEmpty ? .empty : .loaded(s) }
        catch { let e = AppError.from(error); if e != .cancelled, state.value == nil { state = .failed(e) } }
    }

    /// One tap connect (no note). Marks the card as requested instead of removing it, so the result is visible.
    func connect(_ p: PersonSummary) async {
        guard !pending.contains(p.id), var list = state.value, let i = list.firstIndex(where: { $0.id == p.id }) else { return }
        pending.insert(p.id); defer { pending.remove(p.id) }
        let key = keys[p.id] ?? UUID().uuidString; keys[p.id] = key
        if let s = await submit({ try await useCases.sendRequest(to: p, message: "", idempotencyKey: key) }) { list[i].connection = s; state = .loaded(list) }
    }

    /// Local only: hides the card for this session. (Server-side "not interested" is future work.)
    func dismiss(_ p: PersonSummary) {
        let rest = (state.value ?? []).filter { $0.id != p.id }
        state = rest.isEmpty ? .empty : .loaded(rest)
    }
}

// MARK: PPL-011 / 012

@MainActor @Observable
final class BlockUserViewModel: FormViewModel {
    let userID: String
    let useCases: PeopleUseCases
    init(userID: String, useCases: PeopleUseCases) { self.userID = userID; self.useCases = useCases }
    func block() async -> Bool { await submit { try await useCases.block(userID); return true } ?? false }
}

@MainActor @Observable
final class ReportUserViewModel: FormViewModel {
    let userID: String
    let useCases: PeopleUseCases
    var reason: ReportReason?
    var details = ""
    var alsoBlock = false
    init(userID: String, useCases: PeopleUseCases) { self.userID = userID; self.useCases = useCases }
    func send() async -> Bool {
        let (r, d, b) = (reason, details, alsoBlock)
        return await submit {
            try await useCases.report(id: userID, reason: r, details: d)
            if b { try await useCases.block(userID) }
            return true
        } ?? false
    }
}
