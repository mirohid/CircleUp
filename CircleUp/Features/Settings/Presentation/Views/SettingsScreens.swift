import SwiftUI

private struct CardGroup<Content: View>: View {
    var title: LocalizedStringKey? = nil
    @ViewBuilder var content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.xs) {
            if let title { Text(title).font(AppTypography.subheadline.weight(.semibold)).foregroundStyle(AppColors.textSecondary) }
            VStack(spacing: 0) { content }.padding(.horizontal, AppSpacing.md)
                .background(AppColors.card, in: RoundedRectangle(cornerRadius: AppRadius.lg)).overlay(RoundedRectangle(cornerRadius: AppRadius.lg).stroke(AppColors.border))
        }
    }
}

enum AppInfo {
    static var version: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0" }
    static var build: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1" }
}

/// SET-001 Settings.
struct SettingsView: View {
    @Environment(TabRouter.self) private var router
    var body: some View {
        ScreenScaffold {
            CardGroup(title: "Account") {
                SectionLink(title: "Account information", icon: "person.text.rectangle") { router.push(.accountInfo) }; Divider()
                SectionLink(title: "Security", icon: "lock.shield") { router.push(.security) }
            }
            CardGroup(title: "Preferences") {
                SectionLink(title: "Notifications", icon: "bell") { router.push(.notificationPreferences) }; Divider()
                SectionLink(title: "Privacy", icon: "hand.raised") { router.push(.privacySettings) }; Divider()
                SectionLink(title: "Appearance", icon: "circle.lefthalf.filled") { router.push(.appearance) }; Divider()
                SectionLink(title: "Discovery preferences", icon: "slider.horizontal.3") { router.push(.discoveryPreferences) }; Divider()
                SectionLink(title: "Blocked users", icon: "nosign") { router.push(.blockedUsers) }
            }
            CardGroup(title: "Support") {
                SectionLink(title: "Help and support", icon: "questionmark.circle") { router.push(.help) }; Divider()
                SectionLink(title: "About CircleUp", icon: "info.circle") { router.push(.about) }
            }
            Button { router.push(.logout) } label: { Label("Log out", systemImage: "rectangle.portrait.and.arrow.right") }.buttonStyle(.appOutline).accessibilityIdentifier("settings.logout")
            Button("Delete account", role: .destructive) { router.push(.deleteAccount) }.font(AppTypography.subheadline).frame(maxWidth: .infinity).frame(minHeight: 44).accessibilityIdentifier("settings.delete")
            Text("CircleUp \(AppInfo.version) (\(AppInfo.build))").font(AppTypography.caption).foregroundStyle(AppColors.textSecondary).frame(maxWidth: .infinity)
        }
        .navigationTitle("Settings").navigationBarTitleDisplayMode(.inline)
    }
}

/// SET-002 Privacy.
struct PrivacySettingsView: View {
    @State var viewModel: PrivacyViewModel
    var body: some View {
        LoadStateContent(state: viewModel.state, emptyIcon: "hand.raised", emptyTitle: "Unavailable", emptyMessage: "", retry: { Task { await viewModel.load() } }) { _ in
            ScreenScaffold {
                if let e = viewModel.error { ErrorBanner(error: e) }
                CardGroup(title: "Who can…") {
                    audience("See your profile", $viewModel.settings.profileVisibility, id: "privacy.visibility"); Divider()
                    audience("Message you", Binding(get: { viewModel.settings.whoCanMessage }, set: { viewModel.settings.whoCanMessage = $0 }), id: "privacy.message", options: [.everyone, .connections])
                }
                CardGroup(title: "What others see") {
                    ToggleRow(title: "Show my city", isOn: $viewModel.settings.showCity, identifier: "privacy.city").padding(.vertical, AppSpacing.xs); Divider()
                    ToggleRow(title: "Show my activity history", subtitle: "Hosted and attended counts", isOn: $viewModel.settings.showActivityHistory, identifier: "privacy.history").padding(.vertical, AppSpacing.xs); Divider()
                    ToggleRow(title: "Appear in people search", isOn: $viewModel.settings.appearInSearch, identifier: "privacy.search").padding(.vertical, AppSpacing.xs); Divider()
                    ToggleRow(title: "Share my approximate area with hosts", subtitle: "Never your exact location", isOn: $viewModel.settings.shareApproximateArea, identifier: "privacy.area").padding(.vertical, AppSpacing.xs)
                }
                Text("Public discovery only ever uses an approximate area. Exact addresses are shared only with people who have joined an activity.").font(AppTypography.caption).foregroundStyle(AppColors.textSecondary)
            }
            .onChange(of: viewModel.settings) { _, _ in Task { await viewModel.commit() } }
        }
        .appScreenBackground().navigationTitle("Privacy").navigationBarTitleDisplayMode(.inline).task { await viewModel.load() }
    }
    private func audience(_ title: LocalizedStringKey, _ sel: Binding<Audience>, id: String, options: [Audience] = Audience.allCases) -> some View {
        HStack { Text(title).foregroundStyle(AppColors.textPrimary); Spacer()
            Picker(title, selection: sel) { ForEach(options) { Text($0.name).tag($0) } }.pickerStyle(.menu).accessibilityIdentifier(id) }.frame(minHeight: 52)
    }
}

