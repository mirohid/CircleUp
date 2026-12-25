import SwiftUI

struct RoleBadge: View {
    let role: CircleRole
    var body: some View {
        if role != .member {
            TagPill(role.name)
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
                    post.createdAt.relativeText.appCaption()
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
            Text("\(poll.totalVotes) votes").appCaption().frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
