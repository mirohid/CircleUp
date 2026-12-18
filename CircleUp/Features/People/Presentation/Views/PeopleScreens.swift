import SwiftUI

/// PPL-001 User Profile.
struct UserProfileView: View {
    @Environment(AppContainer.self) private var container
    @Environment(TabRouter.self) private var router
    @State var viewModel: UserProfileViewModel
    @State private var confirmRemove = false

    var body: some View {
        LoadStateContent(state: viewModel.state, emptyIcon: "person.slash", emptyTitle: "Profile unavailable", emptyMessage: "This person may have left CircleUp.", retry: { Task { await viewModel.load() } }) { _ in
            if let p = viewModel.profile { content(p) }
        }
        .appScreenBackground().navigationTitle("Profile").navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if let p = viewModel.profile, p.summary.connection != .isSelf {
                Menu {
                    Button("Report", systemImage: "flag") { router.push(.reportUser(id: p.summary.id, name: p.summary.name)) }
                    Button("Block", systemImage: "hand.raised", role: .destructive) { router.push(.blockUser(id: p.summary.id, name: p.summary.name)) }
                } label: { Image(systemName: "ellipsis") }.accessibilityLabel("More options").accessibilityIdentifier("profile.more")
            }
        }
        .onAppear { Task { await viewModel.load() } }
        .confirmationDialog("Remove connection?", isPresented: $confirmRemove, titleVisibility: .visible) {
            Button("Remove", role: .destructive) { Task { await viewModel.removeConnection() } }
        } message: { Text("They won't be notified. You can connect again later.") }
    }

    private func content(_ p: PersonProfile) -> some View {
        let s = p.summary
        return ScreenScaffold {
            VStack(spacing: AppSpacing.sm) {
                AvatarCircle(name: s.name, size: 96)
                Text(s.name).font(AppTypography.title).foregroundStyle(AppColors.textPrimary)
                Label(s.city, systemImage: "mappin.and.ellipse").font(AppTypography.caption).foregroundStyle(AppColors.textSecondary)
                if p.followsMe { Text("Follows you").font(AppTypography.caption).padding(.horizontal, 8).padding(.vertical, 2).background(AppColors.primaryLight, in: Capsule()).foregroundStyle(AppColors.primary) }
            }.frame(maxWidth: .infinity)
            if let e = viewModel.error { ErrorBanner(error: e) }
            HStack {
                stat(p.connectionCount, "Connections", nil)
                stat(p.followerCount, "Followers") { router.push(.followers(id: s.id, name: s.name)) }
                stat(p.followingCount, "Following") { router.push(.following(id: s.id, name: s.name)) }
            }
            actions(s)
            Text(p.bio).font(AppTypography.body).foregroundStyle(AppColors.textSecondary)
            if !s.interests.isEmpty { HStack { ForEach(s.interests, id: \.self) { Text($0).font(AppTypography.caption).padding(.horizontal, 10).padding(.vertical, 4).background(AppColors.primaryLight, in: Capsule()).foregroundStyle(AppColors.primary) } } }
            if s.connection != .isSelf, s.mutualCount > 0 {
                SectionLink(title: "Mutual connections", subtitle: "\(s.mutualCount) in common", icon: "person.2") { router.push(.mutualConnections(id: s.id, name: s.name)) }
                    .padding(.horizontal, AppSpacing.md).background(AppColors.card, in: RoundedRectangle(cornerRadius: AppRadius.lg)).overlay(RoundedRectangle(cornerRadius: AppRadius.lg).stroke(AppColors.border))
            }
            VStack(alignment: .leading, spacing: AppSpacing.xs) {
                Label(p.hostedCount == 1 ? "Hosted 1 activity" : "Hosted \(p.hostedCount) activities", systemImage: "calendar")
                if !p.sharedCircles.isEmpty { Label("Circles: \(p.sharedCircles.joined(separator: ", "))", systemImage: AppIcons.circles) }
                Label("On CircleUp since \(p.memberSince.formatted(.dateTime.month(.wide).year()))", systemImage: "clock")
            }.font(AppTypography.caption).foregroundStyle(AppColors.textSecondary)
        }
    }

    private func stat(_ n: Int, _ label: LocalizedStringKey, _ action: (() -> Void)?) -> some View {
        let v = VStack { Text("\(n)").font(AppTypography.headline).foregroundStyle(AppColors.textPrimary); Text(label).font(AppTypography.caption).foregroundStyle(AppColors.textSecondary) }.frame(maxWidth: .infinity, minHeight: 48)
        return Group { if let action { Button(action: action) { v }.buttonStyle(.plain) } else { v } }
    }

    @ViewBuilder private func actions(_ s: PersonSummary) -> some View {
        switch s.connection {
        case .isSelf: EmptyView()
        case .none: Button("Connect") { router.push(.connectRequest(person: s)) }.buttonStyle(.appPrimary).accessibilityIdentifier("profile.connect")
        case .requestSent(let id): Button("Cancel request") { Task { await viewModel.cancelRequest(id) } }.buttonStyle(.appOutline).disabled(viewModel.isSubmitting).accessibilityIdentifier("profile.cancelRequest")
        case .requestReceived(let id):
            AdaptiveRow { Button("Decline") { Task { await viewModel.respond(id, accept: false) } }.buttonStyle(.appOutline)
                Button("Accept") { Task { await viewModel.respond(id, accept: true) } }.buttonStyle(.appPrimary).accessibilityIdentifier("profile.accept") }.disabled(viewModel.isSubmitting)
        case .connected:
            Menu { Button("Remove connection", role: .destructive) { confirmRemove = true } } label: { Label("Connected", systemImage: "checkmark").frame(maxWidth: .infinity, minHeight: AppSpacing.buttonHeight) }.buttonStyle(.appSecondary)
        }
        if s.connection != .isSelf {
            Button { Task { if let id = await viewModel.openChat(using: container.chat) { router.push(.conversation(id: id)) } } } label: { Label("Message", systemImage: "bubble.left") }
                .buttonStyle(.appSecondary).disabled(viewModel.isSubmitting).accessibilityIdentifier("profile.message")
            Button { Task { await viewModel.toggleFollow() } } label: { Label(s.isFollowing ? "Following" : "Follow", systemImage: s.isFollowing ? "checkmark" : "plus") }
                .buttonStyle(.appOutline).disabled(viewModel.isSubmitting).accessibilityIdentifier("profile.follow")
        }
    }
}

