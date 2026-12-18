import SwiftUI

private extension ChatNotificationSetting {
    var label: String {
        switch self {
        case .all: String(localized: "On")
        case .mutedForever: String(localized: "Muted")
        case .mutedUntil(let d): d > Date() ? String(localized: "Muted until \(d.formatted(.dateTime.hour().minute()))") : String(localized: "On")
        }
    }
}

/// CHAT-004 Message Requests.
struct MessageRequestsView: View {
    @Environment(TabRouter.self) private var router
    @State var viewModel: MessageRequestsViewModel
    @State private var blocking: Conversation?
    var body: some View {
        LoadStateContent(state: viewModel.state, emptyIcon: "envelope.open", emptyTitle: "No message requests", emptyMessage: "Messages from people you're not connected with show up here first.", retry: { Task { await viewModel.load() } }) { list in
            ScrollView {
                LazyVStack(spacing: AppSpacing.md) {
                    Text("They won't know you've seen their message until you accept.").font(AppTypography.caption).foregroundStyle(AppColors.textSecondary).frame(maxWidth: .infinity, alignment: .leading)
                    if let e = viewModel.error { ErrorBanner(error: e) }
                    ForEach(list) { c in
                        VStack(alignment: .leading, spacing: AppSpacing.sm) {
                            Button { if let p = c.peerID { router.push(.user(id: p)) } } label: {
                                HStack { AvatarCircle(name: c.title, size: 48)
                                    VStack(alignment: .leading) { Text(c.title).font(AppTypography.headline).foregroundStyle(AppColors.textPrimary); c.lastMessageAt.relativeText.font(AppTypography.caption).foregroundStyle(AppColors.textSecondary) }; Spacer() }
                            }.buttonStyle(.plain)
                            Text(c.lastMessage).font(AppTypography.body).foregroundStyle(AppColors.textSecondary)
                            AdaptiveRow {
                                Button("Decline") { Task { _ = await viewModel.respond(c, accept: false) } }.buttonStyle(.appOutline)
                                Button("Accept") { Task { if await viewModel.respond(c, accept: true) { router.path.removeLast(); router.push(.conversation(id: c.id)) } } }.buttonStyle(.appPrimary).accessibilityIdentifier("request.accept.\(c.id)")
                            }.disabled(viewModel.isSubmitting)
                            Button("Block", role: .destructive) { blocking = c }.font(AppTypography.subheadline)
                        }.appCard()
                    }
                }.padding(AppSpacing.screenPadding)
            }
        }
        .appScreenBackground().navigationTitle("Message requests").navigationBarTitleDisplayMode(.inline).onAppear { Task { await viewModel.load() } }
        .confirmationDialog("Block \(blocking?.title ?? "")?", isPresented: Binding(get: { blocking != nil }, set: { if !$0 { blocking = nil } }), titleVisibility: .visible) {
            Button("Block", role: .destructive) { if let c = blocking { Task { _ = await viewModel.respond(c, accept: false, block: true) } } }
        } message: { Text("They won't be able to message you or find your profile.") }
    }
}

/// CHAT-005 Conversation Details.
struct ConversationDetailsView: View {
    @Environment(TabRouter.self) private var router
    @State var viewModel: ConversationDetailsViewModel

