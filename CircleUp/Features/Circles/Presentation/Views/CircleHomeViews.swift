import SwiftUI

/// CIR-001 Circle Details.
struct CircleDetailView: View {
    @Environment(AppContainer.self) private var container
    @Environment(TabRouter.self) private var router
    @State var viewModel: CircleDetailViewModel

    var body: some View {
        Group {
            switch viewModel.state {
            case .idle, .loading: SkeletonList(count: 2, height: 86, headerHeight: 160)
            case .failed(let e): LoadFailureView(error: e) { Task { await viewModel.load() } }
            case .empty: EmptyStateView(icon: AppIcons.circles, title: "Circle not found", message: "It may have been removed.")
            case .loaded(let d): content(d)
            }
        }
        .appScreenBackground().navigationTitle(viewModel.detail?.summary.name ?? "").navigationBarTitleDisplayMode(.inline)
        .onAppear { Task { await viewModel.load() } }
    }

    private func content(_ d: CircleDetail) -> some View {
        let id = viewModel.circleID, st = d.myStatus
        return ScrollView {
            VStack(alignment: .leading, spacing: AppSpacing.lg) {
                header(d)
                if let e = viewModel.error { ErrorBanner(error: e) }
                actions(d)
                if !d.contentVisible {
                    EmptyStateView(icon: "lock.fill", title: "This Circle is private", message: "Join to see posts, members and activities.")
                } else {
                    VStack(spacing: 0) {
                        SectionLink(title: "About and rules", subtitle: "\(d.rules.count) rules", icon: "info.circle") { router.push(.circleAbout(id: id)) }; Divider()
                        SectionLink(title: "Members", subtitle: "\(d.summary.memberCount) people", icon: "person.2") { router.push(.circleMembers(id: id, status: st)) }; Divider()
                        SectionLink(title: "Activities", subtitle: "\(d.activityCount) upcoming", icon: "calendar") { router.push(.circleActivities(id: id)) }; Divider()
                        SectionLink(title: "Announcements", icon: "megaphone") { router.push(.circleAnnouncements(id: id, status: st)) }
                        if st.isMember { Divider(); SectionLink(title: "Invite people", icon: "person.badge.plus") { router.push(.inviteMembers(id: id)) } }
                    }.padding(.horizontal, AppSpacing.md).appGroupedCard()
                    if st.canModerate { adminTools(d) }
                    feedPreview(d)
                }
            }.padding(AppSpacing.screenPadding)
        }.refreshable { await viewModel.load() }
    }