/// PPL-002 People Discovery.
struct PeopleDiscoveryView: View {
    @Environment(TabRouter.self) private var router
    @State var viewModel: PeopleDiscoveryViewModel
    var body: some View {
        PeopleListBody(state: viewModel.state, visible: viewModel.state.value ?? [], emptyTitle: "No one found", emptyMessage: "Try a different name, interest or city.", emptyIcon: "magnifyingglass",
                       error: viewModel.error, retry: { Task { await viewModel.load() } }, loadMore: { Task { await viewModel.loadMore() } })
            .appScreenBackground().navigationTitle("Find people").navigationBarTitleDisplayMode(.inline)
            .searchable(text: $viewModel.query, prompt: "Name, interest or city")
            .toolbar { Button { router.push(.suggestedFriends) } label: { Image(systemName: "sparkles") }.accessibilityLabel("Suggested friends") }
            .onAppear { Task { await viewModel.load() } }
    }
}

/// PPL-003 Send Connection Request.
struct SendRequestView: View {
    @Environment(TabRouter.self) private var router
    @State var viewModel: SendRequestViewModel
    var body: some View {
        ScreenScaffold {
            HStack(spacing: AppSpacing.md) {
                AvatarCircle(name: viewModel.person.name, size: 64)
                VStack(alignment: .leading) { Text(viewModel.person.name).font(AppTypography.title).foregroundStyle(AppColors.textPrimary)
                    Text(viewModel.person.headline).font(AppTypography.caption).foregroundStyle(AppColors.textSecondary).lineLimit(2) }
            }
            Text("Add a note so they know who you are. This is optional.").font(AppTypography.body).foregroundStyle(AppColors.textSecondary)
            if let e = viewModel.error { ErrorBanner(error: e) }
            FormTextArea(title: "Message", text: $viewModel.message, limit: PeopleRules.maxRequestMessage, error: viewModel.messageError, identifier: "connect.message")
            LoadingButton(title: "Send request", isLoading: viewModel.isSubmitting) {
                Task { if await viewModel.send() != nil { router.path.removeLast(); router.push(.requestSent(name: viewModel.person.name)) } }
            }.disabled(viewModel.messageError != nil).accessibilityIdentifier("connect.send")
        }.navigationTitle("Connect").navigationBarTitleDisplayMode(.inline)
    }
}

