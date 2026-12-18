import SwiftUI

/// Five-tab shell. Each tab owns an independent NavigationStack path, preserved across tab switches.
struct MainTabView: View {
    @Environment(AppContainer.self) private var container
    @Bindable var router: MainRouter
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        TabView(selection: $router.selectedTab) {
            ForEach(AppTab.allCases) { tab in
                TabStack(tab: tab, router: router.router(for: tab))
                    .tabItem { Label(tab.title, systemImage: tab.icon) }
                    .tag(tab)
            }
        }
        .tint(AppColors.primary)
        .safeAreaInset(edge: .top) {
            if !container.network.isOnline { OfflineBanner().padding(.top, AppSpacing.xxs) }
        }
        // Show the device's area as soon as the app opens, and refresh it when the app comes back.
        .task { await container.locationSelection.detectIfNeeded() }
        .onChange(of: scenePhase) { _, phase in if phase == .active { Task { await container.locationSelection.detectIfNeeded() } } }
    }
}

private struct TabStack: View {
    @Environment(AppContainer.self) private var container
    let tab: AppTab
    @Bindable var router: TabRouter

    var body: some View {
        NavigationStack(path: $router.path) {
            root.navigationDestination(for: Route.self, destination: destination)
        }
        .environment(router)
        #if DEBUG
        .task {
            // Dev hook: `-CURoute settings` (see Route.debug) opens that screen on the selected tab.
            let a = ProcessInfo.processInfo.arguments
            guard let i = a.firstIndex(of: "-CURoute"), i + 1 < a.count, router.path.isEmpty, tab.rawValue == (a.firstIndex(of: "-CUTab").flatMap { Int(a[$0 + 1]) } ?? 0),
                  let r = Route.debug(named: a[i + 1]) else { return }
            router.push(r)
        }
        #endif
    }

    @ViewBuilder private var root: some View {
        switch tab {
        case .discover: DiscoverHomeView(viewModel: container.makeDiscoverHomeViewModel())
        case .circles: CirclesRootView(viewModel: CirclesRootViewModel(getCircles: container.getCircles))
        case .create: CreateMenuView()
        case .chats: ChatInboxView(viewModel: ChatInboxViewModel(chat: container.chat))
        case .profile: MyProfileView(viewModel: MyProfileViewModel(useCases: container.profile))
        }
    }

