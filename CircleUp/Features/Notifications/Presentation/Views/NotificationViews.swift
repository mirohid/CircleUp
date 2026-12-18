import SwiftUI

struct NotificationRow: View {
    let notification: AppNotification
    var onTap: () -> Void
    var body: some View {
        Button(action: onTap) {
            HStack(alignment: .top, spacing: AppSpacing.md) {
                Image(systemName: notification.category.symbol).font(.body).foregroundStyle(AppColors.primary)
                    .frame(width: 40, height: 40).background(AppColors.primaryLight, in: Circle()).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(notification.title).font(AppTypography.headline.weight(notification.isRead ? .regular : .semibold)).foregroundStyle(AppColors.textPrimary).multilineTextAlignment(.leading)
                    if !notification.body.isEmpty { Text(notification.body).font(AppTypography.subheadline).foregroundStyle(AppColors.textSecondary).multilineTextAlignment(.leading) }
                    notification.createdAt.relativeText.font(AppTypography.caption).foregroundStyle(AppColors.textSecondary)
                }
                Spacer(minLength: 0)
                if !notification.isRead { Circle().fill(AppColors.primary).frame(width: 10, height: 10).padding(.top, 6).accessibilityHidden(true) }
            }
            .frame(minHeight: 56).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityValue(notification.isRead ? "" : String(localized: "Unread"))
        .accessibilityIdentifier("notification.\(notification.id)")
    }
}

/// NOT-001 Notifications Center.
struct NotificationCenterView: View {
    @Environment(TabRouter.self) private var router
    @State var viewModel: NotificationCenterViewModel

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: AppSpacing.lg) {
                VStack(spacing: 0) {
                    ForEach(Array(NotificationCategory.allCases.enumerated()), id: \.element) { i, c in
                        if i > 0 { Divider() }
                        SectionLink(title: LocalizedStringKey(c.title), icon: c.symbol, badge: viewModel.counts[c] ?? 0) { router.push(.notificationList(c)) }.padding(.horizontal, AppSpacing.md)
                    }
                }.background(AppColors.card, in: RoundedRectangle(cornerRadius: AppRadius.lg)).overlay(RoundedRectangle(cornerRadius: AppRadius.lg).stroke(AppColors.border))
                if let e = viewModel.error { ErrorBanner(error: e) }
                Text("Recent").font(AppTypography.headline).foregroundStyle(AppColors.textPrimary)
                switch viewModel.state {
                case .idle, .loading: ForEach(0..<4, id: \.self) { _ in SkeletonBlock(height: 64) }
                case .failed(let e): ErrorBanner(error: e) { Task { await viewModel.load() } }
                case .empty: EmptyStateView(icon: "bell.slash", title: "You're all caught up", message: "Updates about your activities, connections and Circles will show up here.")
                case .loaded(let items):
                    ForEach(items) { n in
                        NotificationRow(notification: n) { Task { if let r = await viewModel.open(n) { router.push(r) } } }
                        Divider()
                    }
                    if viewModel.hasMore { Button("Load more") { Task { await viewModel.loadMore() } }.frame(maxWidth: .infinity).onAppear { Task { await viewModel.loadMore() } } }
                }
            }.padding(AppSpacing.screenPadding).readableWidth()
        }
        .appScreenBackground().refreshable { await viewModel.load() }
        .navigationTitle("Notifications").navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button { Task { await viewModel.markAllRead() } } label: { Image(systemName: "checkmark.circle") }.disabled(viewModel.totalUnread == 0)
                    .accessibilityLabel("Mark all as read").accessibilityIdentifier("notifications.markAll")
                Button { router.push(.notificationPreferences) } label: { Image(systemName: "gearshape") }.accessibilityLabel("Notification settings").accessibilityIdentifier("notifications.settings")
            }
        }
        .task { await viewModel.load() }
    }
}

/// NOT-002 Activity, NOT-003 Connection and NOT-004 Circle notifications.
struct NotificationListView: View {
    @Environment(TabRouter.self) private var router
    @State var viewModel: NotificationListViewModel

    private var emptyMessage: LocalizedStringKey {
        switch viewModel.category {
        case .activity: "Reminders, join requests and updates about your activities appear here."
        case .connection: "Connection requests and follows appear here."
        case .circle: "Posts, invitations and polls from your Circles appear here."
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            Picker("Filter", selection: $viewModel.unreadOnly) { Text("All").tag(false); Text("Unread").tag(true) }
                .pickerStyle(.segmented).padding(AppSpacing.screenPadding)
            LoadStateContent(state: viewModel.state, emptyIcon: viewModel.category.symbol, emptyTitle: "No \(viewModel.category.title.lowercased()) notifications", emptyMessage: emptyMessage, retry: { Task { await viewModel.load() } }) { _ in
                List {
                    if let e = viewModel.error { ErrorBanner(error: e).listRowBackground(Color.clear) }
                    if viewModel.visible.isEmpty { Text("No unread notifications").foregroundStyle(AppColors.textSecondary).listRowBackground(Color.clear) }
                    ForEach(viewModel.visible) { n in
                        NotificationRow(notification: n) { Task { if let r = await viewModel.open(n) { router.push(r) } } }
                            .swipeActions { Button("Delete", role: .destructive) { Task { await viewModel.delete(n) } } }
                            .task { await viewModel.loadMoreIfNeeded(current: n) }
                    }
                    if viewModel.isLoadingMore { ProgressView().frame(maxWidth: .infinity).listRowBackground(Color.clear) }
                }.listStyle(.plain).scrollContentBackground(.hidden)
            }
        }
        .readableWidth().appScreenBackground()
        .navigationTitle(viewModel.category.title).navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .topBarTrailing) { Button { Task { await viewModel.markAllRead() } } label: { Image(systemName: "checkmark.circle") }.disabled(viewModel.unreadCount == 0).accessibilityLabel("Mark all as read") } }
        .task { await viewModel.load() }
    }
}

