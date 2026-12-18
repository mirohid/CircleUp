import Foundation
import Observation

@MainActor @Observable
final class NotificationCenterViewModel {
    private(set) var state: LoadState<[AppNotification]> = .idle
    private(set) var counts: [NotificationCategory: Int] = [:]
    private(set) var hasMore = false
    var error: AppError?
    private var nextOffset: Int?
    private let useCases: NotificationUseCases
    private var generation = 0

    init(useCases: NotificationUseCases) { self.useCases = useCases }
    var totalUnread: Int { counts.values.reduce(0, +) }

    func load() async {
        generation += 1; let g = generation
        if state.value == nil { state = .loading }
        do {
            async let page = useCases.list(nil)
            async let c = useCases.unreadCounts()
            let (p, unread) = try await (page, c)
            guard g == generation else { return }
            counts = unread; nextOffset = p.nextOffset; hasMore = p.nextOffset != nil
            state = p.items.isEmpty ? .empty : .loaded(p.items)
        } catch {
            guard g == generation else { return }
            let e = AppError.from(error); if e != .cancelled, state.value == nil { state = .failed(e) }
        }
    }

    func loadMore() async {
        guard let offset = nextOffset, let current = state.value else { return }
        nextOffset = nil                                          // single flight
        do {
            let p = try await useCases.list(nil, offset: offset)
            let known = Set(current.map(\.id))
            state = .loaded(current + p.items.filter { !known.contains($0.id) })
            nextOffset = p.nextOffset; hasMore = p.nextOffset != nil
        } catch { nextOffset = offset; self.error = AppError.from(error) }
    }

    /// Marks read optimistically and returns where to go.
    func open(_ n: AppNotification) async -> Route? {
        if !n.isRead { await markRead(n) }
        return n.target.route
    }

    func markRead(_ n: AppNotification) async {
        guard var items = state.value, let i = items.firstIndex(where: { $0.id == n.id }), !items[i].isRead else { return }
        items[i].isRead = true; state = .loaded(items); counts[n.category] = max(0, (counts[n.category] ?? 1) - 1)
        do { try await useCases.markRead(n.id) } catch {
            var back = state.value ?? []
            if let j = back.firstIndex(where: { $0.id == n.id }) { back[j].isRead = false; state = .loaded(back) }
            counts[n.category, default: 0] += 1; self.error = AppError.from(error)
        }
    }

    func markAllRead() async {
        guard let before = state.value, totalUnread > 0 else { return }
        let oldCounts = counts
        state = .loaded(before.map { var x = $0; x.isRead = true; return x }); counts = [:]
        do { try await useCases.markAllRead(nil) } catch { state = .loaded(before); counts = oldCounts; self.error = AppError.from(error) }
    }
}

@MainActor @Observable
final class NotificationListViewModel {
    let category: NotificationCategory
    private(set) var state: LoadState<[AppNotification]> = .idle
    private(set) var isLoadingMore = false
    var unreadOnly = false
    var error: AppError?
    private var nextOffset: Int?
    private let useCases: NotificationUseCases
    private var generation = 0

    init(category: NotificationCategory, useCases: NotificationUseCases) { self.category = category; self.useCases = useCases }

    var visible: [AppNotification] { (state.value ?? []).filter { !unreadOnly || !$0.isRead } }
    var unreadCount: Int { (state.value ?? []).filter { !$0.isRead }.count }

    func load() async {
        generation += 1; let g = generation
        if state.value == nil { state = .loading }
        do {
            let p = try await useCases.list(category)
            guard g == generation else { return }
            nextOffset = p.nextOffset
            state = p.items.isEmpty ? .empty : .loaded(p.items)
        } catch {
            guard g == generation else { return }
            let e = AppError.from(error); if e != .cancelled, state.value == nil { state = .failed(e) }
        }
    }

    func loadMoreIfNeeded(current: AppNotification) async {
        guard current.id == visible.last?.id, let offset = nextOffset, !isLoadingMore, let existing = state.value else { return }
        isLoadingMore = true; defer { isLoadingMore = false }
        do {
            let p = try await useCases.list(category, offset: offset)
            let known = Set(existing.map(\.id))
            state = .loaded(existing + p.items.filter { !known.contains($0.id) }); nextOffset = p.nextOffset
        } catch { self.error = AppError.from(error) }
    }

    func open(_ n: AppNotification) async -> Route? {
        if !n.isRead, var items = state.value, let i = items.firstIndex(where: { $0.id == n.id }) {
            items[i].isRead = true; state = .loaded(items)
            do { try await useCases.markRead(n.id) } catch { items[i].isRead = false; state = .loaded(items); self.error = AppError.from(error) }
        }
        return n.target.route
    }

    func markAllRead() async {
        guard let before = state.value, unreadCount > 0 else { return }
        state = .loaded(before.map { var x = $0; x.isRead = true; return x })
        do { try await useCases.markAllRead(category) } catch { state = .loaded(before); self.error = AppError.from(error) }
    }

    /// Optimistic delete with rollback.
    func delete(_ n: AppNotification) async {
        guard let before = state.value, let i = before.firstIndex(where: { $0.id == n.id }) else { return }
        var after = before; after.remove(at: i)
        state = after.isEmpty ? .empty : .loaded(after)
        do { try await useCases.delete(n.id) } catch { state = .loaded(before); self.error = AppError.from(error) }
    }
}

@MainActor @Observable
final class NotificationPreferencesViewModel {
    private(set) var state: LoadState<NotificationPreferences> = .idle
    var preferences = NotificationPreferences()
    private(set) var permission: PermissionStatus = .notDetermined
    var error: AppError?
    private var lastSaved = NotificationPreferences()
    private let useCases: NotificationUseCases
    private let permissionService: NotificationPermissionService

    init(useCases: NotificationUseCases, permission: NotificationPermissionService) { self.useCases = useCases; self.permissionService = permission }

    func load() async {
        state = .loading
        permission = await permissionService.status()
        do { let p = try await useCases.preferences(); preferences = p; lastSaved = p; state = .loaded(p) } catch { state = .failed(AppError.from(error)) }
    }

    func refreshPermission() async { permission = await permissionService.status() }

    func requestPermission() async { permission = await permissionService.request() }

    /// Called after any control changes. Saves immediately; reverts the control if the save fails.
    func commit() async {
        let attempted = preferences
        guard attempted != lastSaved else { return }
        error = nil
        do { try await useCases.update(attempted); lastSaved = attempted } catch {
            preferences = lastSaved; self.error = AppError.from(error)
        }
    }
}
