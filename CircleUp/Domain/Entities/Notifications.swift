import Foundation

enum NotificationCategory: String, CaseIterable, Identifiable, Hashable, Sendable {
    case activity, connection, circle
    var id: String { rawValue }
    var title: String {
        switch self {
        case .activity: String(localized: "Activities")
        case .connection: String(localized: "Connections")
        case .circle: String(localized: "Circles")
        }
    }
    var symbol: String {
        switch self { case .activity: "calendar"; case .connection: "person.2"; case .circle: "circle.grid.3x3.fill" }
    }
}

/// Where tapping a notification goes. Unknown server values map to `.none` instead of crashing.
enum NotificationTarget: Hashable, Sendable {
    case activity(String), circle(String), user(String), conversation(String)
    case connectionRequests, circleInvitations, none
}

struct AppNotification: Identifiable, Hashable, Sendable {
    let id: String
    let category: NotificationCategory
    let title: String
    let body: String
    let createdAt: Date
    var isRead: Bool
    let target: NotificationTarget
}

struct NotificationPreferences: Equatable, Sendable {
    var activityUpdates = true
    var activityReminders = true
    var connectionRequests = true
    var circleActivity = true
    var chatMessages = true
    var emailDigest = false
    var quietHoursEnabled = false
    /// Hours in 24h time.
    var quietStart = 22
    var quietEnd = 7
}
