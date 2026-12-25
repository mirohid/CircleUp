import SwiftUI
import Observation
import Foundation

enum AppTab: Int, CaseIterable, Identifiable, Hashable {
    case discover, circles, create, chats, profile
    var id: Int { rawValue }
    var title: LocalizedStringKey {
        switch self {
        case .discover: "Discover"
        case .circles: "Circles"
        case .create: "Create"
        case .chats: "Chats"
        case .profile: "Profile"
        }
    }
    var icon: String {
        switch self {
        case .discover: AppIcons.discover
        case .circles: AppIcons.circles
        case .create: AppIcons.create
        case .chats: AppIcons.chats
        case .profile: AppIcons.profile
        }
    }
}

/// Centralised destinations pushed on a tab's NavigationStack. Cases are added as screens land.
enum Route: Hashable {
    case activity(id: String)
    case circle(id: String)
    case user(id: String)
    case conversation(id: String)
    // Activities
    case joinConfirmation(id: String), joinStatus(id: String), participants(id: String), directions(id: String)
    case share(id: String), reviews(id: String), writeReview(id: String), hostDashboard(id: String), waitlist(id: String)
    case cancellation(id: String), checkIn(id: String), attendance(id: String), feedback(id: String)
    case reportActivity(id: String), attendeeProfile(activityID: String, participant: Participant)
    case activityCompletion(id: String), joinRequests(id: String)
    // Create (flows share one view model through FlowRef)
    case createActivity(FlowRef), activityLogistics(FlowRef), activityReview(FlowRef), activityPublished(id: String, title: String)
    case createCircle(FlowRef), circlePreview(FlowRef), circlePublished(id: String, name: String)
    case createPost(circleID: String?), drafts, editActivity(id: String), editCircle(id: String)
    // Circles
    case circleJoinRequest(id: String), circleFeed(id: String, status: CircleMembershipStatus), circleAnnouncements(id: String, status: CircleMembershipStatus)
    case postDetail(postID: String, circleID: String, status: CircleMembershipStatus)
    case postComments(postID: String, circleID: String, status: CircleMembershipStatus)
    case circlePoll(postID: String, circleID: String, status: CircleMembershipStatus)
    case circleMembers(id: String, status: CircleMembershipStatus), circleActivities(id: String), circleAbout(id: String)
    case inviteMembers(id: String), circleInvitations, reportContent(circleID: String, target: ReportTarget)
    case circleModeration(id: String), circleRequests(id: String), circleSettings(id: String)
    case memberProfile(circleID: String, member: CircleMember, status: CircleMembershipStatus), leaveCircle(id: String, name: String)
    // People
    case peopleDiscovery, connectionRequests, myConnections, suggestedFriends
    case connectRequest(person: PersonSummary), requestSent(name: String)
    case mutualConnections(id: String, name: String), followers(id: String, name: String), following(id: String, name: String)
    case blockUser(id: String, name: String), reportUser(id: String, name: String)
    // Chats
    case chatRequests, newConversation, createGroup, chatSearch
    case chatDetails(id: String), groupMembers(id: String), addGroupMembers(id: String), groupNotifications(id: String), leaveGroup(id: String, name: String)
    case sharedMedia(id: String), mediaViewer(conversationID: String, messageID: String), messageDetails(conversationID: String, messageID: String)
    // Discover
    case search
    case results(title: String, filter: ActivityFilter)
    case nearbyMap(filter: ActivityFilter)
    case recentSearches, savedSearches, categories, discoveryPreferences
    case allCategories, weekendActivities, locationPermissionDenied
    // Profile
    case editProfile, profilePreview, myActivities, activityHistory, myCircles, savedActivities, myInterests, achievements, accountInfo
    // Notifications
    case notifications, notificationList(NotificationCategory), notificationPreferences
    // Settings
    case settings, privacySettings, appearance, blockedUsers, help, contactSupport, about, security, changePassword, logout, deleteAccount
}

extension NotificationTarget {
    /// Destination for a tapped notification; `nil` when there's nothing to open.
    var route: Route? {
        switch self {
        case .activity(let id): .activity(id: id)
        case .circle(let id): .circle(id: id)
        case .user(let id): .user(id: id)
        case .conversation(let id): .conversation(id: id)
        case .connectionRequests: .connectionRequests
        case .circleInvitations: .circleInvitations
        case .none: nil
        }
    }
}

/// Per-tab navigation state. Each tab owns one so positions survive tab switches.
@MainActor @Observable
final class TabRouter {
    var path: [Route] = []
    func push(_ route: Route) { path.append(route) }
    /// Safe when the stack is already empty (e.g. a deep link reset it while a request was in flight).
    func pop(_ count: Int = 1) { path.removeLast(min(max(count, 0), path.count)) }
    func popToRoot() { path.removeAll() }
    /// Replaces the top screen, so Back skips the one being left (confirmation → result).
    func replaceTop(with route: Route) { pop(); push(route) }
}

/// Selected tab + one router per tab + deep-link entry point.
@MainActor @Observable
final class MainRouter {
    var selectedTab: AppTab = .discover
    #if DEBUG
    init() {
        // Dev hook: `-CUTab <0-4>` starts on a given tab.
        let args = ProcessInfo.processInfo.arguments
        if let i = args.firstIndex(of: "-CUTab"), i + 1 < args.count, let n = Int(args[i + 1]), let t = AppTab(rawValue: n) { selectedTab = t }
    }
    #endif
    private var routers: [AppTab: TabRouter] = Dictionary(uniqueKeysWithValues: AppTab.allCases.map { ($0, TabRouter()) })
    func router(for tab: AppTab) -> TabRouter {
        if let r = routers[tab] { return r }
        let r = TabRouter(); routers[tab] = r; return r
    }

    func handle(_ link: DeepLink) {
        switch link {
        case .activity(let id): open(.discover, .activity(id: id))
        case .circle(let id): open(.circles, .circle(id: id))
        case .user(let id): open(.profile, .user(id: id))
        case .conversation(let id): open(.chats, .conversation(id: id))
        }
    }
    private func open(_ tab: AppTab, _ route: Route) {
        selectedTab = tab
        let r = router(for: tab); r.popToRoot(); r.push(route)
    }
}

#if DEBUG
extension Route {
    /// Dev hook for `-CURoute <name>`: opens a screen directly in the simulator.
    static func debug(named name: String) -> Route? {
        switch name {
        case "editProfile": .editProfile
        case "profilePreview": .profilePreview
        case "myActivities": .myActivities
        case "activityHistory": .activityHistory
        case "myCircles": .myCircles
        case "savedActivities": .savedActivities
        case "myInterests": .myInterests
        case "achievements": .achievements
        case "accountInfo": .accountInfo
        case "notifications": .notifications
        case "notifActivity": .notificationList(.activity)
        case "notifConnection": .notificationList(.connection)
        case "notifCircle": .notificationList(.circle)
        case "notifPrefs": .notificationPreferences
        case "settings": .settings
        case "privacy": .privacySettings
        case "appearance": .appearance
        case "blocked": .blockedUsers
        case "help": .help
        case "support": .contactSupport
        case "about": .about
        case "security": .security
        case "password": .changePassword
        case "logout": .logout
        case "deleteAccount": .deleteAccount
        case "allCategories": .allCategories
        case "weekend": .weekendActivities
        case "locationDenied": .locationPermissionDenied
        case "categories": .categories
        default: nil
        }
    }
}
#endif
