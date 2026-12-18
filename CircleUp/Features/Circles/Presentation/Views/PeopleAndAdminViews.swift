import SwiftUI

/// CIR-005 Circle Members.
struct CircleMembersView: View {
    @Environment(TabRouter.self) private var router
    @State var viewModel: MembersViewModel
    @State private var pendingRemoval: CircleMember?

    var body: some View {
        LoadStateContent(state: viewModel.state, emptyIcon: "person.2", emptyTitle: "No members", emptyMessage: "Members will appear here.", retry: { Task { await viewModel.load(force: true) } }) { _ in
            List {
                if let e = viewModel.error { ErrorBanner(error: e).listRowBackground(Color.clear) }
                ForEach(viewModel.visible) { m in
                    Button { router.push(.memberProfile(circleID: viewModel.circleID, member: m, status: viewModel.myStatus)) } label: {
                        HStack(spacing: AppSpacing.sm) {
                            AvatarCircle(name: m.name, size: 44)
                            VStack(alignment: .leading) { Text(m.isCurrentUser ? "\(m.name) (you)" : m.name).font(AppTypography.headline).foregroundStyle(AppColors.textPrimary)
                                Text("Joined \(m.joinedAt.formatted(.dateTime.month().year()))").font(AppTypography.caption).foregroundStyle(AppColors.textSecondary) }
                            Spacer(); RoleBadge(role: m.role)
                        }.frame(minHeight: 48)
                    }
                    .swipeActions { if viewModel.canRemove(m) { Button("Remove", role: .destructive) { pendingRemoval = m } } }
                    .onAppear { if m.id == viewModel.visible.last?.id { Task { await viewModel.loadMore() } } }
                }
            }.listStyle(.plain)
        }
        .appScreenBackground().navigationTitle("Members").navigationBarTitleDisplayMode(.inline)
        .searchable(text: $viewModel.query, prompt: "Search members")
        .confirmationDialog("Remove \(pendingRemoval?.name ?? "")?", isPresented: Binding(get: { pendingRemoval != nil }, set: { if !$0 { pendingRemoval = nil } }), titleVisibility: .visible) {
            Button("Remove from Circle", role: .destructive) { if let m = pendingRemoval { Task { await viewModel.remove(m) } } }
        } message: { Text("They'll lose access to this Circle's posts and activities.") }
        .onAppear { Task { await viewModel.load(force: true) } }
    }
}

/// CIR-017 Member Profile.
struct MemberProfileView: View {
    @Environment(TabRouter.self) private var router
    @State var viewModel: MembersViewModel
    let member: CircleMember
    @State private var confirmRemove = false

    var body: some View {
        ScreenScaffold {
            VStack(spacing: AppSpacing.sm) {
                AvatarCircle(name: member.name, size: 96)
                Text(member.name).font(AppTypography.title).foregroundStyle(AppColors.textPrimary)
                RoleBadge(role: member.role)
                Text("Member since \(member.joinedAt.formatted(.dateTime.month(.wide).year()))").font(AppTypography.caption).foregroundStyle(AppColors.textSecondary)
            }.frame(maxWidth: .infinity)
            if let e = viewModel.error { ErrorBanner(error: e) }
            if !member.bio.isEmpty { Text(member.bio).font(AppTypography.body).foregroundStyle(AppColors.textSecondary) }
            if !member.interests.isEmpty {
                HStack { ForEach(member.interests, id: \.self) { Text($0).font(AppTypography.caption).padding(.horizontal, 10).padding(.vertical, 4).background(AppColors.primaryLight, in: Capsule()).foregroundStyle(AppColors.primary) } }
            }
            if !member.isCurrentUser {
                if viewModel.canChangeRole(member) {
                    Menu {
                        ForEach([CircleRole.member, .moderator, .admin], id: \.self) { r in Button(r.name) { Task { await viewModel.setRole(member, r); router.path.removeLast() } } }
                    } label: { Label("Change role", systemImage: "person.badge.key").frame(maxWidth: .infinity, minHeight: AppSpacing.buttonHeight) }.buttonStyle(.appSecondary)
                }
                Button { router.push(.user(id: member.id)) } label: { Label("View profile", systemImage: "person.crop.circle") }.buttonStyle(.appSecondary).accessibilityIdentifier("member.viewProfile")
                Button { router.push(.reportContent(circleID: viewModel.circleID, target: .member(member.id))) } label: { Label("Report member", systemImage: "flag") }.buttonStyle(.appOutline)
                if viewModel.canRemove(member) { Button("Remove from Circle", role: .destructive) { confirmRemove = true }.buttonStyle(.appOutline).accessibilityIdentifier("member.remove") }
            }
        }
        .navigationTitle("Member").navigationBarTitleDisplayMode(.inline)
        .confirmationDialog("Remove \(member.name)?", isPresented: $confirmRemove, titleVisibility: .visible) {
            Button("Remove from Circle", role: .destructive) { Task { await viewModel.remove(member); router.path.removeLast() } }
        }
    }
}

