import SwiftUI

/// CHAT-001 Chat Inbox.
struct ChatInboxView: View {
    @Environment(TabRouter.self) private var router
    @State var viewModel: ChatInboxViewModel

    var body: some View {
        Group {
            switch viewModel.state {
            case .idle, .loading:
                VStack(spacing: AppSpacing.md) { ForEach(0..<5, id: \.self) { _ in SkeletonBlock(height: 56) } }.padding(AppSpacing.screenPadding).frame(maxHeight: .infinity, alignment: .top)
            case .failed(let e): ErrorBanner(error: e) { Task { await viewModel.load(force: true) } }.padding().frame(maxHeight: .infinity, alignment: .top)
            case .empty:
                VStack(spacing: AppSpacing.md) {
                    if viewModel.requestCount > 0 { requestsRow.padding(.horizontal, AppSpacing.screenPadding) }
                    EmptyStateView(icon: AppIcons.chats, title: "No messages yet", message: "Join an activity or connect with someone to start chatting.", actionTitle: "New message") { router.push(.newConversation) }
                }
            case .loaded:
                List {
                    if let e = viewModel.error { ErrorBanner(error: e).listRowBackground(Color.clear) }
                    if viewModel.requestCount > 0 { requestsRow.listRowBackground(AppColors.background) }
                    ForEach(viewModel.filtered) { c in
                        Button { router.push(.conversation(id: c.id)) } label: { row(c) }
                            .listRowBackground(AppColors.background)
                            .swipeActions { Button(c.notifications.isMuted() ? "Unmute" : "Mute", systemImage: c.notifications.isMuted() ? "bell" : "bell.slash") { Task { await viewModel.toggleMute(c) } }.tint(AppColors.primary) }
                    }
                }
                .listStyle(.plain)
                .overlay { if viewModel.filtered.isEmpty { EmptyStateView(icon: AppIcons.search, title: "No results", message: "No conversations match your search.") } }
                .searchable(text: $viewModel.query, prompt: "Search chats")
                .refreshable { await viewModel.load(force: true) }
            }
        }
        .appScreenBackground()
        .navigationTitle("Chats")
        .toolbar {
            ToolbarItemGroup {
                Button { router.push(.chatSearch) } label: { Image(systemName: "magnifyingglass") }.accessibilityLabel("Search messages").accessibilityIdentifier("chats.search")
                Button { router.push(.newConversation) } label: { Image(systemName: "square.and.pencil") }.accessibilityLabel("New conversation").accessibilityIdentifier("chats.new")
            }
        }
        .onAppear { Task { await viewModel.load(force: true) } }
        #if DEBUG
        .task {
            // Dev hook: `-CUPushChat c1` opens a conversation; `requests`, `new`, `group`, `search`, `details:c1`, `members:c1`, `notif:c1`, `leave:c1`.
            let a = ProcessInfo.processInfo.arguments
            guard let i = a.firstIndex(of: "-CUPushChat"), i + 1 < a.count, router.path.isEmpty else { return }
            let parts = a[i + 1].split(separator: ":").map(String.init), id = parts.count > 1 ? parts[1] : parts[0]
            switch parts[0] {
            case "requests": router.push(.chatRequests)
            case "new": router.push(.newConversation)
            case "group": router.push(.createGroup)
            case "search": router.push(.chatSearch)
            case "details": router.push(.chatDetails(id: id))
            case "members": router.push(.groupMembers(id: id))
            case "notif": router.push(.groupNotifications(id: id))
            case "leave": router.push(.leaveGroup(id: id, name: "Sunrise Hikers"))
            default: router.push(.conversation(id: id))
            }
        }
        #endif
    }

    private var requestsRow: some View {
        SectionLink(title: "Message requests", subtitle: "From people you're not connected with", icon: "envelope.badge", badge: viewModel.requestCount) { router.push(.chatRequests) }
    }

    private func row(_ c: Conversation) -> some View {
        HStack(spacing: AppSpacing.sm) {
            if c.isGroup { Image(systemName: "person.3.fill").foregroundStyle(AppColors.primary).frame(width: 48, height: 48).background(AppColors.primaryLight, in: Circle()).accessibilityHidden(true) }
            else { AvatarCircle(name: c.title, size: 48) }
            VStack(alignment: .leading, spacing: 2) {
                HStack {
                    Text(c.title).font(AppTypography.headline).foregroundStyle(AppColors.textPrimary)
                    if c.notifications.isMuted() { Image(systemName: "bell.slash.fill").font(.caption).foregroundStyle(AppColors.textSecondary).accessibilityLabel("Muted") }
                    Spacer()
                    Text(c.lastMessageAt, format: .relative(presentation: .numeric, unitsStyle: .abbreviated)).font(AppTypography.caption).foregroundStyle(AppColors.textSecondary)
                }
                HStack {
                    Text(c.requestState == .outgoingPending ? String(localized: "Request sent") : c.lastMessage).font(AppTypography.subheadline).foregroundStyle(AppColors.textSecondary).lineLimit(1)
                    Spacer()
                    if c.unreadCount > 0 { Text("\(c.unreadCount)").font(AppTypography.caption.weight(.bold)).foregroundStyle(AppColors.onPrimary)
                        .padding(.horizontal, 7).padding(.vertical, 2).background(c.notifications.isMuted() ? AppColors.textSecondary : AppColors.primary, in: Capsule()).accessibilityLabel("\(c.unreadCount) unread") }
                }
            }
        }.padding(.vertical, AppSpacing.xxs).accessibilityIdentifier("chat.\(c.id)")
    }
}
