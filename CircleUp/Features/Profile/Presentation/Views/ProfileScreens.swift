import SwiftUI

/// PROF-001 My Profile.
struct MyProfileView: View {
    @Environment(AppContainer.self) private var container
    @Environment(TabRouter.self) private var router
    @State var viewModel: MyProfileViewModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AppSpacing.lg) {
                switch viewModel.state {
                case .idle, .loading: SkeletonBlock(height: 96); SkeletonBlock(height: 72); SkeletonBlock(height: 200)
                case .failed(let e): ErrorBanner(error: e) { Task { await viewModel.load() } }
                case .empty: EmptyView()
                case .loaded(let o): header(o); StatsRow(stats: o.stats); menu
                }
            }
            .padding(AppSpacing.screenPadding).readableWidth()
        }
        .appScreenBackground()
        .refreshable { await viewModel.load() }
        .navigationTitle("Profile")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { router.push(.settings) } label: { Image(systemName: "gearshape") }.accessibilityLabel("Settings").accessibilityIdentifier("profile.settings")
            }
        }
        .task { await viewModel.load() }
        #if DEBUG
        .task { debugPush() }
        #endif
    }

    private func header(_ o: ProfileOverview) -> some View {
        VStack(alignment: .leading, spacing: AppSpacing.md) {
            AdaptiveHStack {
                ProfileAvatar(name: o.profile.displayName, data: o.profile.avatarData, size: 80)
                VStack(alignment: .leading, spacing: 2) {
                    Text(o.profile.displayName).font(AppTypography.title).foregroundStyle(AppColors.textPrimary)
                    Text("@\(o.profile.username)").font(AppTypography.subheadline).foregroundStyle(AppColors.textSecondary)
                    if !o.profile.city.isEmpty { Label(o.profile.city, systemImage: AppIcons.location).font(AppTypography.caption).foregroundStyle(AppColors.textSecondary) }
                }
                Spacer(minLength: 0)
            }
            if !o.profile.bio.isEmpty { Text(o.profile.bio).font(AppTypography.body).foregroundStyle(AppColors.textPrimary) }
            AdaptiveRow {
                Button { router.push(.editProfile) } label: { Label("Edit profile", systemImage: "pencil") }.buttonStyle(.appSecondary).accessibilityIdentifier("profile.edit")
                Button { router.push(.profilePreview) } label: { Label("Preview", systemImage: "eye") }.buttonStyle(.appOutline).accessibilityIdentifier("profile.preview")
            }
        }
    }

    private var menu: some View {
        VStack(spacing: 0) {
            link("My activities", "calendar", .myActivities); Divider()
            link("Activity history", "clock.arrow.circlepath", .activityHistory); Divider()
            link("My Circles", AppIcons.circles, .myCircles); Divider()
            link("Saved activities", "heart", .savedActivities); Divider()
            link("My interests", "sparkles", .myInterests); Divider()
            link("Achievements", "rosette", .achievements); Divider()
            link("My connections", "person.2", .myConnections); Divider()
            link("Requests", "person.badge.plus", .connectionRequests); Divider()
            link("Followers", "person.2.wave.2", .followers(id: "me", name: "You")); Divider()
            link("Following", "person.crop.circle.badge.checkmark", .following(id: "me", name: "You")); Divider()
            link("Find people", "magnifyingglass", .peopleDiscovery); Divider()
            link("Suggested friends", "sparkles", .suggestedFriends); Divider()
            link("Account information", "person.text.rectangle", .accountInfo)
        }
        .background(AppColors.card, in: RoundedRectangle(cornerRadius: AppRadius.lg))
        .overlay(RoundedRectangle(cornerRadius: AppRadius.lg).stroke(AppColors.border))
    }

    private func link(_ title: LocalizedStringKey, _ icon: String, _ route: Route) -> some View {
        Button { router.push(route) } label: {
            HStack { Label(title, systemImage: icon).foregroundStyle(AppColors.textPrimary); Spacer(); Image(systemName: "chevron.right").foregroundStyle(AppColors.textSecondary) }
                .padding(AppSpacing.md).frame(minHeight: 48).contentShape(Rectangle())
        }.buttonStyle(.plain)
    }

    #if DEBUG
    private func debugPush() {
        // Dev hook: `-CUPushPeople profile:u2|requests|connections|suggested|discovery|block:u2|report:u2` opens a People screen.
        let a = ProcessInfo.processInfo.arguments
        guard let i = a.firstIndex(of: "-CUPushPeople"), i + 1 < a.count, router.path.isEmpty else { return }
        let parts = a[i + 1].split(separator: ":").map(String.init), id = parts.count > 1 ? parts[1] : ""
        switch parts[0] {
        case "profile": router.push(.user(id: id))
        case "requests": router.push(.connectionRequests)
        case "connections": router.push(.myConnections)
        case "suggested": router.push(.suggestedFriends)
        case "discovery": router.push(.peopleDiscovery)
        case "block": router.push(.blockUser(id: id, name: "Marcus Lee"))
        case "report": router.push(.reportUser(id: id, name: "Marcus Lee"))
        default: break
        }
    }
    #endif
}

