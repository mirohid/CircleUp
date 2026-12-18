import Foundation
import Testing
@testable import CircleUp

private struct StubPermission: NotificationPermissionService {
    var current: PermissionStatus
    func status() async -> PermissionStatus { current }
    func request() async -> PermissionStatus { .granted }
}

private func makeUC(_ repo: NotificationRepository = MockNotificationRepository(latency: .zero)) -> NotificationUseCases { NotificationUseCases(repository: repo) }

@MainActor
struct NotificationRepositoryTests {
    @Test func listsNewestFirstAndPages() async throws {
        let uc = makeUC()
        let p1 = try await uc.list(nil)
        #expect(p1.items.count == 20 && p1.nextOffset == 20)
        #expect(zip(p1.items, p1.items.dropFirst()).allSatisfy { $0.createdAt >= $1.createdAt })
        let p2 = try await uc.list(nil, offset: 20)
        #expect(p2.items.count == 10 && p2.nextOffset == nil)
        #expect(Set(p1.items.map(\.id)).isDisjoint(with: p2.items.map(\.id)))
    }

    @Test func categoryFilterAndUnreadCounts() async throws {
        let uc = makeUC()
        let activity = try await uc.list(.activity)
        #expect(activity.items.allSatisfy { $0.category == .activity })
        let counts = try await uc.unreadCounts()
        #expect(counts[.activity] == 2 && counts[.connection] == 1 && counts[.circle] == 2)
        #expect(await uc.totalUnread() == 5)
    }

    @Test func markReadAndMarkAllReadByCategory() async throws {
        let uc = makeUC()
        try await uc.markRead("n1")
        #expect(try await uc.unreadCounts()[.activity] == 1)
        try await uc.markAllRead(.circle)
        let counts = try await uc.unreadCounts()
        #expect(counts[.circle] == nil && counts[.connection] == 1)
        try await uc.markAllRead(nil)
        #expect(await uc.totalUnread() == 0)
        await #expect(throws: AppError.data(.notFound)) { try await uc.markRead("ghost") }
    }

    @Test func deleteRemovesAndPreferencesValidate() async throws {
        let uc = makeUC()
        try await uc.delete("n1")
        #expect(try await uc.list(nil).items.contains { $0.id == "n1" } == false)
        await #expect(throws: AppError.data(.notFound)) { try await uc.delete("n1") }
        var p = try await uc.preferences()
        #expect(p.activityUpdates && !p.emailDigest)
        p.emailDigest = true; p.quietStart = 24
        await #expect(throws: AppError.self) { try await uc.update(p) }
        p.quietStart = 23; try await uc.update(p)
        #expect(try await uc.preferences().emailDigest)
    }

    @Test func targetsMapToRoutes() {
        #expect(NotificationTarget.activity("a1").route == .activity(id: "a1"))
        #expect(NotificationTarget.circleInvitations.route == .circleInvitations)
        #expect(NotificationTarget.none.route == nil)
    }
}

@MainActor
struct NotificationViewModelTests {
    @Test func centerLoadsOpensMarksReadAndRoutes() async throws {
        let vm = NotificationCenterViewModel(useCases: makeUC())
        await vm.load()
        #expect(vm.totalUnread == 5 && vm.hasMore)
        let n = try #require(vm.state.value?.first { $0.id == "n1" })
        let route = await vm.open(n)
        #expect(route == .activity(id: "a2") && vm.totalUnread == 4 && vm.state.value?.first { $0.id == "n1" }?.isRead == true)
        await vm.loadMore()
        #expect(vm.state.value?.count == 30 && !vm.hasMore)
        await vm.markAllRead(); #expect(vm.totalUnread == 0)
    }

    @Test func listFiltersUnreadAndDeletesOptimistically() async throws {
        let vm = NotificationListViewModel(category: .circle, useCases: makeUC())
        await vm.load()
        #expect(vm.unreadCount == 2)
        vm.unreadOnly = true; #expect(vm.visible.allSatisfy { !$0.isRead } && vm.visible.count == 2)
        let n = try #require(vm.visible.first)
        await vm.delete(n); #expect(!(vm.state.value ?? []).contains { $0.id == n.id })
        _ = await vm.open(try #require(vm.visible.first)); #expect(vm.unreadCount == 0)
    }

    @Test func failedMarkReadRollsBack() async throws {
        let vm = NotificationCenterViewModel(useCases: makeUC(FailingNotifications()))
        await vm.load()
        let n = try #require(vm.state.value?.first { !$0.isRead })
        _ = await vm.open(n)
        #expect(vm.state.value?.first { $0.id == n.id }?.isRead == false && vm.error == .network(.offline))
        let before = vm.totalUnread
        await vm.markAllRead()
        #expect(vm.totalUnread == before)
    }

    @Test func preferencesSaveOnChangeAndRevertOnFailure() async throws {
        let ok = NotificationPreferencesViewModel(useCases: makeUC(), permission: StubPermission(current: .denied))
        await ok.load()
        #expect(ok.permission == .denied)
        ok.preferences.emailDigest = true; await ok.commit()
        #expect(try await makeUC().preferences().emailDigest == false)                 // a different repo instance: sanity that it's per-instance
        let bad = NotificationPreferencesViewModel(useCases: makeUC(FailingNotifications()), permission: StubPermission(current: .notDetermined))
        await bad.load()
        bad.preferences.chatMessages = false; await bad.commit()
        #expect(bad.preferences.chatMessages == true && bad.error == .network(.offline))
        await bad.requestPermission(); #expect(bad.permission == .granted)
    }
}

/// Reads work, writes fail — for rollback tests.
struct FailingNotifications: NotificationRepository {
    let base = MockNotificationRepository(latency: .zero)
    func notifications(category: NotificationCategory?, offset: Int, limit: Int) async throws -> Page<AppNotification> { try await base.notifications(category: category, offset: offset, limit: limit) }
    func unreadCounts() async throws -> [NotificationCategory: Int] { try await base.unreadCounts() }
    func markRead(id: String) async throws { throw AppError.network(.offline) }
    func markAllRead(category: NotificationCategory?) async throws { throw AppError.network(.offline) }
    func delete(id: String) async throws { throw AppError.network(.offline) }
    func preferences() async throws -> NotificationPreferences { try await base.preferences() }
    func update(_ preferences: NotificationPreferences) async throws { throw AppError.network(.offline) }
}
