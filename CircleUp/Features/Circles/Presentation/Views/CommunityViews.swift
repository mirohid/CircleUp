import SwiftUI

/// CIR-003 Community Feed and CIR-008 Announcements (the same screen, filtered).
struct CircleFeedView: View {
    @Environment(TabRouter.self) private var router
    @State var viewModel: CircleFeedViewModel
    let status: CircleMembershipStatus
    var title: LocalizedStringKey = "Community"
    var allowFilter = true

    var body: some View {
        feedContent
        .safeAreaInset(edge: .top, spacing: 0) {
            if allowFilter {
                Picker("Filter", selection: Binding(get: { viewModel.kind }, set: { k in Task { await viewModel.setKind(k) } })) {
                    Text("All").tag(PostDraft.Kind?.none); Text("Posts").tag(PostDraft.Kind?.some(.post)); Text("Polls").tag(PostDraft.Kind?.some(.poll))
                }.pickerStyle(.segmented).padding(.horizontal, AppSpacing.screenPadding).padding(.vertical, AppSpacing.sm)
            }
        }
        .appScreenBackground().navigationTitle(title).navigationBarTitleDisplayMode(.inline)
        .toolbar { if status.isMember { Button { router.push(.createPost(circleID: viewModel.circleID)) } label: { Image(systemName: "square.and.pencil") }.accessibilityLabel("New post") } }
        .onAppear { Task { await viewModel.load(force: true) } }
    }

    private var feedContent: some View {
            LoadStateContent(state: viewModel.state, emptyIcon: "text.bubble", emptyTitle: "Nothing here yet", emptyMessage: status.isMember ? "Be the first to post." : "Posts will appear here.", retry: { Task { await viewModel.load(force: true) } }) { posts in
                ScrollView {
                    LazyVStack(spacing: AppSpacing.md) {
                        if let e = viewModel.error { ErrorBanner(error: e) }
                        ForEach(posts) { p in
                            PostCardView(post: p, canInteract: status.isMember, onLike: { Task { await viewModel.toggleLike(p) } },
                                         onOpen: { router.push(p.kind == .poll ? .circlePoll(postID: p.id, circleID: viewModel.circleID, status: status) : .postDetail(postID: p.id, circleID: viewModel.circleID, status: status)) },
                                         onComments: { router.push(.postComments(postID: p.id, circleID: viewModel.circleID, status: status)) },
                                         onReport: { router.push(.reportContent(circleID: viewModel.circleID, target: .post(p.id))) })
                                .onAppear { if p.id == posts.last?.id { Task { await viewModel.loadMore() } } }
                        }
                        if viewModel.isLoadingMore { ProgressView().padding() }
                    }.padding(AppSpacing.screenPadding)
                }.refreshable { await viewModel.load(force: true) }
            }
    }
}

/// CIR-004 Post Details.
struct PostDetailView: View {
    @Environment(TabRouter.self) private var router
    @State var viewModel: PostDetailViewModel
    let status: CircleMembershipStatus

    var body: some View {
        LoadStateContent(state: viewModel.state, emptyIcon: "text.bubble", emptyTitle: "Post unavailable", emptyMessage: "It may have been removed.", retry: { Task { await viewModel.load() } }) { post in
            ScreenScaffold {
                if let e = viewModel.error { ErrorBanner(error: e) }
                PostCardView(post: post, canInteract: status.isMember, onLike: { Task { await viewModel.toggleLike() } }, onOpen: {},
                             onComments: { router.push(.postComments(postID: post.id, circleID: viewModel.circleID, status: status)) },
                             onReport: { router.push(.reportContent(circleID: viewModel.circleID, target: .post(post.id))) })
                Button { router.push(.postComments(postID: post.id, circleID: viewModel.circleID, status: status)) } label: { Label(post.commentCount == 0 ? "Add a comment" : "View \(post.commentCount) comments", systemImage: "bubble.right") }
                    .buttonStyle(.appOutline)
                if post.poll != nil { Button("Open poll") { router.push(.circlePoll(postID: post.id, circleID: viewModel.circleID, status: status)) }.buttonStyle(.appSecondary) }
            }
        }
        .appScreenBackground().navigationTitle("Post").navigationBarTitleDisplayMode(.inline).onAppear { Task { await viewModel.load() } }
    }
}

