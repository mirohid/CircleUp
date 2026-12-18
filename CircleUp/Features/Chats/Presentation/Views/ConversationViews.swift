import SwiftUI
import PhotosUI

struct ChatImageView: View {
    let attachment: ChatAttachment
    var body: some View {
        if let data = attachment.preview, let img = UIImage(data: data) { Image(uiImage: img).resizable().scaledToFill() }
        else { AsyncImage(url: attachment.remoteURL) { phase in
            switch phase { case .success(let i): i.resizable().scaledToFill(); case .failure: Image(systemName: "photo.badge.exclamationmark").foregroundStyle(AppColors.textSecondary); default: ProgressView() }
        } }
    }
}

struct MessageBubble: View {
    let message: ChatMessage
    let isMe: Bool
    let showSender: Bool
    var onOpenImage: () -> Void = {}
    var onRetry: () -> Void = {}

    var body: some View {
        if message.isSystem {
            Text(message.text).font(AppTypography.caption).foregroundStyle(AppColors.textSecondary).frame(maxWidth: .infinity).padding(.vertical, 4)
        } else {
            HStack {
                if isMe { Spacer(minLength: 48) }
                VStack(alignment: isMe ? .trailing : .leading, spacing: 2) {
                    if showSender && !isMe { Text(message.senderName).font(AppTypography.caption.weight(.semibold)).foregroundStyle(AppColors.primary) }
                    bubble
                    footer
                }
                if !isMe { Spacer(minLength: 48) }
            }
        }
    }

    @ViewBuilder private var bubble: some View {
        if message.isDeleted {
            Text("This message was deleted").italic().font(AppTypography.subheadline).foregroundStyle(AppColors.textSecondary)
                .padding(.horizontal, 12).padding(.vertical, 8).overlay(RoundedRectangle(cornerRadius: 16).stroke(AppColors.border))
        } else {
            VStack(alignment: .leading, spacing: 6) {
                if let a = message.attachment {
                    Button(action: onOpenImage) { ChatImageView(attachment: a).frame(width: 200, height: 200).background(AppColors.primaryLight).clipShape(RoundedRectangle(cornerRadius: 12)) }
                        .buttonStyle(.plain).accessibilityLabel("Photo")
                }
                if !message.text.isEmpty { Text(message.text).font(AppTypography.body) }
            }
            .foregroundStyle(isMe ? AppColors.onPrimary : AppColors.textPrimary)
            .padding(.horizontal, 12).padding(.vertical, 8)
            .background(isMe ? AppColors.primary : AppColors.card, in: RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(isMe ? Color.clear : AppColors.border))
            .opacity(message.state == .sending ? 0.6 : 1)
        }
    }

    @ViewBuilder private var footer: some View {
        HStack(spacing: 4) {
            Text(message.sentAt, format: .dateTime.hour().minute()).font(.caption2).foregroundStyle(AppColors.textSecondary)
            if isMe {
                switch message.state {
                case .sending: Text("Sending…").font(.caption2).foregroundStyle(AppColors.textSecondary)
                case .failed: Button(action: onRetry) { Label("Not sent. Tap to retry", systemImage: "exclamationmark.circle.fill").font(.caption2).foregroundStyle(AppColors.error) }
                case .read: Image(systemName: "checkmark.circle.fill").font(.caption2).foregroundStyle(AppColors.primary).accessibilityLabel("Read")
                case .sent: Image(systemName: "checkmark").font(.caption2).foregroundStyle(AppColors.textSecondary).accessibilityLabel("Sent")
                }
            }
        }
    }
}

/// CHAT-002 Direct Conversation and CHAT-003 Group Conversation (one screen; groups add sender names and the members entry point).
struct ConversationView: View {
    @Environment(TabRouter.self) private var router
    @State var viewModel: ConversationViewModel
    @State private var photo: PhotosPickerItem?
    @FocusState private var focused: Bool

    var body: some View {
        Group {
            switch viewModel.state {
            case .idle, .loading: VStack(spacing: AppSpacing.md) { ForEach(0..<5, id: \.self) { _ in SkeletonBlock(height: 44) } }.padding(AppSpacing.screenPadding).frame(maxHeight: .infinity, alignment: .top)
            case .failed(let e): ErrorBanner(error: e) { Task { await viewModel.load() } }.padding().frame(maxHeight: .infinity, alignment: .top)
            case .empty, .loaded: thread
            }
        }
        .appScreenBackground()
        .navigationTitle(viewModel.detail?.conversation.title ?? "").navigationBarTitleDisplayMode(.inline)
        .toolbar { if viewModel.detail != nil { Button { router.push(.chatDetails(id: viewModel.conversationID)) } label: { Image(systemName: "info.circle") }.accessibilityLabel("Conversation details").accessibilityIdentifier("chat.info") } }
        .task { await viewModel.load(); await viewModel.observe() }
        .onChange(of: photo) { _, item in
            guard let item else { return }
            Task { viewModel.setImage(try? await item.loadTransferable(type: Data.self)); photo = nil }
        }
    }