/// SET-003 Appearance.
struct AppearanceView: View {
    @Environment(AppContainer.self) private var container
    var body: some View {
        @Bindable var store = container.appearance
        ScreenScaffold {
            Text("Choose how CircleUp looks. \"System\" follows your iPhone's setting.").font(AppTypography.subheadline).foregroundStyle(AppColors.textSecondary)
            AdaptiveGrid(minimum: 160) {
                ForEach(AppearanceMode.allCases) { m in
                    let on = store.mode == m
                    Button { store.mode = m } label: {
                        VStack(spacing: AppSpacing.sm) {
                            preview(m).frame(height: 84).clipShape(RoundedRectangle(cornerRadius: AppRadius.md))
                            HStack { Image(systemName: on ? "largecircle.fill.circle" : "circle"); Text(name(m)) }.font(AppTypography.subheadline.weight(.semibold))
                                .foregroundStyle(on ? AppColors.primary : AppColors.textPrimary)
                        }.padding(AppSpacing.sm).frame(maxWidth: .infinity)
                            .background(AppColors.card, in: RoundedRectangle(cornerRadius: AppRadius.lg))
                            .overlay(RoundedRectangle(cornerRadius: AppRadius.lg).stroke(on ? AppColors.primary : AppColors.border, lineWidth: on ? 2 : 1))
                    }.buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : []).accessibilityIdentifier("appearance.\(m.rawValue)")
                }
            }
        }
        .navigationTitle("Appearance").navigationBarTitleDisplayMode(.inline)
    }
    private func name(_ m: AppearanceMode) -> LocalizedStringKey { switch m { case .system: "System"; case .light: "Light"; case .dark: "Dark" } }
    @ViewBuilder private func preview(_ m: AppearanceMode) -> some View {
        let light = ZStack { Color(white: 0.98); VStack(spacing: 6) { Capsule().fill(Color(red: 0.46, green: 0.33, blue: 0.85)).frame(height: 10); RoundedRectangle(cornerRadius: 6).fill(.white).frame(height: 28).shadow(radius: 1) }.padding(10) }
        let dark = ZStack { Color(red: 0.08, green: 0.07, blue: 0.11); VStack(spacing: 6) { Capsule().fill(Color(red: 0.65, green: 0.55, blue: 0.98)).frame(height: 10); RoundedRectangle(cornerRadius: 6).fill(Color(red: 0.13, green: 0.12, blue: 0.16)).frame(height: 28) }.padding(10) }
        switch m {
        case .light: light
        case .dark: dark
        case .system: HStack(spacing: 0) { light; dark }
        }
    }
}

/// SET-004 Blocked Users.
struct BlockedUsersView: View {
    @State var viewModel: BlockedUsersViewModel
    var body: some View {
        LoadStateContent(state: viewModel.state, emptyIcon: "nosign", emptyTitle: "No blocked users", emptyMessage: "People you block can't message you or see your profile.", retry: { Task { await viewModel.load() } }) { people in
            List {
                if let e = viewModel.error { ErrorBanner(error: e).listRowBackground(Color.clear) }
                ForEach(people) { p in
                    HStack(spacing: AppSpacing.sm) {
                        AvatarCircle(name: p.name, size: 44)
                        VStack(alignment: .leading) { Text(p.name).font(AppTypography.headline).foregroundStyle(AppColors.textPrimary); Text(p.city).font(AppTypography.caption).foregroundStyle(AppColors.textSecondary) }
                        Spacer(minLength: AppSpacing.xs)
                        Button { Task { await viewModel.unblock(p) } } label: { if viewModel.unblocking.contains(p.id) { ProgressView() } else { Text("Unblock") } }
                            .buttonStyle(.bordered).tint(AppColors.primary).frame(minHeight: 44).accessibilityIdentifier("unblock.\(p.id)")
                    }.frame(minHeight: 56)
                }
            }.listStyle(.plain).scrollContentBackground(.hidden)
        }
        .readableWidth().appScreenBackground().navigationTitle("Blocked users").navigationBarTitleDisplayMode(.inline).task { await viewModel.load() }
    }
}