/// CIR-009 Invite Members.
struct InviteMembersView: View {
    @Environment(TabRouter.self) private var router
    @State var viewModel: InviteMembersViewModel
    @State private var sent = false

    var body: some View {
        VStack(spacing: 0) {
            LoadStateContent(state: viewModel.state, emptyIcon: "person.badge.plus", emptyTitle: "No one to invite", emptyMessage: "Try a different name.", retry: { Task { await viewModel.load() } }) { people in
                List(people) { p in
                    Button { viewModel.toggle(p) } label: {
                        HStack(spacing: AppSpacing.sm) {
                            AvatarCircle(name: p.name, size: 40)
                            VStack(alignment: .leading) { Text(p.name).foregroundStyle(AppColors.textPrimary); if p.mutuals > 0 { Text("\(p.mutuals) mutual connections").font(AppTypography.caption).foregroundStyle(AppColors.textSecondary) } }
                            Spacer()
                            Image(systemName: viewModel.selected.contains(p.id) ? "checkmark.circle.fill" : "circle").foregroundStyle(AppColors.primary)
                        }.frame(minHeight: 48)
                    }.accessibilityAddTraits(viewModel.selected.contains(p.id) ? .isSelected : []).accessibilityIdentifier("invite.\(p.id)")
                }.listStyle(.plain)
            }
            VStack(spacing: AppSpacing.xs) {
                if let e = viewModel.error { ErrorBanner(error: e) }
                LoadingButton(title: viewModel.selected.isEmpty ? "Select people" : "Send \(viewModel.selected.count) invitation(s)", isLoading: viewModel.isSubmitting) { Task { sent = await viewModel.send() } }
                    .disabled(viewModel.selected.isEmpty).accessibilityIdentifier("invite.send")
            }.padding(AppSpacing.screenPadding).background(.bar)
        }
        .appScreenBackground().navigationTitle("Invite people").navigationBarTitleDisplayMode(.inline)
        .searchable(text: $viewModel.query, prompt: "Search people")
        .onAppear { Task { await viewModel.load() } }
        .alert("Invitations sent", isPresented: $sent) { Button("OK") { router.path.removeLast() } } message: { Text("They'll get a notification to join.") }
    }
}

/// CIR-014 Moderation (reports + log).
struct CircleModerationView: View {
    @State var viewModel: ModerationViewModel
    @State private var tab = 0

    var body: some View {
        Group { if tab == 0 { reports } else { logList } }
        .safeAreaInset(edge: .top, spacing: 0) {
            Picker("Section", selection: $tab) { Text("Reports").tag(0); Text("Activity log").tag(1) }.pickerStyle(.segmented)
                .padding(AppSpacing.screenPadding).background(AppColors.background)
        }
        .appScreenBackground().navigationTitle("Moderation").navigationBarTitleDisplayMode(.inline).onAppear { Task { await viewModel.load() } }
    }