/// PROF-002 Edit Profile.
struct EditProfileView: View {
    @Environment(TabRouter.self) private var router
    @State var viewModel: EditProfileViewModel

    var body: some View {
        LoadStateContent(state: viewModel.loadState, emptyIcon: "person", emptyTitle: "Unavailable", emptyMessage: "", retry: { Task { await viewModel.load() } }) { _ in
            VStack(spacing: 0) {
                ScreenScaffold {
                    AvatarPicker(name: viewModel.displayName, data: viewModel.avatarPreview, onPick: viewModel.pick, onRemove: viewModel.removePhoto).frame(maxWidth: .infinity)
                    if let e = viewModel.error { ErrorBanner(error: e) }
                    AppTextField(title: "Display name", text: $viewModel.displayName, icon: "person", error: viewModel.nameError, contentType: .name, identifier: "edit.name")
                    AppTextField(title: "Username", text: Binding(get: { viewModel.username }, set: { viewModel.username = $0; viewModel.usernameChanged() }), icon: "at", error: viewModel.usernameError, identifier: "edit.username")
                    FormTextArea(title: "Bio", text: $viewModel.bio, limit: ProfileRules.maxBio, error: viewModel.bioError, identifier: "edit.bio")
                    AppTextField(title: "City", text: $viewModel.city, icon: AppIcons.location, error: viewModel.cityError, contentType: .addressCity, identifier: "edit.city")
                }
                VStack {
                    LoadingButton(title: "Save changes", isLoading: viewModel.isSubmitting) { Task { if await viewModel.save() { router.path.removeLast() } } }
                        .disabled(!viewModel.canSave).accessibilityIdentifier("edit.save")
                }.padding(AppSpacing.screenPadding).background(.bar)
            }
        }
        .appScreenBackground().navigationTitle("Edit profile").navigationBarTitleDisplayMode(.inline).task { await viewModel.load() }
    }
}

/// PROF-003 Profile Preview — your profile as other people see it.
struct ProfilePreviewView: View {
    @Environment(TabRouter.self) private var router
    @State var viewModel: ProfilePreviewViewModel
    var body: some View {
        LoadStateContent(state: viewModel.state, emptyIcon: "person", emptyTitle: "Unavailable", emptyMessage: "", retry: { Task { await viewModel.load() } }) { v in
            ScreenScaffold {
                Label("This is how others see your profile", systemImage: "eye").font(AppTypography.subheadline).foregroundStyle(AppColors.primary)
                    .padding(AppSpacing.sm).frame(maxWidth: .infinity, alignment: .leading).background(AppColors.primaryLight, in: RoundedRectangle(cornerRadius: AppRadius.md))
                if let note = v.visibilityNote { Label(note, systemImage: "lock").font(AppTypography.caption).foregroundStyle(AppColors.textSecondary) }
                VStack(spacing: AppSpacing.sm) {
                    ProfileAvatar(name: v.profile.displayName, data: v.profile.avatarData, size: 96)
                    Text(v.profile.displayName).font(AppTypography.title).foregroundStyle(AppColors.textPrimary)
                    Text("@\(v.profile.username)").font(AppTypography.subheadline).foregroundStyle(AppColors.textSecondary)
                    if let city = v.shownCity { Label(city, systemImage: AppIcons.location).font(AppTypography.caption).foregroundStyle(AppColors.textSecondary) }
                    if !v.profile.bio.isEmpty { Text(v.profile.bio).font(AppTypography.body).multilineTextAlignment(.center).foregroundStyle(AppColors.textPrimary) }
                }.frame(maxWidth: .infinity)
                if v.showsHistory { StatsRow(stats: v.stats) }
                if !viewModel.interestNames.isEmpty {
                    VStack(alignment: .leading, spacing: AppSpacing.xs) { Text("Interests").font(AppTypography.headline).foregroundStyle(AppColors.textPrimary); InterestChips(names: viewModel.interestNames) }
                }
                Button { router.push(.editProfile) } label: { Label("Edit profile", systemImage: "pencil") }.buttonStyle(.appSecondary)
                Button { router.push(.privacySettings) } label: { Label("Privacy settings", systemImage: "hand.raised") }.buttonStyle(.appOutline)
            }
        }
        .appScreenBackground().navigationTitle("Profile preview").navigationBarTitleDisplayMode(.inline).task { await viewModel.load() }
    }
}