    @ViewBuilder private func destination(_ route: Route) -> some View {
        switch route {
        case .activity(let id): ActivityDetailView(viewModel: ActivityDetailViewModel(activityID: id, useCases: container.activityDetail, setSaved: container.setSaved))
        case .joinConfirmation(let id): JoinConfirmationView(viewModel: JoinViewModel(activityID: id, useCases: container.activityDetail))
        case .joinStatus(let id): JoinStatusView(viewModel: JoinViewModel(activityID: id, useCases: container.activityDetail))
        case .participants(let id): ParticipantListView(viewModel: ParticipantListViewModel(activityID: id, kind: .participants, useCases: container.activityDetail))
        case .waitlist(let id): ParticipantListView(viewModel: ParticipantListViewModel(activityID: id, kind: .waitlist, useCases: container.activityDetail))
        case .directions(let id): DirectionsView(viewModel: ActivityScopedViewModel(activityID: id, useCases: container.activityDetail))
        case .share(let id): ActivityShareView(viewModel: ActivityScopedViewModel(activityID: id, useCases: container.activityDetail))
        case .reviews(let id): ReviewsView(viewModel: ReviewsViewModel(activityID: id, useCases: container.activityDetail))
        case .writeReview(let id): WriteReviewView(viewModel: WriteReviewViewModel(activityID: id, useCases: container.activityDetail))
        case .hostDashboard(let id): HostDashboardView(viewModel: HostDashboardViewModel(activityID: id, useCases: container.activityDetail))
        case .cancellation(let id): CancellationView(viewModel: CancellationViewModel(activityID: id, useCases: container.activityDetail))
        case .checkIn(let id): CheckInView(viewModel: CheckInViewModel(activityID: id, useCases: container.activityDetail))
        case .attendance(let id): AttendanceConfirmationView(viewModel: AttendanceViewModel(activityID: id, useCases: container.activityDetail))
        case .feedback(let id): FeedbackView(viewModel: FeedbackViewModel(activityID: id, useCases: container.activityDetail))
        case .reportActivity(let id): ReportActivityView(viewModel: ReportActivityViewModel(activityID: id, useCases: container.activityDetail))
        case .attendeeProfile(_, let p): AttendeeProfileView(participant: p)
        case .activityCompletion(let id): ActivityCompletionView(viewModel: ActivityScopedViewModel(activityID: id, useCases: container.activityDetail))
        case .joinRequests(let id): JoinRequestsView(viewModel: JoinRequestsViewModel(activityID: id, useCases: container.activityDetail))
        case .circle(let id): CircleDetailView(viewModel: container.circleScope({ CircleDetailViewModel(circleID: $0, useCases: $1) }, id: id))
        case .circleJoinRequest(let id): CircleJoinRequestView(viewModel: container.circleScope({ CircleJoinRequestViewModel(circleID: $0, useCases: $1) }, id: id))
        case .circleFeed(let id, let st): CircleFeedView(viewModel: container.circleScope({ CircleFeedViewModel(circleID: $0, useCases: $1) }, id: id), status: st)
        case .circleAnnouncements(let id, let st):
            CircleFeedView(viewModel: { let v = container.circleScope({ CircleFeedViewModel(circleID: $0, useCases: $1) }, id: id); v.kind = .announcement; return v }(), status: st, title: "Announcements", allowFilter: false)
        case .postDetail(let pid, let cid, let st): PostDetailView(viewModel: PostDetailViewModel(postID: pid, circleID: cid, useCases: container.circleCommunity), status: st)
        case .postComments(let pid, let cid, let st): CommentsView(viewModel: CommentsViewModel(postID: pid, circleID: cid, useCases: container.circleCommunity), status: st)
        case .circlePoll(let pid, let cid, let st): CirclePollView(viewModel: PostDetailViewModel(postID: pid, circleID: cid, useCases: container.circleCommunity), status: st)
        case .circleMembers(let id, let st): CircleMembersView(viewModel: MembersViewModel(circleID: id, myStatus: st, useCases: container.circleCommunity))
        case .memberProfile(let cid, let m, let st): MemberProfileView(viewModel: MembersViewModel(circleID: cid, myStatus: st, useCases: container.circleCommunity), member: m)
        case .circleActivities(let id): CircleActivitiesView(viewModel: container.circleScope({ CircleActivitiesViewModel(circleID: $0, useCases: $1) }, id: id))
        case .circleAbout(let id): CircleAboutView(viewModel: container.circleScope({ CircleDetailViewModel(circleID: $0, useCases: $1) }, id: id))
        case .inviteMembers(let id): InviteMembersView(viewModel: container.circleScope({ InviteMembersViewModel(circleID: $0, useCases: $1) }, id: id))
        case .circleInvitations: CircleInvitationsView(viewModel: InvitationsViewModel(useCases: container.circleCommunity))
        case .reportContent(let cid, let t): ReportContentView(viewModel: ReportContentViewModel(circleID: cid, target: t, useCases: container.circleCommunity))
        case .circleModeration(let id): CircleModerationView(viewModel: container.circleScope({ ModerationViewModel(circleID: $0, useCases: $1) }, id: id))
        case .circleRequests(let id): CircleJoinRequestsView(viewModel: container.circleScope({ CircleJoinRequestsViewModel(circleID: $0, useCases: $1) }, id: id))
        case .circleSettings(let id): CircleSettingsView(viewModel: container.circleScope({ CircleSettingsViewModel(circleID: $0, useCases: $1) }, id: id))
        case .leaveCircle(let id, let name): LeaveCircleView(viewModel: container.circleScope({ LeaveCircleViewModel(circleID: $0, useCases: $1) }, id: id), name: name)
        case .user(let id): UserProfileView(viewModel: UserProfileViewModel(userID: id, useCases: container.people))
        case .peopleDiscovery: PeopleDiscoveryView(viewModel: PeopleDiscoveryViewModel(useCases: container.people))
        case .connectRequest(let p): SendRequestView(viewModel: SendRequestViewModel(person: p, useCases: container.people))
        case .requestSent(let name): RequestSentView(name: name)
        case .connectionRequests: ConnectionRequestsView(viewModel: ConnectionRequestsViewModel(useCases: container.people))
        case .myConnections: PeopleListView(viewModel: PeopleListViewModel(kind: .connections, useCases: container.people), title: "My connections", emptyTitle: "No connections yet", emptyMessage: "Find people with shared interests and say hello.")
        case .mutualConnections(let id, let name): PeopleListView(viewModel: PeopleListViewModel(kind: .mutuals(of: id), useCases: container.people), title: "Mutual with \(name)", emptyTitle: "No mutual connections", emptyMessage: "You don't have connections in common yet.")
        case .followers(let id, let name): PeopleListView(viewModel: PeopleListViewModel(kind: .followers(of: id), useCases: container.people), title: id == "me" ? "Followers" : "\(name)'s followers", emptyTitle: "No followers yet", emptyMessage: "Followers will appear here.")
        case .following(let id, let name): PeopleListView(viewModel: PeopleListViewModel(kind: .following(of: id), useCases: container.people), title: id == "me" ? "Following" : "\(name) follows", emptyTitle: "Not following anyone", emptyMessage: "Follow people to keep up with what they host.")
        case .suggestedFriends: SuggestedFriendsView(viewModel: SuggestedFriendsViewModel(useCases: container.people))
        case .blockUser(let id, let name): BlockUserView(viewModel: BlockUserViewModel(userID: id, useCases: container.people), name: name)
        case .reportUser(let id, let name): ReportUserView(viewModel: ReportUserViewModel(userID: id, useCases: container.people), name: name)
        case .chatRequests: MessageRequestsView(viewModel: MessageRequestsViewModel(chat: container.chat))
        case .chatDetails(let id): ConversationDetailsView(viewModel: ConversationDetailsViewModel(conversationID: id, chat: container.chat))
        case .groupMembers(let id): GroupMembersView(viewModel: ConversationDetailsViewModel(conversationID: id, chat: container.chat))
        case .groupNotifications(let id): GroupNotificationSettingsView(viewModel: ConversationDetailsViewModel(conversationID: id, chat: container.chat))
        case .leaveGroup(let id, let name): LeaveGroupView(viewModel: ConversationDetailsViewModel(conversationID: id, chat: container.chat), name: name)
        case .newConversation: NewConversationView(viewModel: ContactPickerViewModel(chat: container.chat))
        case .createGroup: GroupCreationView(viewModel: GroupCreationViewModel(chat: container.chat))
        case .addGroupMembers(let id): AddMembersRoute(conversationID: id)
        case .chatSearch: ChatSearchView(viewModel: ChatSearchViewModel(chat: container.chat))
        case .sharedMedia(let id): SharedMediaView(viewModel: SharedMediaViewModel(conversationID: id, chat: container.chat))
        case .mediaViewer(let cid, let mid): MediaViewerView(viewModel: SharedMediaViewModel(conversationID: cid, chat: container.chat), startID: mid)
        case .messageDetails(let cid, let mid): MessageDetailsView(viewModel: MessageDetailsViewModel(conversationID: cid, messageID: mid, chat: container.chat))
        case .conversation(let id): ConversationView(viewModel: ConversationViewModel(conversationID: id, chat: container.chat))
        // Profile
        case .editProfile: EditProfileView(viewModel: EditProfileViewModel(useCases: container.profile, onSaved: { container.session.updateDisplayName($0.displayName) }))
        case .profilePreview: ProfilePreviewView(viewModel: ProfilePreviewViewModel(profile: container.profile, settings: container.settings))
        case .myActivities: MyActivitiesView(viewModel: MyActivitiesViewModel(mode: .upcoming, useCases: container.profile))
        case .activityHistory: MyActivitiesView(viewModel: MyActivitiesViewModel(mode: .history, useCases: container.profile))
        case .myCircles: MyCirclesView(viewModel: MyCirclesViewModel(useCases: container.profile))
        case .savedActivities: SavedActivitiesView(viewModel: SavedActivitiesViewModel(useCases: container.profile))
        case .myInterests: MyInterestsView(viewModel: InterestsViewModel(useCases: container.profile))
        case .achievements: AchievementsView(viewModel: AchievementsViewModel(useCases: container.profile))
        case .accountInfo: AccountInfoView(viewModel: AccountInfoViewModel(useCases: container.profile))
        // Notifications
        case .notifications: NotificationCenterView(viewModel: NotificationCenterViewModel(useCases: container.notifications))
        case .notificationList(let c): NotificationListView(viewModel: NotificationListViewModel(category: c, useCases: container.notifications))
        case .notificationPreferences: NotificationPreferencesView(viewModel: NotificationPreferencesViewModel(useCases: container.notifications, permission: container.notificationPermission))
        // Settings
        case .settings: SettingsView()
        case .privacySettings: PrivacySettingsView(viewModel: PrivacyViewModel(useCases: container.settings))
        case .appearance: AppearanceView()
        case .blockedUsers: BlockedUsersView(viewModel: BlockedUsersViewModel(people: container.people))
        case .help: HelpView(viewModel: HelpViewModel(useCases: container.settings))
        case .contactSupport: ContactSupportView(viewModel: ContactSupportViewModel(useCases: container.settings))
        case .about: AboutView()
        case .security: SecurityView(viewModel: SecurityViewModel(useCases: container.settings, session: container.session))
        case .changePassword: ChangePasswordView(viewModel: ChangePasswordViewModel(useCases: container.settings))
        case .logout: LogoutView()
        case .deleteAccount: DeleteAccountView(viewModel: DeleteAccountViewModel(useCases: container.settings, session: container.session))
        // Discover extras
        case .allCategories: AllCategoriesView(viewModel: container.makeAllCategoriesViewModel())
        case .weekendActivities: WeekendActivitiesView(viewModel: container.makeActivityListViewModel(title: String(localized: "This weekend"), filter: .weekend))
        case .locationPermissionDenied: LocationPermissionDeniedView()
        case .createActivity(let f): if let w = f.resolve(ActivityWizardViewModel.self) { CreateActivityView(flow: f, wizard: w) }
        case .activityLogistics(let f): if let w = f.resolve(ActivityWizardViewModel.self) { ActivityLogisticsView(flow: f, wizard: w) }
        case .activityReview(let f): if let w = f.resolve(ActivityWizardViewModel.self) { ActivityReviewView(wizard: w) }
        case .activityPublished(let id, let title): ActivityPublishedView(id: id, title: title)
        case .editActivity(let id): EditActivityView(wizard: container.makeActivityWizard(mode: .edit(id: id)))
        case .createCircle(let f): if let w = f.resolve(CircleWizardViewModel.self) { CreateCircleView(flow: f, wizard: w) }
        case .circlePreview(let f): if let w = f.resolve(CircleWizardViewModel.self) { CirclePreviewView(wizard: w) }
        case .circlePublished(let id, let name): CirclePublishedView(id: id, name: name)
        case .editCircle(let id): EditCircleView(wizard: container.makeCircleWizard(mode: .edit(id: id)))
        case .createPost(let circleID): CreatePostView(viewModel: CreatePostViewModel(circleID: circleID, getCircles: container.getCircles, posts: container.posts))
        case .drafts: DraftsView(viewModel: DraftsViewModel(drafts: container.drafts))
        case .search: GlobalSearchView(viewModel: container.makeSearchViewModel())
        case .results(let title, let filter): ActivityResultsView(viewModel: container.makeActivityListViewModel(title: title, filter: filter))
        case .nearbyMap(let filter): NearbyMapView(viewModel: container.makeActivityListViewModel(title: String(localized: "Nearby"), filter: filter))
        case .recentSearches: RecentSearchesView(viewModel: container.makeSearchViewModel())
        case .savedSearches: SavedSearchesView(viewModel: container.makeSearchViewModel())
        case .categories: CategoriesView()
        case .discoveryPreferences: DiscoveryPreferencesView(viewModel: container.makeDiscoveryPreferencesViewModel())
        }
    }
}