    var body: some View {
        LoadStateContent(state: viewModel.state, emptyIcon: "bubble.left", emptyTitle: "Unavailable", emptyMessage: "This conversation couldn't be loaded.", retry: { Task { await viewModel.load() } }) { d in
            ScreenScaffold {
                header(d)
                if let e = viewModel.error { ErrorBanner(error: e) }
                VStack(spacing: 0) {
                    SectionLink(title: "Shared media", subtitle: "\(viewModel.mediaCount) photos", icon: "photo.on.rectangle") { router.push(.sharedMedia(id: viewModel.conversationID)) }; Divider()
                    SectionLink(title: "Search messages", icon: "magnifyingglass") { router.push(.chatSearch) }; Divider()
                    if d.conversation.isGroup {
                        SectionLink(title: "Members", subtitle: "\(d.members.count) people", icon: "person.2") { router.push(.groupMembers(id: viewModel.conversationID)) }; Divider()
                        SectionLink(title: "Notifications", subtitle: LocalizedStringKey(d.conversation.notifications.label), icon: "bell") { router.push(.groupNotifications(id: viewModel.conversationID)) }
                    } else {
                        Button { Task { _ = await viewModel.setNotifications(d.conversation.notifications.isMuted() ? .all : .mutedForever) } } label: {
                            HStack { Label(d.conversation.notifications.isMuted() ? "Unmute" : "Mute notifications", systemImage: d.conversation.notifications.isMuted() ? "bell" : "bell.slash").foregroundStyle(AppColors.textPrimary); Spacer() }.frame(minHeight: 48)
                        }
                    }
                }.padding(.horizontal, AppSpacing.md).background(AppColors.card, in: RoundedRectangle(cornerRadius: AppRadius.lg)).overlay(RoundedRectangle(cornerRadius: AppRadius.lg).stroke(AppColors.border))
                if d.conversation.isGroup {
                    if d.amAdmin {
                        Button { router.push(.addGroupMembers(id: viewModel.conversationID)) } label: { Label("Add people", systemImage: "person.badge.plus") }.buttonStyle(.appSecondary)
                    }
                    Button(role: .destructive) { router.push(.leaveGroup(id: viewModel.conversationID, name: d.conversation.title)) } label: { Label("Leave group", systemImage: "rectangle.portrait.and.arrow.right").frame(maxWidth: .infinity, minHeight: AppSpacing.buttonHeight) }
                        .buttonStyle(.appOutline).foregroundStyle(AppColors.error).accessibilityIdentifier("chat.leave")
                } else if let peer = d.conversation.peerID {
                    Button { router.push(.user(id: peer)) } label: { Label("View profile", systemImage: "person.crop.circle") }.buttonStyle(.appSecondary)
                    Button { router.push(.reportUser(id: peer, name: d.conversation.title)) } label: { Label("Report", systemImage: "flag") }.buttonStyle(.appOutline)
                    Button(role: .destructive) { router.push(.blockUser(id: peer, name: d.conversation.title)) } label: { Label("Block", systemImage: "hand.raised").frame(maxWidth: .infinity, minHeight: AppSpacing.buttonHeight) }.buttonStyle(.appOutline).foregroundStyle(AppColors.error)
                }
            }
        }
        .appScreenBackground().navigationTitle("Details").navigationBarTitleDisplayMode(.inline).onAppear { Task { await viewModel.load() } }
    }

    @ViewBuilder private func header(_ d: ConversationDetail) -> some View {
        VStack(spacing: AppSpacing.sm) {
            if d.conversation.isGroup { Image(systemName: "person.3.fill").font(.largeTitle).foregroundStyle(AppColors.primary).frame(width: 88, height: 88).background(AppColors.primaryLight, in: Circle()) }
            else { AvatarCircle(name: d.conversation.title, size: 88) }
            if d.conversation.isGroup && d.amAdmin {
                HStack {
                    TextField("Group name", text: $viewModel.newName).font(AppTypography.title).multilineTextAlignment(.center).submitLabel(.done).onSubmit { Task { await viewModel.rename() } }.accessibilityIdentifier("chat.rename")
                    if viewModel.newName.trimmingCharacters(in: .whitespacesAndNewlines) != d.conversation.title, viewModel.nameError == nil { Button("Save") { Task { await viewModel.rename() } } }
                }
                FieldErrorText(message: viewModel.nameError)
            } else { Text(d.conversation.title).font(AppTypography.title).foregroundStyle(AppColors.textPrimary) }
            if d.conversation.isGroup { Text("Created \(d.createdAt.formatted(.dateTime.month().day().year()))").font(AppTypography.caption).foregroundStyle(AppColors.textSecondary) }
        }.frame(maxWidth: .infinity)
    }
}