    private var reports: some View {
        LoadStateContent(state: viewModel.reports, emptyIcon: "checkmark.shield", emptyTitle: "All clear", emptyMessage: "No reports to review.", retry: { Task { await viewModel.load() } }) { _ in
            ScrollView {
                LazyVStack(spacing: AppSpacing.md) {
                    if let e = viewModel.error { ErrorBanner(error: e) }
                    Toggle("Show resolved", isOn: $viewModel.showResolved).font(AppTypography.subheadline)
                    if viewModel.visibleReports.isEmpty { EmptyStateView(icon: "checkmark.shield", title: "All clear", message: "No open reports.") }
                    ForEach(viewModel.visibleReports) { r in
                        VStack(alignment: .leading, spacing: AppSpacing.xs) {
                            HStack { Label(r.reason.name, systemImage: "flag.fill").font(AppTypography.subheadline.weight(.semibold)).foregroundStyle(AppColors.error); Spacer()
                                if r.status == .resolved { Text("Resolved").font(AppTypography.caption).foregroundStyle(AppColors.success) } }
                            Text("“\(r.preview)”").font(AppTypography.body).foregroundStyle(AppColors.textPrimary)
                            if !r.details.isEmpty { Text(r.details).font(AppTypography.caption).foregroundStyle(AppColors.textSecondary) }
                            HStack(spacing: 4) { Text("Reported by \(r.reporterName)"); r.createdAt.relativeText }.font(AppTypography.caption).foregroundStyle(AppColors.textSecondary)
                            if r.status == .open {
                                AdaptiveRow { Button("Dismiss") { Task { await viewModel.resolve(r, hide: false) } }.buttonStyle(.appOutline)
                                    if case .member = r.target {} else { Button("Hide content") { Task { await viewModel.resolve(r, hide: true) } }.buttonStyle(.appPrimary) } }.disabled(viewModel.isSubmitting)
                            }
                        }.appCard()
                    }
                }.padding(.horizontal, AppSpacing.screenPadding)
            }
        }
    }

    private var logList: some View {
        LoadStateContent(state: viewModel.log, emptyIcon: "list.bullet.rectangle", emptyTitle: "No moderation actions yet", emptyMessage: "Actions taken by moderators are recorded here.", retry: { Task { await viewModel.load() } }) { entries in
            List(entries) { e in
                VStack(alignment: .leading, spacing: 2) {
                    Text(e.action.name).font(AppTypography.headline).foregroundStyle(AppColors.textPrimary)
                    Text(e.summary).font(AppTypography.subheadline).foregroundStyle(AppColors.textSecondary)
                    HStack(spacing: 4) { Text("by \(e.moderatorName) ·"); e.createdAt.relativeText }.font(AppTypography.caption).foregroundStyle(AppColors.textSecondary)
                }
            }.listStyle(.plain)
        }
    }
}

/// CIR-015 Join Request Management.
struct CircleJoinRequestsView: View {
    @State var viewModel: CircleJoinRequestsViewModel
    var body: some View {
        LoadStateContent(state: viewModel.state, emptyIcon: "person.crop.circle.badge.checkmark", emptyTitle: "No pending requests", emptyMessage: "New join requests will show up here.", retry: { Task { await viewModel.load() } }) { list in
            ScrollView {
                LazyVStack(spacing: AppSpacing.md) {
                    if let e = viewModel.error { ErrorBanner(error: e) }
                    ForEach(list) { r in
                        VStack(alignment: .leading, spacing: AppSpacing.sm) {
                            HStack { AvatarCircle(name: r.name, size: 44)
                                VStack(alignment: .leading) { Text(r.name).font(AppTypography.headline).foregroundStyle(AppColors.textPrimary); r.createdAt.relativeText.font(AppTypography.caption).foregroundStyle(AppColors.textSecondary) } }
                            if !r.message.isEmpty { Text(r.message).font(AppTypography.body).foregroundStyle(AppColors.textSecondary) }
                            AdaptiveRow { Button("Decline") { Task { await viewModel.decide(r, approve: false) } }.buttonStyle(.appOutline)
                                Button("Approve") { Task { await viewModel.decide(r, approve: true) } }.buttonStyle(.appPrimary).accessibilityIdentifier("request.approve.\(r.id)") }.disabled(viewModel.isSubmitting)
                        }.appCard()
                    }
                }.padding(AppSpacing.screenPadding)
            }
        }
        .appScreenBackground().navigationTitle("Join requests").navigationBarTitleDisplayMode(.inline).onAppear { Task { await viewModel.load() } }
    }
}

/// CIR-016 Circle Settings (members: notifications + leave; admins: posting, approval, privacy).
struct CircleSettingsView: View {
    @Environment(TabRouter.self) private var router
    @State var viewModel: CircleSettingsViewModel
    @State private var saved = false