/// SET-005 Help and Support.
struct HelpView: View {
    @Environment(TabRouter.self) private var router
    @State var viewModel: HelpViewModel
    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: AppSpacing.md) {
                HStack { Image(systemName: AppIcons.search); TextField("Search help", text: $viewModel.query).accessibilityIdentifier("help.search") }
                    .padding(.horizontal, AppSpacing.md).frame(minHeight: AppSpacing.inputHeight).background(AppColors.card, in: RoundedRectangle(cornerRadius: AppRadius.md)).overlay(RoundedRectangle(cornerRadius: AppRadius.md).stroke(AppColors.border))
                switch viewModel.state {
                case .idle, .loading: ForEach(0..<4, id: \.self) { _ in SkeletonBlock(height: 56) }
                case .failed(let e): ErrorBanner(error: e) { Task { await viewModel.load() } }
                case .empty: EmptyStateView(icon: "questionmark.circle", title: "No help articles yet", message: "Contact us and we'll help.")
                case .loaded:
                    if viewModel.visible.isEmpty { EmptyStateView(icon: AppIcons.search, title: "No matches", message: "Try different words, or contact us below.") }
                    ForEach(viewModel.visible) { f in
                        let open = viewModel.expanded.contains(f.id)
                        VStack(alignment: .leading, spacing: AppSpacing.xs) {
                            Button { withAnimation { viewModel.toggle(f.id) } } label: {
                                HStack { Text(f.question).font(AppTypography.headline).foregroundStyle(AppColors.textPrimary).multilineTextAlignment(.leading); Spacer(); Image(systemName: open ? "chevron.up" : "chevron.down").foregroundStyle(AppColors.textSecondary) }.frame(minHeight: 44)
                            }.accessibilityValue(open ? "Expanded" : "Collapsed")
                            if open { Text(f.answer).font(AppTypography.subheadline).foregroundStyle(AppColors.textSecondary) }
                        }.appCard()
                    }
                }
                Button { router.push(.contactSupport) } label: { Label("Contact support", systemImage: "envelope") }.buttonStyle(.appPrimary).accessibilityIdentifier("help.contact")
            }.padding(AppSpacing.screenPadding).readableWidth()
        }
        .appScreenBackground().navigationTitle("Help and support").navigationBarTitleDisplayMode(.inline).task { await viewModel.load() }
    }
}

struct ContactSupportView: View {
    @Environment(TabRouter.self) private var router
    @State var viewModel: ContactSupportViewModel
    var body: some View {
        Group {
            if viewModel.sent {
                VStack(spacing: AppSpacing.lg) {
                    Spacer()
                    Image(systemName: "checkmark.circle.fill").font(.system(size: 64)).foregroundStyle(AppColors.success).accessibilityHidden(true)
                    Text("Message sent").font(AppTypography.largeTitle)
                    Text("Thanks for reaching out. We'll reply to your account email.").font(AppTypography.body).foregroundStyle(AppColors.textSecondary).multilineTextAlignment(.center)
                    Spacer()
                    Button("Done") { router.path.removeLast() }.buttonStyle(.appPrimary).accessibilityIdentifier("support.done")
                }.padding(AppSpacing.screenPadding)
            } else {
                VStack(spacing: 0) {
                    ScreenScaffold {
                        if let e = viewModel.error { ErrorBanner(error: e) }
                        VStack(alignment: .leading, spacing: AppSpacing.xs) {
                            Text("Topic").font(AppTypography.subheadline.weight(.medium))
                            Picker("Topic", selection: $viewModel.topic) {
                                Text("Choose a topic").tag(SupportTopic?.none)
                                ForEach(SupportTopic.allCases) { Text($0.name).tag(SupportTopic?.some($0)) }
                            }.pickerStyle(.menu).frame(maxWidth: .infinity, minHeight: AppSpacing.inputHeight, alignment: .leading).padding(.horizontal, AppSpacing.sm)
                                .background(AppColors.card, in: RoundedRectangle(cornerRadius: AppRadius.md)).overlay(RoundedRectangle(cornerRadius: AppRadius.md).stroke(viewModel.topicError == nil ? AppColors.border : AppColors.error))
                                .accessibilityIdentifier("support.topic")
                            FieldErrorText(message: viewModel.topicError)
                        }
                        FormTextArea(title: "How can we help?", text: $viewModel.message, limit: SupportRules.maxMessage, error: viewModel.messageError, identifier: "support.message")
                        Text("Don't include passwords or payment details.").font(AppTypography.caption).foregroundStyle(AppColors.textSecondary)
                    }
                    VStack { LoadingButton(title: "Send message", isLoading: viewModel.isSubmitting) { Task { await viewModel.send() } }.accessibilityIdentifier("support.send") }
                        .padding(AppSpacing.screenPadding).background(.bar)
                }
            }
        }
        .appScreenBackground().navigationTitle("Contact support").navigationBarTitleDisplayMode(.inline)
    }
}