/// CHAT-006 Group Members.
struct GroupMembersView: View {
    @Environment(TabRouter.self) private var router
    @State var viewModel: ConversationDetailsViewModel
    @State private var removing: ChatMember?
    var body: some View {
        LoadStateContent(state: viewModel.state, emptyIcon: "person.2", emptyTitle: "No members", emptyMessage: "", retry: { Task { await viewModel.load() } }) { d in
            List {
                if let e = viewModel.error { ErrorBanner(error: e).listRowBackground(Color.clear) }
                ForEach(d.members.sorted { ($0.isAdmin ? 1 : 0, $1.name) > ($1.isAdmin ? 1 : 0, $0.name) }) { m in
                    Button { if !m.isMe { router.push(.user(id: m.id)) } } label: {
                        HStack(spacing: AppSpacing.sm) { AvatarCircle(name: m.name, size: 44)
                            Text(m.isMe ? "\(m.name) (you)" : m.name).foregroundStyle(AppColors.textPrimary); Spacer()
                            if m.isAdmin { Text("Admin").font(AppTypography.caption.weight(.semibold)).foregroundStyle(AppColors.primary).padding(.horizontal, 8).padding(.vertical, 2).background(AppColors.primaryLight, in: Capsule()) } }.frame(minHeight: 48)
                    }
                    .swipeActions { if d.amAdmin && !m.isMe { Button("Remove", role: .destructive) { removing = m } } }
                }
            }.listStyle(.plain)
        }
        .appScreenBackground().navigationTitle("Members").navigationBarTitleDisplayMode(.inline).onAppear { Task { await viewModel.load() } }
        .confirmationDialog("Remove \(removing?.name ?? "")?", isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }), titleVisibility: .visible) {
            Button("Remove from group", role: .destructive) { if let m = removing { Task { await viewModel.removeMember(m) } } }
        }
    }
}

/// Shared contact list with selection (new group, add members) or tap-to-open (new conversation).
struct ContactList: View {
    @Bindable var picker: ContactPickerViewModel
    var multiSelect: Bool
    var onTap: ((PersonSummary) -> Void)? = nil
    var body: some View {
        LoadStateContent(state: picker.state, emptyIcon: "person.2", emptyTitle: "No contacts", emptyMessage: "Connect with people to message them or add them to groups.", retry: { Task { await picker.load() } }) { people in
            List(people) { p in
                Button { if multiSelect { picker.toggle(p) } else { onTap?(p) } } label: {
                    HStack(spacing: AppSpacing.sm) {
                        AvatarCircle(name: p.name, size: 44)
                        VStack(alignment: .leading) { Text(p.name).foregroundStyle(AppColors.textPrimary); Text(p.city).font(AppTypography.caption).foregroundStyle(AppColors.textSecondary) }
                        Spacer()
                        if multiSelect { Image(systemName: picker.selected.contains(p.id) ? "checkmark.circle.fill" : "circle").foregroundStyle(AppColors.primary) }
                    }.frame(minHeight: 48)
                }.accessibilityAddTraits(picker.selected.contains(p.id) ? .isSelected : []).accessibilityIdentifier("contact.\(p.id)")
                .listRowBackground(AppColors.background)
            }.listStyle(.plain).scrollContentBackground(.hidden)
        }
        .searchable(text: $picker.query, prompt: "Search contacts")
        .onAppear { Task { await picker.load() } }
    }
}

/// CHAT-007 New Conversation.
struct NewConversationView: View {
    @Environment(TabRouter.self) private var router
    @State var viewModel: ContactPickerViewModel
    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 0) {
                SectionLink(title: "New group", icon: "person.3") { router.push(.createGroup) }
                Divider(); SectionLink(title: "Find someone new", subtitle: "They'll get a message request", icon: "magnifyingglass") { router.push(.peopleDiscovery) }
            }.padding(.horizontal, AppSpacing.screenPadding)
            if let e = viewModel.error { ErrorBanner(error: e).padding(.horizontal, AppSpacing.screenPadding) }
            ContactList(picker: viewModel, multiSelect: false) { p in
                Task { if let id = await viewModel.openDirect(p) { router.path.removeLast(); router.push(.conversation(id: id)) } }
            }
        }
        .appScreenBackground().navigationTitle("New message").navigationBarTitleDisplayMode(.inline)
    }
}