/// PPL-004 Connection Request Sent.
struct RequestSentView: View {
    @Environment(TabRouter.self) private var router
    let name: String
    var body: some View {
        VStack(spacing: AppSpacing.lg) {
            Spacer()
            Image(systemName: "paperplane.fill").font(.system(size: 64)).foregroundStyle(AppColors.success).accessibilityHidden(true)
            Text("Request sent").font(AppTypography.largeTitle).foregroundStyle(AppColors.textPrimary)
            Text("\(name) will be notified. You'll see their reply in Requests.").font(AppTypography.body).foregroundStyle(AppColors.textSecondary).multilineTextAlignment(.center)
            Spacer()
            Button("View requests") { router.path.removeLast(); router.push(.connectionRequests) }.buttonStyle(.appOutline)
            Button("Done") { router.path.removeLast() }.buttonStyle(.appPrimary).accessibilityIdentifier("requestSent.done")
        }.padding(AppSpacing.screenPadding).appScreenBackground().navigationBarBackButtonHidden()
    }
}

/// PPL-005 Connection Requests.
struct ConnectionRequestsView: View {
    @Environment(TabRouter.self) private var router
    @State var viewModel: ConnectionRequestsViewModel
    var body: some View {
        VStack(spacing: 0) {
            LoadStateContent(state: viewModel.state, emptyIcon: "person.badge.plus", emptyTitle: "No requests", emptyMessage: "Connection requests you send and receive show up here.", retry: { Task { await viewModel.load() } }) { _ in
                ScrollView {
                    LazyVStack(spacing: AppSpacing.md) {
                        if let e = viewModel.error { ErrorBanner(error: e) }
                        if viewModel.shown.isEmpty { EmptyStateView(icon: "person.badge.plus", title: viewModel.tab == .received ? "No requests to review" : "No pending requests", message: viewModel.tab == .received ? "When someone asks to connect, you'll see it here." : "Requests you send stay here until they reply.") }
                        ForEach(viewModel.shown) { r in
                            VStack(alignment: .leading, spacing: AppSpacing.sm) {
                                Button { router.push(.user(id: r.person.id)) } label: {
                                    HStack { AvatarCircle(name: r.person.name, size: 48)
                                        VStack(alignment: .leading) { Text(r.person.name).font(AppTypography.headline).foregroundStyle(AppColors.textPrimary); r.createdAt.relativeText.font(AppTypography.caption).foregroundStyle(AppColors.textSecondary) }; Spacer() }
                                }.buttonStyle(.plain)
                                if !r.message.isEmpty { Text(r.message).font(AppTypography.body).foregroundStyle(AppColors.textSecondary) }
                                if viewModel.tab == .received {
                                    AdaptiveRow { Button("Decline") { Task { await viewModel.respond(r, accept: false) } }.buttonStyle(.appOutline)
                                        Button("Accept") { Task { await viewModel.respond(r, accept: true) } }.buttonStyle(.appPrimary).accessibilityIdentifier("request.accept.\(r.id)") }.disabled(viewModel.busyID != nil)
                                } else {
                                    Button("Cancel request") { Task { await viewModel.cancel(r) } }.buttonStyle(.appOutline).disabled(viewModel.busyID != nil)
                                }
                            }.appCard()
                        }
                    }.padding(AppSpacing.screenPadding)
                }.refreshable { await viewModel.load() }
            }
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            Picker("Tab", selection: $viewModel.tab) {
                Text("Received (\(viewModel.state.value?.received.count ?? 0))").tag(ConnectionRequestsViewModel.Tab.received)
                Text("Sent (\(viewModel.state.value?.sent.count ?? 0))").tag(ConnectionRequestsViewModel.Tab.sent)
            }.pickerStyle(.segmented).padding(AppSpacing.screenPadding).background(AppColors.background)
        }
        .appScreenBackground().navigationTitle("Requests").navigationBarTitleDisplayMode(.inline).onAppear { Task { await viewModel.load() } }
    }
}

