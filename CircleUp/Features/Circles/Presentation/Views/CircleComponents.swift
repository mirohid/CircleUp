import SwiftUI

extension Date {
    var relativeText: Text { Text(self, format: .relative(presentation: .named)) }
}

struct RoleBadge: View {
    let role: CircleRole
    var body: some View {
        if role != .member {
            Text(role.name).font(AppTypography.caption.weight(.semibold)).foregroundStyle(AppColors.primary)
                .padding(.horizontal, 8).padding(.vertical, 2).background(AppColors.primaryLight, in: Capsule())
        }
    }
}

/// Feed card. Reused by the feed, announcements and the Circle home preview.
struct PostCardView: View {
    let post: CirclePost
    var canInteract: Bool
    var onLike: () -> Void = {}
    var onOpen: () -> Void = {}
    var onComments: () -> Void = {}
    var onReport: () -> Void = {}

    var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            HStack(spacing: AppSpacing.sm) {
                AvatarCircle(name: post.authorName, size: 40)
                VStack(alignment: .leading, spacing: 0) {
                    Text(post.authorName).font(AppTypography.subheadline.weight(.semibold)).foregroundStyle(AppColors.textPrimary)
                    post.createdAt.relativeText.font(AppTypography.caption).foregroundStyle(AppColors.textSecondary)
                }
                Spacer()
                if post.isPinned { Label("Pinned", systemImage: "pin.fill").font(AppTypography.caption).foregroundStyle(AppColors.primary) }
                Menu { Button("Report", systemImage: "flag", action: onReport) } label: { Image(systemName: "ellipsis").frame(minWidth: 44, minHeight: 44).contentShape(Rectangle()) }
                    .foregroundStyle(AppColors.textSecondary).accessibilityLabel("More options")
            }
            if post.kind == .announcement { Label("Announcement", systemImage: "megaphone.fill").font(AppTypography.caption.weight(.semibold)).foregroundStyle(AppColors.warning) }
            if post.isHidden { Label("Hidden by moderators", systemImage: "eye.slash").font(AppTypography.caption).foregroundStyle(AppColors.error) }
            Button(action: onOpen) {
                Text(post.body).font(AppTypography.body).foregroundStyle(AppColors.textPrimary).multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
            }.buttonStyle(.plain)
            if let poll = post.poll { PollResultsView(poll: poll, onVote: nil) }
            HStack(spacing: AppSpacing.lg) {
                Button(action: onLike) { Label("\(post.likeCount)", systemImage: post.likedByMe ? "heart.fill" : "heart").foregroundStyle(post.likedByMe ? AppColors.error : AppColors.textSecondary) }
                    .disabled(!canInteract).accessibilityLabel(post.likedByMe ? "Unlike" : "Like").accessibilityValue("\(post.likeCount)")
                Button(action: onComments) { Label("\(post.commentCount)", systemImage: "bubble.right").foregroundStyle(AppColors.textSecondary) }.accessibilityLabel("Comments").accessibilityValue("\(post.commentCount)")
                Spacer()
            }.font(AppTypography.subheadline).frame(minHeight: 44)
        }.appCard()
    }
}

/// Poll bars. Tappable only when `onVote` is provided.
struct PollResultsView: View {
    let poll: Poll
    var onVote: ((String) -> Void)?

    var body: some View {
        let total = max(poll.totalVotes, 1)
        VStack(spacing: AppSpacing.xs) {
            ForEach(poll.options) { o in
                let mine = poll.myVoteID == o.id
                let row = ZStack(alignment: .leading) {
                    GeometryReader { g in
                        RoundedRectangle(cornerRadius: AppRadius.sm).fill(mine ? AppColors.primary.opacity(0.25) : AppColors.primaryLight)
                            .frame(width: g.size.width * CGFloat(o.votes) / CGFloat(total))
                    }
                    HStack {
                        if mine { Image(systemName: "checkmark.circle.fill").foregroundStyle(AppColors.primary) }
                        Text(o.text).foregroundStyle(AppColors.textPrimary); Spacer()
                        Text("\(Int((Double(o.votes) / Double(total) * 100).rounded()))%").foregroundStyle(AppColors.textSecondary)
                    }.font(AppTypography.subheadline).padding(.horizontal, AppSpacing.sm)
                }
                .frame(minHeight: 44).overlay(RoundedRectangle(cornerRadius: AppRadius.sm).stroke(mine ? AppColors.primary : AppColors.border))
                if let onVote {
                    Button { onVote(o.id) } label: { row }.buttonStyle(.plain).accessibilityAddTraits(mine ? .isSelected : [])
                        .accessibilityLabel("\(o.text), \(o.votes) votes")
                } else { row.accessibilityElement(children: .combine) }
            }
            Text("\(poll.totalVotes) votes").font(AppTypography.caption).foregroundStyle(AppColors.textSecondary).frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

struct SectionLink: View {
    let title: LocalizedStringKey
    var subtitle: LocalizedStringKey? = nil
    let icon: String
    var badge: Int = 0
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: AppSpacing.md) {
                Image(systemName: icon).foregroundStyle(AppColors.primary).frame(width: 36, height: 36).background(AppColors.primaryLight, in: RoundedRectangle(cornerRadius: AppRadius.sm))
                VStack(alignment: .leading, spacing: 0) {
                    Text(title).font(AppTypography.headline).foregroundStyle(AppColors.textPrimary)
                    if let subtitle { Text(subtitle).font(AppTypography.caption).foregroundStyle(AppColors.textSecondary) }
                }
                Spacer()
                if badge > 0 { Text("\(badge)").font(AppTypography.caption.weight(.bold)).foregroundStyle(AppColors.onPrimary).padding(.horizontal, 8).padding(.vertical, 2).background(AppColors.error, in: Capsule()) }
                Image(systemName: "chevron.right").font(.footnote).foregroundStyle(AppColors.textSecondary)
            }.frame(minHeight: 48).contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
}

/// Generic wrapper for list screens: loading skeleton / failure / empty / content.
struct LoadStateContent<Value: Sendable, Content: View>: View {
    let state: LoadState<Value>
    var emptyIcon: String
    var emptyTitle: LocalizedStringKey
    var emptyMessage: LocalizedStringKey
    var retry: () -> Void
    @ViewBuilder var content: (Value) -> Content
    var body: some View {
        switch state {
        case .idle, .loading: VStack(spacing: AppSpacing.md) { ForEach(0..<4, id: \.self) { _ in SkeletonBlock(height: 72) } }.padding(AppSpacing.screenPadding).frame(maxHeight: .infinity, alignment: .top)
        case .failed(let e): ErrorBanner(error: e, retry: retry).padding().frame(maxHeight: .infinity, alignment: .top)
        case .empty: EmptyStateView(icon: emptyIcon, title: emptyTitle, message: emptyMessage)
        case .loaded(let v): content(v)
        }
    }
}
