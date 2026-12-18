import Foundation

protocol ProfileRepository: Sendable {
    func profile() async throws -> MyProfile
    func update(_ update: ProfileUpdate) async throws -> MyProfile
    func setInterests(_ ids: Set<String>) async throws
    func accountInfo() async throws -> AccountInfo
}

protocol NotificationRepository: Sendable {
    func notifications(category: NotificationCategory?, offset: Int, limit: Int) async throws -> Page<AppNotification>
    func unreadCounts() async throws -> [NotificationCategory: Int]
    func markRead(id: String) async throws
    func markAllRead(category: NotificationCategory?) async throws
    func delete(id: String) async throws
    func preferences() async throws -> NotificationPreferences
    func update(_ preferences: NotificationPreferences) async throws
}

protocol SettingsRepository: Sendable {
    func privacy() async throws -> PrivacySettings
    func update(_ privacy: PrivacySettings) async throws
    func faqs() async throws -> [FAQ]
    func submitSupportRequest(topic: SupportTopic, message: String, idempotencyKey: String) async throws
}