/// CIR-011 Polls.
struct CirclePollView: View {
    @State var viewModel: PostDetailViewModel
    let status: CircleMembershipStatus

    var body: some View {
        LoadStateContent(state: viewModel.state, emptyIcon: "chart.bar", emptyTitle: "Poll unavailable", emptyMessage: "It may have been removed.", retry: { Task { await viewModel.load() } }) { post in
            ScreenScaffold {
                Text(post.body).font(AppTypography.title).foregroundStyle(AppColors.textPrimary)
                Text("by \(post.authorName)").font(AppTypography.caption).foregroundStyle(AppColors.textSecondary)
                if let e = viewModel.error { ErrorBanner(error: e) }
                if let poll = post.poll {
                    PollResultsView(poll: poll, onVote: status.isMember ? { id in Task { await viewModel.vote(id) } } : nil)
                    Text(status.isMember ? (poll.myVoteID == nil ? "Tap an option to vote. Tap your choice again to remove your vote." : "Tap another option to change your vote.") : "Join this Circle to vote.")
                        .font(AppTypography.caption).foregroundStyle(AppColors.textSecondary)
                } else { EmptyStateView(icon: "chart.bar", title: "Not a poll", message: "This post doesn't have a poll.") }
            }
        }
        .appScreenBackground().navigationTitle("Poll").navigationBarTitleDisplayMode(.inline).onAppear { Task { await viewModel.load() } }
    }
}

/// CIR-006 Comments.
struct CommentsView: View {
    @Environment(TabRouter.self) private var router
    @State var viewModel: CommentsViewModel
    let status: CircleMembershipStatus
    @FocusState private var focused: Bool

    var body: some View {
        LoadStateContent(state: viewModel.state, emptyIcon: "bubble.right", emptyTitle: "No comments yet", emptyMessage: status.isMember ? "Start the conversation." : "Join the Circle to comment.", retry: { Task { await viewModel.load() } }) { _ in list }
            .appScreenBackground().navigationTitle("Comments").navigationBarTitleDisplayMode(.inline)
            .safeAreaInset(edge: .bottom) { if status.isMember { composer } }
            .onAppear { Task { await viewModel.load() } }
    }

    private var list: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: AppSpacing.md) {
                if let e = viewModel.error { ErrorBanner(error: e) }
                ForEach(viewModel.threaded, id: \.comment.id) { item in
                    let c = item.comment
                    HStack(alignment: .top, spacing: AppSpacing.sm) {
                        AvatarCircle(name: c.authorName, size: item.isReply ? 28 : 36)
                        VStack(alignment: .leading, spacing: 2) {
                            HStack { Text(c.authorName).font(AppTypography.subheadline.weight(.semibold)); c.createdAt.relativeText.font(AppTypography.caption).foregroundStyle(AppColors.textSecondary) }
                            Text(c.body).font(AppTypography.body).foregroundStyle(AppColors.textPrimary)
                            HStack(spacing: AppSpacing.md) {
                                Button { Task { await viewModel.toggleLike(c) } } label: { Label("\(c.likeCount)", systemImage: c.likedByMe ? "heart.fill" : "heart").foregroundStyle(c.likedByMe ? AppColors.error : AppColors.textSecondary) }
                                    .disabled(!status.isMember).accessibilityLabel(c.likedByMe ? "Unlike" : "Like")
                                if status.isMember { Button("Reply") { viewModel.replyTo = c; focused = true } }
                                Menu { Button("Report", systemImage: "flag") { router.push(.reportContent(circleID: viewModel.circleID, target: .comment(c.id))) } } label: { Image(systemName: "ellipsis").frame(minWidth: 44, minHeight: 32) }.accessibilityLabel("More options")
                            }.font(AppTypography.caption).foregroundStyle(AppColors.textSecondary)
                            if c.isHidden { Label("Hidden by moderators", systemImage: "eye.slash").font(AppTypography.caption).foregroundStyle(AppColors.error) }
                        }
                    }.padding(.leading, item.isReply ? 44 : 0)
                }
            }.padding(AppSpacing.screenPadding)
        }
    }

    private var composer: some View {
        VStack(spacing: 4) {
            if let r = viewModel.replyTo {
                HStack { Text("Replying to \(r.authorName)").font(AppTypography.caption).foregroundStyle(AppColors.textSecondary); Spacer()
                    Button { viewModel.replyTo = nil } label: { Image(systemName: "xmark.circle.fill").frame(minWidth: 44, minHeight: 28) }.accessibilityLabel("Cancel reply") }
            }
            HStack(alignment: .bottom) {
                TextField("Add a comment", text: $viewModel.draft, axis: .vertical).lineLimit(1...4).focused($focused).padding(AppSpacing.sm)
                    .background(AppColors.card, in: RoundedRectangle(cornerRadius: AppRadius.md)).overlay(RoundedRectangle(cornerRadius: AppRadius.md).stroke(AppColors.border))
                    .accessibilityIdentifier("comment.field")
                Button { Task { await viewModel.send() } } label: { Image(systemName: "arrow.up.circle.fill").font(.title).frame(minWidth: 44, minHeight: 44) }
                    .disabled(!viewModel.canSend).accessibilityLabel("Send comment").accessibilityIdentifier("comment.send")
            }
            if viewModel.remaining < 50 { Text("\(viewModel.remaining)").font(AppTypography.caption).foregroundStyle(viewModel.remaining < 0 ? AppColors.error : AppColors.textSecondary).frame(maxWidth: .infinity, alignment: .trailing) }
        }.padding(.horizontal, AppSpacing.screenPadding).padding(.vertical, AppSpacing.xs).background(.bar)
    }
}