    private var thread: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: AppSpacing.xs) {
                    if viewModel.hasMore {
                        Button { Task { await viewModel.loadEarlier() } } label: { if viewModel.isLoadingEarlier { ProgressView() } else { Text("Load earlier messages") } }
                            .font(AppTypography.subheadline).frame(minHeight: 44).accessibilityIdentifier("chat.loadEarlier")
                    }
                    if viewModel.messages.isEmpty { EmptyStateView(icon: "bubble.left.and.bubble.right", title: "Say hello", message: "Send the first message.").padding(.top, 60) }
                    ForEach(Array(viewModel.messages.enumerated()), id: \.element.id) { i, m in
                        if i == 0 || !Calendar.current.isDate(m.sentAt, inSameDayAs: viewModel.messages[i - 1].sentAt) {
                            Text(m.sentAt, format: .dateTime.weekday(.wide).month().day()).font(AppTypography.caption).foregroundStyle(AppColors.textSecondary).padding(.vertical, 6)
                        }
                        MessageBubble(message: m, isMe: m.senderID == viewModel.meID, showSender: viewModel.isGroup,
                                      onOpenImage: { router.push(.mediaViewer(conversationID: viewModel.conversationID, messageID: m.id)) },
                                      onRetry: { Task { await viewModel.retry(m) } })
                            .id(m.id)
                            .contextMenu { menu(m) }
                            .accessibilityElement(children: .combine)
                    }
                }.padding(.horizontal, AppSpacing.screenPadding).padding(.vertical, AppSpacing.sm)
            }
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: viewModel.messages.last?.id) { _, id in if let id { withAnimation { proxy.scrollTo(id, anchor: .bottom) } } }
            .onAppear { if let id = viewModel.messages.last?.id { proxy.scrollTo(id, anchor: .bottom) } }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { composer }
    }

    @ViewBuilder private func menu(_ m: ChatMessage) -> some View {
        if !m.isSystem && m.state != .sending {
            if !m.text.isEmpty && !m.isDeleted { Button("Copy", systemImage: "doc.on.doc") { UIPasteboard.general.string = m.text } }
            if !m.id.hasPrefix("local-") { Button("Details", systemImage: "info.circle") { router.push(.messageDetails(conversationID: viewModel.conversationID, messageID: m.id)) } }
            if m.state == .failed { Button("Discard", systemImage: "trash", role: .destructive) { viewModel.discard(m) } }
            else if m.senderID == viewModel.meID && !m.isDeleted { Button("Delete", systemImage: "trash", role: .destructive) { Task { await viewModel.delete(m) } } }
        }
    }

    private var composer: some View {
        VStack(spacing: 4) {
            if let e = viewModel.error { ErrorBanner(error: e) }
            if let reason = viewModel.detail?.sendRestriction {
                Label(reason, systemImage: "lock.fill").font(AppTypography.subheadline).foregroundStyle(AppColors.textSecondary).frame(maxWidth: .infinity).padding(AppSpacing.sm)
                    .background(AppColors.card, in: RoundedRectangle(cornerRadius: AppRadius.md)).accessibilityIdentifier("chat.restriction")
            } else {
                if let data = viewModel.pendingImage, let img = UIImage(data: data) {
                    HStack { Image(uiImage: img).resizable().scaledToFill().frame(width: 56, height: 56).clipShape(RoundedRectangle(cornerRadius: 8)); Spacer()
                        Button { viewModel.setImage(nil) } label: { Image(systemName: "xmark.circle.fill").frame(minWidth: 44, minHeight: 44) }.accessibilityLabel("Remove photo") }
                }
                HStack(alignment: .bottom) {
                    PhotosPicker(selection: $photo, matching: .images) { Image(systemName: "photo").font(.title3).frame(minWidth: 44, minHeight: 44) }.accessibilityLabel("Attach photo")
                    TextField("Message", text: $viewModel.draft, axis: .vertical).lineLimit(1...5).focused($focused).padding(AppSpacing.sm)
                        .background(AppColors.card, in: RoundedRectangle(cornerRadius: AppRadius.md)).overlay(RoundedRectangle(cornerRadius: AppRadius.md).stroke(AppColors.border))
                        .accessibilityIdentifier("chat.field")
                    Button { Task { await viewModel.send() } } label: { Image(systemName: "arrow.up.circle.fill").font(.title).frame(minWidth: 44, minHeight: 44) }
                        .disabled(!viewModel.canSend).accessibilityLabel("Send").accessibilityIdentifier("chat.send")
                }
                if viewModel.remaining < 100 { Text("\(viewModel.remaining)").font(AppTypography.caption).foregroundStyle(viewModel.remaining < 0 ? AppColors.error : AppColors.textSecondary).frame(maxWidth: .infinity, alignment: .trailing) }
            }
        }.padding(.horizontal, AppSpacing.screenPadding).padding(.vertical, AppSpacing.xs).background(.bar)
    }
}