/// PPL-006 My Connections, PPL-007 Mutual, PPL-008 Followers, PPL-009 Following — one list, four contexts.
struct PeopleListView: View {
    @State var viewModel: PeopleListViewModel
    let title: LocalizedStringKey
    let emptyTitle: LocalizedStringKey
    let emptyMessage: LocalizedStringKey
    @State private var pendingRemoval: PersonSummary?

    var body: some View {
        PeopleListBody(state: viewModel.state, visible: viewModel.visible, emptyTitle: emptyTitle, emptyMessage: emptyMessage, showMutuals: viewModel.kind != .connections,
                       error: viewModel.error, retry: { Task { await viewModel.load(force: true) } }, loadMore: { Task { await viewModel.loadMore() } },
                       swipe: viewModel.kind == .connections ? { p in AnyView(Button("Remove", role: .destructive) { pendingRemoval = p }) } : nil)
            .appScreenBackground().navigationTitle(title).navigationBarTitleDisplayMode(.inline)
            .searchable(text: $viewModel.query, prompt: "Search")
            .confirmationDialog("Remove \(pendingRemoval?.name ?? "")?", isPresented: Binding(get: { pendingRemoval != nil }, set: { if !$0 { pendingRemoval = nil } }), titleVisibility: .visible) {
                Button("Remove connection", role: .destructive) { if let p = pendingRemoval { Task { await viewModel.remove(p) } } }
            }
            .onAppear { Task { await viewModel.load(force: true) } }
    }
}

/// PPL-010 Suggested Friends.
struct SuggestedFriendsView: View {
    @Environment(TabRouter.self) private var router
    @State var viewModel: SuggestedFriendsViewModel
    var body: some View {
        LoadStateContent(state: viewModel.state, emptyIcon: "sparkles", emptyTitle: "No suggestions right now", emptyMessage: "Join Circles and attend activities to meet more people.", retry: { Task { await viewModel.load() } }) { list in
            ScrollView {
                LazyVStack(spacing: AppSpacing.md) {
                    if let e = viewModel.error { ErrorBanner(error: e) }
                    ForEach(list) { p in
                        VStack(alignment: .leading, spacing: AppSpacing.sm) {
                            PersonRow(person: p)
                            AdaptiveRow {
                                Button("Dismiss") { viewModel.dismiss(p) }.buttonStyle(.appOutline)
                                if p.connection == .none {
                                    LoadingButton(title: "Connect", isLoading: viewModel.pending.contains(p.id)) { Task { await viewModel.connect(p) } }.accessibilityIdentifier("suggest.connect.\(p.id)")
                                } else { ConnectionBadge(state: p.connection).frame(maxWidth: .infinity) }
                            }
                        }.appCard()
                    }
                }.padding(AppSpacing.screenPadding)
            }
        }
        .appScreenBackground().navigationTitle("Suggested friends").navigationBarTitleDisplayMode(.inline).onAppear { Task { await viewModel.load() } }
    }
}