/// PROF-004 My Activities and PROF-005 Activity History share this list.
struct MyActivitiesView: View {
    @Environment(AppContainer.self) private var container
    @State var viewModel: MyActivitiesViewModel
    @Environment(TabRouter.self) private var router

    private var title: LocalizedStringKey { viewModel.mode == .upcoming ? "My activities" : "Activity history" }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: AppSpacing.md) {
                Picker("Show", selection: $viewModel.scope) {
                    Text("All").tag(MyActivitiesViewModel.Scope.all); Text("Hosting").tag(MyActivitiesViewModel.Scope.hosting); Text("Going").tag(MyActivitiesViewModel.Scope.going)
                }.pickerStyle(.segmented)
                switch viewModel.state {
                case .idle, .loading: ForEach(0..<3, id: \.self) { _ in SkeletonBlock(height: 88) }
                case .failed(let e): ErrorBanner(error: e) { Task { await viewModel.load() } }
                case .empty: empty
                case .loaded:
                    if viewModel.visible.isEmpty {
                        EmptyStateView(icon: "line.3.horizontal.decrease.circle", title: "Nothing here", message: "No activities match this view.")
                    } else if viewModel.mode == .history {
                        ForEach(viewModel.groupedByMonth, id: \.month) { g in
                            Text(g.month, format: .dateTime.month(.wide).year()).font(AppTypography.headline).foregroundStyle(AppColors.textSecondary).padding(.top, AppSpacing.xs)
                            ForEach(g.items) { MyActivityRow(item: $0) }
                        }
                    } else {
                        ForEach(viewModel.visible) { MyActivityRow(item: $0) }
                    }
                }
            }.padding(AppSpacing.screenPadding).readableWidth()
        }
        .appScreenBackground().refreshable { await viewModel.load() }
        .navigationTitle(title).navigationBarTitleDisplayMode(.inline).task { await viewModel.load() }
    }

    @ViewBuilder private var empty: some View {
        if viewModel.mode == .upcoming {
            EmptyStateView(icon: "calendar", title: "No upcoming activities", message: "Find something to join or host your own.", actionTitle: "Create an activity") { router.push(.createActivity(FlowRef(container.makeActivityWizard()))) }
        } else {
            EmptyStateView(icon: "clock.arrow.circlepath", title: "No history yet", message: "Activities you've hosted or attended will show up here.")
        }
    }
}