    private func header(_ d: CircleDetail) -> some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            LinearGradient(colors: [AppColors.primary, AppColors.primaryDark], startPoint: .topLeading, endPoint: .bottomTrailing)
                .frame(height: 120).clipShape(RoundedRectangle(cornerRadius: AppRadius.lg))
                .overlay(Image(systemName: d.summary.category.symbol).font(.system(size: 44)).foregroundStyle(AppColors.onPrimary.opacity(0.9)))
                .accessibilityHidden(true)
            Text(d.summary.name).appScreenTitle()
            HStack(spacing: AppSpacing.md) {
                Label("\(d.summary.memberCount) members", systemImage: "person.2")
                Label(d.isPrivate ? "Private" : "Public", systemImage: d.isPrivate ? "lock" : "globe")
                if d.myStatus.canModerate { RoleBadge(role: d.myStatus == .admin ? .admin : .moderator) }
            }.appCaption()
            Text(d.summary.summary).appBodySecondary()
        }
    }

    @ViewBuilder private func actions(_ d: CircleDetail) -> some View {
        let id = viewModel.circleID
        switch d.myStatus {
        case .none:
            if d.requiresApproval { Button("Request to join") { router.push(.circleJoinRequest(id: id)) }.buttonStyle(.appPrimary).accessibilityIdentifier("circle.requestJoin") }
            else { LoadingButton(title: "Join Circle", isLoading: viewModel.isSubmitting) { Task { await viewModel.joinOpen() } }.accessibilityIdentifier("circle.join") }
        case .requested:
            VStack(spacing: AppSpacing.sm) {
                Label("Your request is waiting for approval", systemImage: "hourglass").appSubheadSecondary()
                Button("Cancel request") { Task { await viewModel.cancelRequest() } }.buttonStyle(.appOutline).disabled(viewModel.isSubmitting)
            }
        case .invited:
            VStack(spacing: AppSpacing.sm) {
                Text("\(d.invitedBy ?? String(localized: "A member")) invited you to join").appSubheadSecondary()
                AdaptiveRow { Button("Decline") { Task { await viewModel.respondToInvite(accept: false) } }.buttonStyle(.appOutline)
                    Button("Accept") { Task { await viewModel.respondToInvite(accept: true) } }.buttonStyle(.appPrimary).accessibilityIdentifier("circle.accept") }.disabled(viewModel.isSubmitting)
            }
        case .member, .moderator, .admin:
            HStack {
                Button { router.push(.createPost(circleID: id)) } label: { Label("New post", systemImage: "square.and.pencil") }.buttonStyle(.appPrimary).accessibilityIdentifier("circle.newPost")
                Button { router.push(.circleSettings(id: id)) } label: { Image(systemName: "gearshape").frame(minWidth: 44, minHeight: 44) }.buttonStyle(.appOutline).frame(width: 64).accessibilityLabel("Circle settings")
            }
        }
    }

    private func adminTools(_ d: CircleDetail) -> some View {
        let id = viewModel.circleID
        return VStack(spacing: 0) {
            SectionLink(title: "Join requests", icon: "person.crop.circle.badge.questionmark") { router.push(.circleRequests(id: id)) }; Divider()
            SectionLink(title: "Moderation", subtitle: "Reports and activity log", icon: "shield.lefthalf.filled") { router.push(.circleModeration(id: id)) }
        }.padding(.horizontal, AppSpacing.md).appGroupedCard()
    }

    private func feedPreview(_ d: CircleDetail) -> some View {
        let id = viewModel.circleID, st = d.myStatus
        return VStack(alignment: .leading, spacing: AppSpacing.sm) {
            HStack { Text("Latest posts").appHeadline(); Spacer()
                Button("See all") { router.push(.circleFeed(id: id, status: st)) }.accessibilityIdentifier("circle.seeAll") }
            if viewModel.previewPosts.isEmpty { Text("No posts yet.").appSubheadSecondary() }
            ForEach(viewModel.previewPosts) { p in
                PostCardView(post: p, canInteract: false, onOpen: { router.push(.postDetail(postID: p.id, circleID: id, status: st)) },
                             onComments: { router.push(.postComments(postID: p.id, circleID: id, status: st)) },
                             onReport: { router.push(.reportContent(circleID: id, target: .post(p.id))) })
            }
        }
    }
}

/// CIR-002 Join Request.
struct CircleJoinRequestView: View {
    @Environment(TabRouter.self) private var router
    @State var viewModel: CircleJoinRequestViewModel
    @State private var result: CircleMembershipStatus?

    var body: some View {
        if let result {
            StatusScreen(icon: result == .member ? AppIcons.check : "paperplane.fill", tint: AppColors.success, title: result == .member ? "You're in!" : "Request sent",
                         message: result == .member ? "Welcome to the Circle." : "An admin will review your request. We'll let you know.", prominent: true) {
                Button("Done") { router.pop() }.buttonStyle(.appPrimary).accessibilityIdentifier("joinRequest.done")
            }.navigationBarBackButtonHidden()
        } else {
            ScreenScaffold {
                Text("Request to join").appScreenTitle()
                Text("Tell the admins a little about yourself. This is optional.").appBodySecondary()
                if let e = viewModel.error { ErrorBanner(error: e) }
                FormTextArea(title: "Your message", text: $viewModel.message, limit: 300, error: viewModel.messageError, identifier: "joinRequest.message")
                LoadingButton(title: "Send request", isLoading: viewModel.isSubmitting) { Task { result = await viewModel.send() } }
                    .disabled(viewModel.messageError != nil).accessibilityIdentifier("joinRequest.send")
            }.navigationTitle("Join request").navigationBarTitleDisplayMode(.inline)
        }
    }
}