/// CIR-013 Report content (post, comment or member).
struct ReportContentView: View {
    @Environment(TabRouter.self) private var router
    @State var viewModel: ReportContentViewModel
    @State private var sent = false

    var body: some View {
        if sent {
            VStack(spacing: AppSpacing.lg) {
                Spacer(); Image(systemName: AppIcons.check).font(.system(size: 72)).foregroundStyle(AppColors.success).accessibilityHidden(true)
                Text("Thanks for letting us know").font(AppTypography.title).foregroundStyle(AppColors.textPrimary)
                Text("Circle moderators will review this. Your report is confidential.").font(AppTypography.body).foregroundStyle(AppColors.textSecondary).multilineTextAlignment(.center)
                Spacer(); Button("Done") { router.path.removeLast() }.buttonStyle(.appPrimary).accessibilityIdentifier("reportContent.done")
            }.padding(AppSpacing.screenPadding).appScreenBackground().navigationBarBackButtonHidden()
        } else {
            ScreenScaffold {
                Text("Report").font(AppTypography.largeTitle).foregroundStyle(AppColors.textPrimary)
                Text("Why are you reporting this?").font(AppTypography.body).foregroundStyle(AppColors.textSecondary)
                if let e = viewModel.error { ErrorBanner(error: e) }
                VStack(spacing: 0) {
                    ForEach(ReportReason.allCases) { r in
                        Button { viewModel.reason = r } label: {
                            HStack { Text(r.name).foregroundStyle(AppColors.textPrimary); Spacer(); Image(systemName: viewModel.reason == r ? "largecircle.fill.circle" : "circle").foregroundStyle(AppColors.primary) }
                                .padding(AppSpacing.md).frame(minHeight: 48)
                        }.accessibilityAddTraits(viewModel.reason == r ? .isSelected : []).accessibilityIdentifier("reportContent.\(r.rawValue)")
                        if r != ReportReason.allCases.last { Divider() }
                    }
                }.background(AppColors.card, in: RoundedRectangle(cornerRadius: AppRadius.lg)).overlay(RoundedRectangle(cornerRadius: AppRadius.lg).stroke(AppColors.border))
                FormTextArea(title: "Details (optional)", text: $viewModel.details, limit: 500, error: nil, identifier: "reportContent.details")
                LoadingButton(title: "Submit report", isLoading: viewModel.isSubmitting) { Task { sent = await viewModel.send() } }
                    .disabled(viewModel.reason == nil).accessibilityIdentifier("reportContent.submit")
            }.navigationTitle("Report").navigationBarTitleDisplayMode(.inline)
        }
    }
}