    var body: some View {
        LoadStateContent(state: viewModel.state, emptyIcon: "gearshape", emptyTitle: "Unavailable", emptyMessage: "Settings couldn't be loaded.", retry: { Task { await viewModel.load() } }) { d in
            ScreenScaffold {
                if let e = viewModel.error { ErrorBanner(error: e) }
                ToggleRow(title: "Notifications", subtitle: "New posts and announcements from this Circle.", isOn: Binding(get: { viewModel.settings.notificationsEnabled }, set: { v in Task { await viewModel.setNotifications(v) } }), identifier: "circleSettings.notifications")
                    .padding(AppSpacing.md).background(AppColors.card, in: RoundedRectangle(cornerRadius: AppRadius.lg)).overlay(RoundedRectangle(cornerRadius: AppRadius.lg).stroke(AppColors.border))
                if viewModel.isAdmin {
                    Text("Admin settings").font(AppTypography.headline).foregroundStyle(AppColors.textPrimary)
                    VStack(spacing: AppSpacing.sm) {
                        ToggleRow(title: "Private Circle", subtitle: "Only members can see content.", isOn: $viewModel.settings.isPrivate, identifier: "circleSettings.private")
                        Divider()
                        ToggleRow(title: "Approve new members", subtitle: "Admins review every join request.", isOn: $viewModel.settings.requiresApproval, identifier: "circleSettings.approval")
                        Divider()
                        Picker("Who can post", selection: $viewModel.settings.postingPolicy) { ForEach(PostingPolicy.allCases) { Text($0.name).tag($0) } }.accessibilityIdentifier("circleSettings.policy")
                    }.padding(AppSpacing.md).background(AppColors.card, in: RoundedRectangle(cornerRadius: AppRadius.lg)).overlay(RoundedRectangle(cornerRadius: AppRadius.lg).stroke(AppColors.border))
                    LoadingButton(title: "Save changes", isLoading: viewModel.isSubmitting) { Task { saved = await viewModel.save() } }.disabled(!viewModel.isDirty).accessibilityIdentifier("circleSettings.save")
                    Button { router.push(.editCircle(id: viewModel.circleID)) } label: { Label("Edit Circle details", systemImage: "pencil") }.buttonStyle(.appOutline)
                }
                Button(role: .destructive) { router.push(.leaveCircle(id: viewModel.circleID, name: d.summary.name)) } label: { Label("Leave Circle", systemImage: "rectangle.portrait.and.arrow.right").frame(maxWidth: .infinity, minHeight: AppSpacing.buttonHeight) }
                    .buttonStyle(.appOutline).foregroundStyle(AppColors.error).accessibilityIdentifier("circleSettings.leave")
            }
        }
        .appScreenBackground().navigationTitle("Circle settings").navigationBarTitleDisplayMode(.inline).onAppear { Task { await viewModel.load() } }
        .alert("Settings saved", isPresented: $saved) { Button("OK", role: .cancel) {} }
    }
}

/// CIR-018 Leave Circle.
struct LeaveCircleView: View {
    @Environment(TabRouter.self) private var router
    @State var viewModel: LeaveCircleViewModel
    let name: String

    var body: some View {
        VStack(spacing: AppSpacing.lg) {
            Spacer()
            Image(systemName: "rectangle.portrait.and.arrow.right").font(.system(size: 56)).foregroundStyle(AppColors.error).accessibilityHidden(true)
            Text("Leave \(name)?").font(AppTypography.largeTitle).foregroundStyle(AppColors.textPrimary).multilineTextAlignment(.center)
            Text("You'll lose access to its posts, members and activities. If it's private, you'll need to be invited or approved to rejoin.").font(AppTypography.body).foregroundStyle(AppColors.textSecondary).multilineTextAlignment(.center)
            if let e = viewModel.error { ErrorBanner(error: e) }
            Spacer()
            LoadingButton(title: "Leave Circle", isLoading: viewModel.isSubmitting) { Task { if await viewModel.leave() { router.popToRoot() } } }.accessibilityIdentifier("leave.confirm")
            Button("Stay") { router.path.removeLast() }.buttonStyle(.appOutline)
        }.padding(AppSpacing.screenPadding).appScreenBackground().navigationTitle("Leave").navigationBarTitleDisplayMode(.inline)
    }
}