/// PPL-011 Block User.
struct BlockUserView: View {
    @Environment(TabRouter.self) private var router
    @State var viewModel: BlockUserViewModel
    let name: String
    var body: some View {
        VStack(spacing: AppSpacing.lg) {
            Spacer()
            Image(systemName: "hand.raised.fill").font(.system(size: 56)).foregroundStyle(AppColors.error).accessibilityHidden(true)
            Text("Block \(name)?").font(AppTypography.largeTitle).foregroundStyle(AppColors.textPrimary).multilineTextAlignment(.center)
            VStack(alignment: .leading, spacing: AppSpacing.sm) {
                Label("They won't be able to find your profile or contact you.", systemImage: "eye.slash")
                Label("Any connection, follow or pending request between you is removed.", systemImage: "person.2.slash")
                Label("They aren't told you blocked them.", systemImage: "bell.slash")
            }.font(AppTypography.subheadline).foregroundStyle(AppColors.textSecondary)
            if let e = viewModel.error { ErrorBanner(error: e) }
            Spacer()
            LoadingButton(title: "Block", isLoading: viewModel.isSubmitting, destructive: true) {
                Task { if await viewModel.block() { router.path.removeLast(min(2, router.path.count)) } }
            }.accessibilityIdentifier("block.confirm")
            Button("Cancel") { router.path.removeLast() }.buttonStyle(.appOutline)
        }.padding(AppSpacing.screenPadding).appScreenBackground().navigationTitle("Block").navigationBarTitleDisplayMode(.inline)
    }
}

/// PPL-012 Report User.
struct ReportUserView: View {
    @Environment(TabRouter.self) private var router
    @State var viewModel: ReportUserViewModel
    let name: String
    @State private var sent = false
    var body: some View {
        if sent {
            VStack(spacing: AppSpacing.lg) {
                Spacer(); Image(systemName: AppIcons.check).font(.system(size: 72)).foregroundStyle(AppColors.success).accessibilityHidden(true)
                Text("Thanks for letting us know").font(AppTypography.title).foregroundStyle(AppColors.textPrimary)
                Text(viewModel.alsoBlock ? "We'll review your report. \(name) has been blocked." : "We'll review your report. It's confidential.").font(AppTypography.body).foregroundStyle(AppColors.textSecondary).multilineTextAlignment(.center)
                Spacer(); Button("Done") { router.path.removeLast(min(viewModel.alsoBlock ? 2 : 1, router.path.count)) }.buttonStyle(.appPrimary).accessibilityIdentifier("reportUser.done")
            }.padding(AppSpacing.screenPadding).appScreenBackground().navigationBarBackButtonHidden()
        } else {
            ScreenScaffold {
                Text("Report \(name)").font(AppTypography.largeTitle).foregroundStyle(AppColors.textPrimary)
                if let e = viewModel.error { ErrorBanner(error: e) }
                VStack(spacing: 0) {
                    ForEach(ReportReason.allCases) { r in
                        Button { viewModel.reason = r } label: {
                            HStack { Text(r.name).foregroundStyle(AppColors.textPrimary); Spacer(); Image(systemName: viewModel.reason == r ? "largecircle.fill.circle" : "circle").foregroundStyle(AppColors.primary) }.padding(AppSpacing.md).frame(minHeight: 48)
                        }.accessibilityAddTraits(viewModel.reason == r ? .isSelected : []).accessibilityIdentifier("reportUser.\(r.rawValue)")
                        if r != ReportReason.allCases.last { Divider() }
                    }
                }.background(AppColors.card, in: RoundedRectangle(cornerRadius: AppRadius.lg)).overlay(RoundedRectangle(cornerRadius: AppRadius.lg).stroke(AppColors.border))
                FormTextArea(title: "Details (optional)", text: $viewModel.details, limit: 500, error: nil, identifier: "reportUser.details")
                ToggleRow(title: "Also block \(name)", subtitle: "Removes any connection and hides you from each other.", isOn: $viewModel.alsoBlock, identifier: "reportUser.alsoBlock")
                LoadingButton(title: "Submit report", isLoading: viewModel.isSubmitting) { Task { sent = await viewModel.send() } }.disabled(viewModel.reason == nil).accessibilityIdentifier("reportUser.submit")
            }.navigationTitle("Report").navigationBarTitleDisplayMode(.inline)
        }
    }
}