/// PROF-006 My Circles.
struct MyCirclesView: View {
    @Environment(TabRouter.self) private var router
    @State var viewModel: MyCirclesViewModel
    var body: some View {
        LoadStateContent(state: viewModel.state, emptyIcon: AppIcons.circles, emptyTitle: "No Circles yet", emptyMessage: "Join a Circle to see its posts and events here.", retry: { Task { await viewModel.load() } }) { circles in
            ScrollView {
                AdaptiveGrid(minimum: 300) {
                    ForEach(circles) { c in
                        Button { router.push(.circle(id: c.id)) } label: {
                            HStack(spacing: AppSpacing.md) {
                                Image(systemName: c.category.symbol).font(.title2).foregroundStyle(AppColors.primary)
                                    .frame(width: 56, height: 56).background(AppColors.primaryLight, in: RoundedRectangle(cornerRadius: AppRadius.md))
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(c.name).font(AppTypography.headline).foregroundStyle(AppColors.textPrimary).multilineTextAlignment(.leading)
                                    Text("\(c.memberCount) members").font(AppTypography.caption).foregroundStyle(AppColors.textSecondary)
                                }
                                Spacer(minLength: 0)
                            }.appCard()
                        }.buttonStyle(.plain)
                    }
                }.padding(AppSpacing.screenPadding).readableWidth()
            }
        }
        .appScreenBackground().refreshable { await viewModel.load() }
        .navigationTitle("My Circles").navigationBarTitleDisplayMode(.inline).task { await viewModel.load() }
    }
}

/// PROF-007 Saved Activities.
struct SavedActivitiesView: View {
    @State var viewModel: SavedActivitiesViewModel
    var body: some View {
        LoadStateContent(state: viewModel.state, emptyIcon: "heart", emptyTitle: "Nothing saved yet", emptyMessage: "Tap the heart on an activity to keep it here.", retry: { Task { await viewModel.load() } }) { items in
            ScrollView {
                LazyVStack(spacing: AppSpacing.md) {
                    if let e = viewModel.error { ErrorBanner(error: e) }
                    ForEach(items) { a in ActivityCardLink(activity: a) { Task { await viewModel.unsave(a.id) } } }
                }.padding(AppSpacing.screenPadding).readableWidth()
            }
        }
        .appScreenBackground().refreshable { await viewModel.load() }
        .navigationTitle("Saved activities").navigationBarTitleDisplayMode(.inline).task { await viewModel.load() }
    }
}

/// PROF-008 My Interests.
struct MyInterestsView: View {
    @Environment(TabRouter.self) private var router
    @State var viewModel: InterestsViewModel
    var body: some View {
        LoadStateContent(state: viewModel.state, emptyIcon: "sparkles", emptyTitle: "No interests available", emptyMessage: "Try again later.", retry: { Task { await viewModel.load() } }) { interests in
            VStack(spacing: 0) {
                ScreenScaffold {
                    Text("Choose what you enjoy. We use this to recommend activities.").font(AppTypography.subheadline).foregroundStyle(AppColors.textSecondary)
                    if let e = viewModel.error { ErrorBanner(error: e) }
                    AdaptiveGrid(minimum: 140, spacing: AppSpacing.xs) {
                        ForEach(interests) { i in
                            let on = viewModel.selected.contains(i.id)
                            Button { viewModel.toggle(i) } label: {
                                Label(i.name, systemImage: i.symbol).font(AppTypography.subheadline.weight(.medium)).lineLimit(1).minimumScaleFactor(0.85)
                                    .frame(maxWidth: .infinity, minHeight: 48).padding(.horizontal, AppSpacing.xs)
                                    .background(on ? AppColors.primary : AppColors.card, in: RoundedRectangle(cornerRadius: AppRadius.md))
                                    .foregroundStyle(on ? AppColors.onPrimary : AppColors.textPrimary)
                                    .overlay(RoundedRectangle(cornerRadius: AppRadius.md).stroke(on ? .clear : AppColors.border))
                            }.accessibilityAddTraits(on ? .isSelected : []).accessibilityIdentifier("interest.\(i.id)")
                        }
                    }
                    if let h = viewModel.hint { Text(h).font(AppTypography.caption).foregroundStyle(AppColors.textSecondary) }
                }
                VStack {
                    LoadingButton(title: viewModel.saved ? "Saved" : "Save interests", isLoading: viewModel.isSubmitting) { Task { if await viewModel.save() { router.path.removeLast() } } }
                        .disabled(!viewModel.canSave).accessibilityIdentifier("interests.save")
                }.padding(AppSpacing.screenPadding).background(.bar)
            }
        }
        .appScreenBackground().navigationTitle("My interests").navigationBarTitleDisplayMode(.inline).task { await viewModel.load() }
    }
}