/// CHAT-012 Group Creation.
struct GroupCreationView: View {
    @Environment(TabRouter.self) private var router
    @State var viewModel: GroupCreationViewModel
    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: AppSpacing.xs) {
                AppTextField(title: "Group name", text: $viewModel.name, icon: "person.3", error: viewModel.nameError, identifier: "group.name")
                Text("Choose at least 2 people (\(viewModel.picker.selected.count) selected)").font(AppTypography.caption).foregroundStyle(AppColors.textSecondary)
                if let e = viewModel.error { ErrorBanner(error: e) }
            }.padding(AppSpacing.screenPadding)
            ContactList(picker: viewModel.picker, multiSelect: true)
            LoadingButton(title: "Create group", isLoading: viewModel.isSubmitting) {
                Task { if let id = await viewModel.create() { router.path.removeLast(); router.push(.conversation(id: id)) } }
            }.disabled(!viewModel.canCreate).padding(AppSpacing.screenPadding).background(.bar).accessibilityIdentifier("group.create")
        }
        .appScreenBackground().navigationTitle("New group").navigationBarTitleDisplayMode(.inline)
    }
}

/// CHAT-013 Add Members.
struct AddMembersView: View {
    @Environment(TabRouter.self) private var router
    @State var viewModel: AddMembersViewModel
    var body: some View {
        VStack(spacing: 0) {
            if let e = viewModel.error { ErrorBanner(error: e).padding(AppSpacing.screenPadding) }
            ContactList(picker: viewModel.picker, multiSelect: true)
            LoadingButton(title: viewModel.picker.selected.isEmpty ? "Select people" : "Add \(viewModel.picker.selected.count) people", isLoading: viewModel.isSubmitting) {
                Task { if await viewModel.add() { router.path.removeLast() } }
            }.disabled(viewModel.picker.selected.isEmpty).padding(AppSpacing.screenPadding).background(.bar).accessibilityIdentifier("addMembers.add")
        }
        .appScreenBackground().navigationTitle("Add people").navigationBarTitleDisplayMode(.inline)
    }
}

/// CHAT-008 Chat Search.
struct ChatSearchView: View {
    @Environment(TabRouter.self) private var router
    @State var viewModel: ChatSearchViewModel
    var body: some View {
        Group {
            if case .idle = viewModel.state { EmptyStateView(icon: AppIcons.search, title: "Search messages", message: "Type at least 2 characters to search your conversations.") }
            else { LoadStateContent(state: viewModel.state, emptyIcon: AppIcons.search, emptyTitle: "No matches", emptyMessage: "Try different words.", retry: { Task { await viewModel.run() } }) { hits in
                List(hits) { h in
                    Button { router.push(.conversation(id: h.message.conversationID)) } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            HStack { Text(h.conversationTitle).font(AppTypography.headline).foregroundStyle(AppColors.textPrimary); Spacer(); h.message.sentAt.relativeText.font(AppTypography.caption).foregroundStyle(AppColors.textSecondary) }
                            Text("\(h.message.senderID == "me" ? "You" : h.message.senderName): \(h.message.text)").font(AppTypography.subheadline).foregroundStyle(AppColors.textSecondary).lineLimit(2)
                        }.frame(minHeight: 48)
                    }
                }.listStyle(.plain)
            } }
        }
        .appScreenBackground().navigationTitle("Search").navigationBarTitleDisplayMode(.inline)
        .searchable(text: $viewModel.query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search messages")
    }
}

/// CHAT-009 Shared Media.
struct SharedMediaView: View {
    @Environment(TabRouter.self) private var router
    @State var viewModel: SharedMediaViewModel
    var body: some View {
        LoadStateContent(state: viewModel.state, emptyIcon: "photo.on.rectangle", emptyTitle: "No shared media", emptyMessage: "Photos sent in this chat appear here.", retry: { Task { await viewModel.load() } }) { items in
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 100), spacing: 4)], spacing: 4) {
                    ForEach(items) { m in
                        if let a = m.attachment {
                            Button { router.push(.mediaViewer(conversationID: viewModel.conversationID, messageID: m.id)) } label: {
                                ChatImageView(attachment: a).frame(minHeight: 100).aspectRatio(1, contentMode: .fill).background(AppColors.primaryLight).clipped()
                            }.buttonStyle(.plain).accessibilityLabel("Photo from \(m.senderName)")
                        }
                    }
                }.padding(4)
            }
        }
        .appScreenBackground().navigationTitle("Shared media").navigationBarTitleDisplayMode(.inline).onAppear { Task { await viewModel.load() } }
    }
}