/// NOT-005 Notification Preferences.
struct NotificationPreferencesView: View {
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    @State var viewModel: NotificationPreferencesViewModel

    var body: some View {
        LoadStateContent(state: viewModel.state, emptyIcon: "bell", emptyTitle: "Unavailable", emptyMessage: "", retry: { Task { await viewModel.load() } }) { _ in
            ScreenScaffold {
                permissionCard
                if let e = viewModel.error { ErrorBanner(error: e) }
                group("Activities") {
                    ToggleRow(title: "Activity updates", subtitle: "Join decisions, changes and cancellations", isOn: bind(\.activityUpdates), identifier: "pref.activityUpdates"); Divider()
                    ToggleRow(title: "Reminders", subtitle: "Before activities you've joined", isOn: bind(\.activityReminders), identifier: "pref.reminders")
                }
                group("People & Circles") {
                    ToggleRow(title: "Connection requests", isOn: bind(\.connectionRequests), identifier: "pref.connections"); Divider()
                    ToggleRow(title: "Circle activity", subtitle: "Posts, polls and invitations", isOn: bind(\.circleActivity), identifier: "pref.circles"); Divider()
                    ToggleRow(title: "Chat messages", isOn: bind(\.chatMessages), identifier: "pref.chat")
                }
                group("Email") { ToggleRow(title: "Weekly digest", subtitle: "A summary of what's happening near you", isOn: bind(\.emailDigest), identifier: "pref.digest") }
                group("Quiet hours") {
                    ToggleRow(title: "Pause notifications", subtitle: "Silence push notifications during these hours", isOn: bind(\.quietHoursEnabled), identifier: "pref.quiet")
                    if viewModel.preferences.quietHoursEnabled {
                        Divider()
                        AdaptiveRow {
                            hourPicker("From", bind(\.quietStart)); hourPicker("To", bind(\.quietEnd))
                        }
                    }
                }
            }
        }
        .appScreenBackground().navigationTitle("Notification settings").navigationBarTitleDisplayMode(.inline)
        .task { await viewModel.load() }
        .onChange(of: scenePhase) { _, p in if p == .active { Task { await viewModel.refreshPermission() } } }     // returning from system Settings
    }

    @ViewBuilder private var permissionCard: some View {
        switch viewModel.permission {
        case .granted: Label("Push notifications are on", systemImage: "checkmark.circle.fill").font(AppTypography.subheadline).foregroundStyle(AppColors.success)
        case .notDetermined:
            VStack(alignment: .leading, spacing: AppSpacing.sm) {
                Text("Turn on push notifications").font(AppTypography.headline)
                Text("Get reminders and replies even when CircleUp is closed.").font(AppTypography.subheadline).foregroundStyle(AppColors.textSecondary)
                Button("Enable notifications") { Task { await viewModel.requestPermission() } }.buttonStyle(.appPrimary).accessibilityIdentifier("pref.enable")
            }.appCard()
        case .denied, .restricted:
            VStack(alignment: .leading, spacing: AppSpacing.sm) {
                Label("Notifications are off in Settings", systemImage: "bell.slash").font(AppTypography.headline)
                Text("You can still choose what you'd like to hear about. Turn notifications on in iOS Settings to receive them.").font(AppTypography.subheadline).foregroundStyle(AppColors.textSecondary)
                Button("Open Settings") { if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) } }.buttonStyle(.appSecondary).accessibilityIdentifier("pref.openSettings")
            }.appCard()
        }
    }

    private func group<C: View>(_ title: LocalizedStringKey, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: AppSpacing.xs) {
            Text(title).font(AppTypography.subheadline.weight(.semibold)).foregroundStyle(AppColors.textSecondary)
            VStack(alignment: .leading, spacing: AppSpacing.sm) { content() }.padding(AppSpacing.md).frame(maxWidth: .infinity, alignment: .leading)
                .background(AppColors.card, in: RoundedRectangle(cornerRadius: AppRadius.lg)).overlay(RoundedRectangle(cornerRadius: AppRadius.lg).stroke(AppColors.border))
        }
    }
    private func bind<V>(_ kp: WritableKeyPath<NotificationPreferences, V>) -> Binding<V> {
        Binding(get: { viewModel.preferences[keyPath: kp] }, set: { viewModel.preferences[keyPath: kp] = $0; Task { await viewModel.commit() } })
    }
    private func hourPicker(_ title: LocalizedStringKey, _ selection: Binding<Int>) -> some View {
        HStack { Text(title).foregroundStyle(AppColors.textPrimary); Spacer()
            Picker(title, selection: selection) { ForEach(0..<24, id: \.self) { Text(Self.label($0)).tag($0) } }.pickerStyle(.menu) }
            .frame(minHeight: 44)
    }
    static func label(_ hour: Int) -> String {
        Calendar.current.date(from: DateComponents(hour: hour)).map { $0.formatted(.dateTime.hour()) } ?? "\(hour):00"
    }
}