/// SET-006 About CircleUp.
struct AboutView: View {
    @Environment(AppContainer.self) private var container
    var body: some View {
        ScreenScaffold {
            VStack(spacing: AppSpacing.sm) {
                BrandMark(size: 88)
                Text("CircleUp").font(AppTypography.largeTitle).foregroundStyle(AppColors.textPrimary)
                Text("Version \(AppInfo.version) (\(AppInfo.build))").font(AppTypography.subheadline).foregroundStyle(AppColors.textSecondary)
                Text("Meet people through activities and Circles near you.").font(AppTypography.body).multilineTextAlignment(.center).foregroundStyle(AppColors.textPrimary)
            }.frame(maxWidth: .infinity)
            if container.configuration.termsURL != nil || container.configuration.privacyURL != nil {
                CardGroup(title: "Legal") {
                    if let t = container.configuration.termsURL { Link(destination: t) { linkRow("Terms of Service") } }
                    if container.configuration.termsURL != nil, container.configuration.privacyURL != nil { Divider() }
                    if let p = container.configuration.privacyURL { Link(destination: p) { linkRow("Privacy Policy") } }
                }
            }
            #if DEBUG
            Text("Environment: \(container.configuration.environment.rawValue) · \(container.configuration.hasBackend ? "backend configured" : "mock data")").font(AppTypography.caption).foregroundStyle(AppColors.textSecondary)
            #endif
        }
        .navigationTitle("About").navigationBarTitleDisplayMode(.inline)
    }
    private func linkRow(_ t: LocalizedStringKey) -> some View {
        HStack { Text(t).foregroundStyle(AppColors.textPrimary); Spacer(); Image(systemName: "arrow.up.right").foregroundStyle(AppColors.textSecondary) }.frame(minHeight: 48)
    }
}

/// SET-007 Security.
struct SecurityView: View {
    @Environment(TabRouter.self) private var router
    @State var viewModel: SecurityViewModel
    @State private var confirm = false
    var body: some View {
        ScreenScaffold {
            if let e = viewModel.error { ErrorBanner(error: e) }
            CardGroup { SectionLink(title: "Change password", icon: "key") { router.push(.changePassword) } }
            VStack(alignment: .leading, spacing: AppSpacing.sm) {
                Text("Sign out everywhere").font(AppTypography.headline)
                Text("Ends your session on every device, including this one. Use this if you lost a device or think someone else has access.").font(AppTypography.subheadline).foregroundStyle(AppColors.textSecondary)
                Button { confirm = true } label: { Label("Sign out of all devices", systemImage: "iphone.slash") }.buttonStyle(.appOutline).disabled(viewModel.isSubmitting).accessibilityIdentifier("security.signoutAll")
            }.appCard()
            Text("CircleUp stores your sign-in only in the iOS Keychain. We never ask for your password in chat or email.").font(AppTypography.caption).foregroundStyle(AppColors.textSecondary)
        }
        .navigationTitle("Security").navigationBarTitleDisplayMode(.inline)
        .confirmationDialog("Sign out of all devices?", isPresented: $confirm, titleVisibility: .visible) {
            Button("Sign out everywhere", role: .destructive) { Task { await viewModel.signOutEverywhere() } }
        }
    }
}