/// CHAT-010 Media Viewer.
struct MediaViewerView: View {
    @State var viewModel: SharedMediaViewModel
    let startID: String
    @State private var selection = ""
    var body: some View {
        LoadStateContent(state: viewModel.state, emptyIcon: "photo", emptyTitle: "Photo unavailable", emptyMessage: "It may have been deleted.", retry: { Task { await viewModel.load() } }) { items in
            TabView(selection: $selection) {
                ForEach(items) { m in
                    VStack(spacing: AppSpacing.sm) {
                        if let a = m.attachment { ChatImageView(attachment: a).scaledToFit().frame(maxWidth: .infinity, maxHeight: .infinity).accessibilityLabel("Photo from \(m.senderName)") }
                        VStack { Text(m.senderName).font(AppTypography.headline); Text(m.sentAt, format: .dateTime.month().day().hour().minute()).font(AppTypography.caption).foregroundStyle(AppColors.textSecondary)
                            if !m.text.isEmpty { Text(m.text).font(AppTypography.subheadline) } }.padding()
                    }.tag(m.id)
                }
            }.tabViewStyle(.page(indexDisplayMode: .automatic))
            .onAppear { selection = items.contains { $0.id == startID } ? startID : (items.first?.id ?? "") }
        }
        .appScreenBackground().navigationTitle("Photo").navigationBarTitleDisplayMode(.inline).onAppear { Task { await viewModel.load() } }
    }
}

/// CHAT-011 Message Details.
struct MessageDetailsView: View {
    @State var viewModel: MessageDetailsViewModel
    var body: some View {
        LoadStateContent(state: viewModel.state, emptyIcon: "info.circle", emptyTitle: "Unavailable", emptyMessage: "", retry: { Task { await viewModel.load() } }) { value in
            let m = value.message
            ScreenScaffold {
                if m.isDeleted { Label("This message was deleted", systemImage: "trash").foregroundStyle(AppColors.textSecondary) }
                else { Text(m.text.isEmpty ? String(localized: "Photo") : m.text).font(AppTypography.body).foregroundStyle(AppColors.textPrimary).appCard() }
                VStack(alignment: .leading, spacing: AppSpacing.sm) {
                    row("From", m.senderID == "me" ? String(localized: "You") : m.senderName)
                    row("Sent", m.sentAt.formatted(.dateTime.weekday().month().day().year().hour().minute()))
                    if m.senderID == "me" {
                        row("Status", { switch m.state { case .read: String(localized: "Read"); case .sent: String(localized: "Sent"); case .sending: String(localized: "Sending"); case .failed: String(localized: "Not sent") } }())
                        if value.isGroup { row("Read by", m.readBy.isEmpty ? String(localized: "No one yet") : m.readBy.joined(separator: ", ")) }
                    }
                }.appCard()
            }
        }
        .appScreenBackground().navigationTitle("Message details").navigationBarTitleDisplayMode(.inline).onAppear { Task { await viewModel.load() } }
    }
    private func row(_ k: LocalizedStringKey, _ v: String) -> some View {
        HStack(alignment: .top) { Text(k).font(AppTypography.subheadline).foregroundStyle(AppColors.textSecondary).frame(width: 80, alignment: .leading); Text(v).font(AppTypography.subheadline).foregroundStyle(AppColors.textPrimary); Spacer() }
    }
}