/// CIR-012 About and Rules.
struct CircleAboutView: View {
    @State var viewModel: CircleDetailViewModel
    var body: some View {
        LoadStateContent(state: viewModel.state, emptyIcon: AppIcons.circles, emptyTitle: "Not found", emptyMessage: "This Circle may have been removed.", retry: { Task { await viewModel.load() } }) { d in
            ScreenScaffold {
                Text("About").appSectionTitle()
                Text(d.about).appBodySecondary()
                HStack { Label(d.isPrivate ? "Private" : "Public", systemImage: d.isPrivate ? "lock" : "globe")
                    Label("Created \(d.createdAt.formatted(.dateTime.month().year()))", systemImage: "calendar") }.appCaption()
                Divider()
                Text("Community rules").appHeadline()
                if d.rules.isEmpty { Text("This Circle hasn't set any rules yet.").foregroundStyle(AppColors.textSecondary) }
                ForEach(Array(d.rules.enumerated()), id: \.offset) { i, r in
                    HStack(alignment: .top) { Text("\(i + 1)").font(AppTypography.caption.weight(.bold)).foregroundStyle(AppColors.onPrimary).frame(width: 24, height: 24).background(AppColors.primary, in: Circle()); Text(r).font(AppTypography.body).foregroundStyle(AppColors.textPrimary) }
                }
            }
        }
        .appScreenBackground().navigationTitle("About").navigationBarTitleDisplayMode(.inline).onAppear { Task { await viewModel.load() } }
    }
}

/// CIR-007 Circle Activities.
struct CircleActivitiesView: View {
    @State var viewModel: CircleActivitiesViewModel
    var body: some View {
        LoadStateContent(state: viewModel.state, emptyIcon: "calendar", emptyTitle: "No upcoming activities", emptyMessage: "Activities hosted for this Circle will show up here.", retry: { Task { await viewModel.load() } }) { list in
            ScrollView { LazyVStack(spacing: AppSpacing.md) { ForEach(list) { ActivityCardLink(activity: $0) {} } }.padding(AppSpacing.screenPadding) }
        }
        .appScreenBackground().navigationTitle("Activities").navigationBarTitleDisplayMode(.inline).onAppear { Task { await viewModel.load() } }
    }
}

/// CIR-010 Invitations.
struct CircleInvitationsView: View {
    @Environment(TabRouter.self) private var router
    @State var viewModel: InvitationsViewModel
    var body: some View {
        LoadStateContent(state: viewModel.state, emptyIcon: "envelope.open", emptyTitle: "No invitations", emptyMessage: "When someone invites you to a Circle, it will appear here.", retry: { Task { await viewModel.load() } }) { list in
            ScrollView {
                VStack(spacing: AppSpacing.md) {
                    if let e = viewModel.error { ErrorBanner(error: e) }
                    ForEach(list) { i in
                        VStack(alignment: .leading, spacing: AppSpacing.sm) {
                            Button { router.push(.circle(id: i.circle.id)) } label: {
                                HStack { IconTile(systemName: i.circle.category.symbol)
                                    VStack(alignment: .leading) { Text(i.circle.name).appHeadline()
                                        Text("Invited by \(i.invitedBy)").appCaption() }; Spacer() }
                            }.buttonStyle(.plain)
                            AdaptiveRow { Button("Decline") { Task { await viewModel.respond(i, accept: false) } }.buttonStyle(.appOutline)
                                Button("Accept") { Task { await viewModel.respond(i, accept: true) } }.buttonStyle(.appPrimary) }.disabled(viewModel.isSubmitting)
                        }.appCard()
                    }
                }.padding(AppSpacing.screenPadding)
            }
        }
        .appScreenBackground().navigationTitle("Invitations").navigationBarTitleDisplayMode(.inline).onAppear { Task { await viewModel.load() } }
    }
}