struct ChangePasswordView: View {
    @Environment(TabRouter.self) private var router
    @State var viewModel: ChangePasswordViewModel
    var body: some View {
        VStack(spacing: 0) {
            ScreenScaffold {
                if viewModel.changed { Label("Password updated", systemImage: "checkmark.circle.fill").foregroundStyle(AppColors.success).font(AppTypography.headline).accessibilityIdentifier("password.success") }
                if let e = viewModel.error { ErrorBanner(error: e) }
                AppTextField(title: "Current password", text: $viewModel.current, icon: "lock", isSecure: true, error: viewModel.currentError, contentType: .password, identifier: "password.current")
                AppTextField(title: "New password", text: $viewModel.new, icon: "key", isSecure: true, error: viewModel.newError, contentType: .newPassword, identifier: "password.new")
                AppTextField(title: "Confirm new password", text: $viewModel.confirm, icon: "key", isSecure: true, error: viewModel.confirmError, contentType: .newPassword, identifier: "password.confirm")
                Text("At least 8 characters, with a letter and a number.").font(AppTypography.caption).foregroundStyle(AppColors.textSecondary)
            }
            VStack {
                if viewModel.changed { Button("Done") { router.path.removeLast() }.buttonStyle(.appPrimary) }
                else { LoadingButton(title: "Update password", isLoading: viewModel.isSubmitting) { Task { await viewModel.save() } }.accessibilityIdentifier("password.save") }
            }.padding(AppSpacing.screenPadding).background(.bar)
        }
        .appScreenBackground().navigationTitle("Change password").navigationBarTitleDisplayMode(.inline)
    }
}

/// SET-008 Logout.
struct LogoutView: View {
    @Environment(AppContainer.self) private var container
    @Environment(TabRouter.self) private var router
    @State private var isWorking = false
    var body: some View {
        VStack(spacing: AppSpacing.lg) {
            Spacer()
            Image(systemName: "rectangle.portrait.and.arrow.right").font(.system(size: 56)).foregroundStyle(AppColors.primary).accessibilityHidden(true)
            Text("Log out of CircleUp?").font(AppTypography.largeTitle).multilineTextAlignment(.center).foregroundStyle(AppColors.textPrimary)
            Text("You'll need to sign in again. Drafts saved on this device will be removed.").font(AppTypography.body).foregroundStyle(AppColors.textSecondary).multilineTextAlignment(.center)
            Spacer()
            LoadingButton(title: "Log out", isLoading: isWorking, destructive: true) {
                guard !isWorking else { return }
                isWorking = true
                Task { await container.session.signOut() }
            }.accessibilityIdentifier("logout.confirm")
            Button("Cancel") { router.path.removeLast() }.buttonStyle(.appOutline).disabled(isWorking)
        }.padding(AppSpacing.screenPadding).readableWidth().appScreenBackground().navigationTitle("Log out").navigationBarTitleDisplayMode(.inline)
    }
}

/// SET-009 Delete Account.
struct DeleteAccountView: View {
    @State var viewModel: DeleteAccountViewModel
    var body: some View {
        VStack(spacing: 0) {
            ScreenScaffold {
                Label("This can't be undone", systemImage: "exclamationmark.triangle.fill").font(AppTypography.headline).foregroundStyle(AppColors.error)
                VStack(alignment: .leading, spacing: AppSpacing.xs) {
                    Text("Deleting your account permanently removes:").font(AppTypography.subheadline.weight(.semibold))
                    ForEach(["Your profile, interests and photos", "Activities you host (participants are notified)", "Your messages and Circle posts", "Connections, follows and saved items"], id: \.self) { Label($0, systemImage: "minus.circle").font(AppTypography.subheadline).foregroundStyle(AppColors.textSecondary) }
                }.appCard()
                if let e = viewModel.error { ErrorBanner(error: e) }
                AppTextField(title: "Password", text: $viewModel.password, icon: "lock", isSecure: true, contentType: .password, identifier: "delete.password")
                AppTextField(title: "Type \(DeleteAccountViewModel.confirmWord) to confirm", text: $viewModel.confirmation, icon: "trash", identifier: "delete.confirm")
            }
            VStack { LoadingButton(title: "Delete my account", isLoading: viewModel.isSubmitting, destructive: true) { Task { await viewModel.delete() } }.disabled(!viewModel.canDelete).accessibilityIdentifier("delete.submit") }
                .padding(AppSpacing.screenPadding).background(.bar)
        }
        .appScreenBackground().navigationTitle("Delete account").navigationBarTitleDisplayMode(.inline)
    }
}