/// CHAT-014 Group Notification Settings.
struct GroupNotificationSettingsView: View {
    @Environment(TabRouter.self) private var router
    @State var viewModel: ConversationDetailsViewModel
    var body: some View {
        LoadStateContent(state: viewModel.state, emptyIcon: "bell", emptyTitle: "Unavailable", emptyMessage: "", retry: { Task { await viewModel.load() } }) { d in
            ScreenScaffold {
                Text("Notifications for \(d.conversation.title)").font(AppTypography.headline).foregroundStyle(AppColors.textPrimary)
                if let e = viewModel.error { ErrorBanner(error: e) }
                VStack(spacing: 0) {
                    option("All messages", selected: !d.conversation.notifications.isMuted(), id: "all") { .all }; Divider()
                    option("Mute for 8 hours", selected: { if case .mutedUntil = d.conversation.notifications { d.conversation.notifications.isMuted() } else { false } }(), id: "8h") { .mutedUntil(Date().addingTimeInterval(8 * 3600)) }; Divider()
                    option("Mute until I turn it back on", selected: d.conversation.notifications == .mutedForever, id: "forever") { .mutedForever }
                }.background(AppColors.card, in: RoundedRectangle(cornerRadius: AppRadius.lg)).overlay(RoundedRectangle(cornerRadius: AppRadius.lg).stroke(AppColors.border))
                Text("Muted chats still receive messages; you just won't be notified.").font(AppTypography.caption).foregroundStyle(AppColors.textSecondary)
            }
        }
        .appScreenBackground().navigationTitle("Notifications").navigationBarTitleDisplayMode(.inline).onAppear { Task { await viewModel.load() } }
    }
    private func option(_ title: LocalizedStringKey, selected: Bool, id: String, setting: @escaping () -> ChatNotificationSetting) -> some View {
        Button { Task { _ = await viewModel.setNotifications(setting()) } } label: {
            HStack { Text(title).foregroundStyle(AppColors.textPrimary); Spacer(); Image(systemName: selected ? "largecircle.fill.circle" : "circle").foregroundStyle(AppColors.primary) }.padding(AppSpacing.md).frame(minHeight: 48)
        }.disabled(viewModel.isSubmitting).accessibilityAddTraits(selected ? .isSelected : []).accessibilityIdentifier("groupNotif.\(id)")
    }
}

/// CHAT-015 Leave Group.
struct LeaveGroupView: View {
    @Environment(TabRouter.self) private var router
    @State var viewModel: ConversationDetailsViewModel
    let name: String
    var body: some View {
        VStack(spacing: AppSpacing.lg) {
            Spacer()
            Image(systemName: "rectangle.portrait.and.arrow.right").font(.system(size: 56)).foregroundStyle(AppColors.error).accessibilityHidden(true)
            Text("Leave \(name)?").font(AppTypography.largeTitle).foregroundStyle(AppColors.textPrimary).multilineTextAlignment(.center)
            Text("You'll stop receiving messages and won't see the history. Someone will need to add you back to rejoin.").font(AppTypography.body).foregroundStyle(AppColors.textSecondary).multilineTextAlignment(.center)
            if let e = viewModel.error { ErrorBanner(error: e) }
            Spacer()
            LoadingButton(title: "Leave group", isLoading: viewModel.isSubmitting) { Task { if await viewModel.leave() { router.popToRoot() } } }.accessibilityIdentifier("leaveGroup.confirm")
            Button("Stay") { router.path.removeLast() }.buttonStyle(.appOutline)
        }.padding(AppSpacing.screenPadding).appScreenBackground().navigationTitle("Leave group").navigationBarTitleDisplayMode(.inline)
    }
}

/// Loads the conversation first so the picker can exclude people already in the group.
struct AddMembersRoute: View {
    @Environment(AppContainer.self) private var container
    let conversationID: String
    @State private var detail: LoadState<ConversationDetail> = .idle
    var body: some View {
        LoadStateContent(state: detail, emptyIcon: "person.2", emptyTitle: "Unavailable", emptyMessage: "", retry: { Task { await load() } }) { d in
            if d.amAdmin { AddMembersView(viewModel: AddMembersViewModel(detail: d, chat: container.chat)) }
            else { EmptyStateView(icon: "lock", title: "Admins only", message: "Only group admins can add people.") }
        }
        .appScreenBackground().task { await load() }
    }
    private func load() async {
        detail = .loading
        do { detail = .loaded(try await container.chat.detail(id: conversationID)) } catch { detail = .failed(AppError.from(error)) }
    }
}