/// PROF-009 Achievements.
struct AchievementsView: View {
    @State var viewModel: AchievementsViewModel
    var body: some View {
        LoadStateContent(state: viewModel.state, emptyIcon: "rosette", emptyTitle: "No achievements yet", emptyMessage: "Join activities to start earning them.", retry: { Task { await viewModel.load() } }) { items in
            ScreenScaffold {
                Text("\(viewModel.unlockedCount) of \(items.count) unlocked").font(AppTypography.headline).foregroundStyle(AppColors.textPrimary)
                AdaptiveGrid(minimum: 280) {
                    ForEach(items) { a in
                        HStack(spacing: AppSpacing.md) {
                            Image(systemName: a.isUnlocked ? a.symbol : "lock.fill").font(.title2).foregroundStyle(a.isUnlocked ? AppColors.onPrimary : AppColors.textSecondary)
                                .frame(width: 52, height: 52).background(a.isUnlocked ? AppColors.primary : AppColors.border, in: Circle()).accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(a.title).font(AppTypography.headline).foregroundStyle(AppColors.textPrimary)
                                Text(a.detail).font(AppTypography.caption).foregroundStyle(AppColors.textSecondary)
                                ProgressView(value: a.fraction).tint(a.isUnlocked ? AppColors.success : AppColors.primary)
                                Text(a.isUnlocked ? "Unlocked" : "\(a.progress) of \(a.target)").font(AppTypography.caption).foregroundStyle(a.isUnlocked ? AppColors.success : AppColors.textSecondary)
                            }
                        }.appCard().accessibilityElement(children: .combine)
                    }
                }
            }
        }
        .appScreenBackground().navigationTitle("Achievements").navigationBarTitleDisplayMode(.inline).task { await viewModel.load() }
    }
}

/// PROF-010 Account Information.
struct AccountInfoView: View {
    @Environment(TabRouter.self) private var router
    @State var viewModel: AccountInfoViewModel
    @State private var copied = false
    var body: some View {
        LoadStateContent(state: viewModel.state, emptyIcon: "person", emptyTitle: "Unavailable", emptyMessage: "", retry: { Task { await viewModel.load() } }) { a in
            ScreenScaffold {
                VStack(spacing: 0) {
                    row("Email", a.email, trailing: a.isEmailVerified ? AnyView(Label("Verified", systemImage: "checkmark.seal.fill").font(AppTypography.caption).foregroundStyle(AppColors.success)) : nil); Divider()
                    row("Member since", a.joinedAt.formatted(.dateTime.month(.wide).day().year())); Divider()
                    row("Sign-in method", a.signInMethod); Divider()
                    HStack {
                        VStack(alignment: .leading, spacing: 2) { Text("Account ID").font(AppTypography.caption).foregroundStyle(AppColors.textSecondary); Text(a.userID).font(AppTypography.subheadline.monospaced()).foregroundStyle(AppColors.textPrimary).lineLimit(1).truncationMode(.middle) }
                        Spacer()
                        Button { UIPasteboard.general.string = a.userID; copied = true } label: { Image(systemName: copied ? "checkmark" : "doc.on.doc") }.accessibilityLabel("Copy account ID")
                    }.padding(AppSpacing.md).frame(minHeight: 56)
                }.background(AppColors.card, in: RoundedRectangle(cornerRadius: AppRadius.lg)).overlay(RoundedRectangle(cornerRadius: AppRadius.lg).stroke(AppColors.border))
                Button { router.push(.security) } label: { Label("Security", systemImage: "lock.shield") }.buttonStyle(.appSecondary)
                Text("Your email is used to sign in and for account notices. It isn't shown on your public profile.").font(AppTypography.caption).foregroundStyle(AppColors.textSecondary)
            }
        }
        .appScreenBackground().navigationTitle("Account").navigationBarTitleDisplayMode(.inline).task { await viewModel.load() }
    }
    private func row(_ k: LocalizedStringKey, _ v: String, trailing: AnyView? = nil) -> some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 2) { Text(k).font(AppTypography.caption).foregroundStyle(AppColors.textSecondary); Text(v).font(AppTypography.body).foregroundStyle(AppColors.textPrimary) }
            Spacer(); if let trailing { trailing }
        }.padding(AppSpacing.md).frame(minHeight: 56).accessibilityElement(children: .combine)
    }
}
