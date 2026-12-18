import SwiftUI

/// ACT-005 Participants and ACT-011 Waitlist.
struct ParticipantListView: View {
    @Environment(TabRouter.self) private var router
    @State var viewModel: ParticipantListViewModel

    var body: some View {
        Group {
            switch viewModel.state {
            case .idle, .loading: VStack(spacing: AppSpacing.md) { ForEach(0..<6, id: \.self) { _ in SkeletonBlock(height: 48) } }.padding(AppSpacing.screenPadding).frame(maxHeight: .infinity, alignment: .top)
            case .failed(let e): ErrorBanner(error: e) { Task { await viewModel.load() } }.padding().frame(maxHeight: .infinity, alignment: .top)
            case .empty: EmptyStateView(icon: "person.2", title: viewModel.kind == .waitlist ? "Nobody on the waitlist" : "No participants yet", message: viewModel.kind == .waitlist ? "People who join a full activity show up here." : "Be the first to join.")
            case .loaded(let people):
                List(people) { p in
                    Button { router.push(.attendeeProfile(activityID: viewModel.activityID, participant: p)) } label: {
                        HStack(spacing: AppSpacing.sm) {
                            AvatarCircle(name: p.name)
                            VStack(alignment: .leading) {
                                Text(p.name).foregroundStyle(AppColors.textPrimary)
                                if p.role == .host { Text("Host").font(AppTypography.caption).foregroundStyle(AppColors.primary) }
                                else if p.checkedIn { Text("Checked in").font(AppTypography.caption).foregroundStyle(AppColors.success) }
                            }
                            Spacer(); Image(systemName: "chevron.right").font(.caption).foregroundStyle(AppColors.textSecondary)
                        }
                    }
                }
                .listStyle(.plain).refreshable { await viewModel.load() }
            }
        }
        .appScreenBackground()
        .navigationTitle(viewModel.kind == .waitlist ? "Waitlist" : "Participants").navigationBarTitleDisplayMode(.inline)
        .task { await viewModel.load() }
    }
}

/// ACT-020 Manage Join Requests (inferred screen).
struct JoinRequestsView: View {
    @State var viewModel: JoinRequestsViewModel

    var body: some View {
        ScrollView {
            LazyVStack(spacing: AppSpacing.md) {
                if let e = viewModel.error { ErrorBanner(error: e) }
                switch viewModel.state {
                case .idle, .loading: ForEach(0..<2, id: \.self) { _ in SkeletonBlock(height: 100) }
                case .failed(let e): ErrorBanner(error: e) { Task { await viewModel.load() } }
                case .empty: EmptyStateView(icon: "tray", title: "No pending requests", message: "New requests will appear here.")
                case .loaded(let list):
                    ForEach(list) { r in
                        VStack(alignment: .leading, spacing: AppSpacing.sm) {
                            HStack { AvatarCircle(name: r.participant.name); VStack(alignment: .leading) {
                                Text(r.participant.name).font(AppTypography.headline).foregroundStyle(AppColors.textPrimary)
                                Text(r.createdAt, format: .relative(presentation: .named)).font(AppTypography.caption).foregroundStyle(AppColors.textSecondary) } }
                            if !r.message.isEmpty { Text(r.message).font(AppTypography.subheadline).foregroundStyle(AppColors.textSecondary) }
                            AdaptiveRow {
                                Button("Decline") { Task { await viewModel.decide(r, approve: false) } }.buttonStyle(.appOutline).accessibilityIdentifier("request.decline.\(r.id)")
                                Button("Approve") { Task { await viewModel.decide(r, approve: true) } }.buttonStyle(.appPrimary).accessibilityIdentifier("request.approve.\(r.id)")
                            }.disabled(viewModel.deciding.contains(r.id))
                        }.appCard()
                    }
                }
            }.padding(AppSpacing.screenPadding)
        }
        .appScreenBackground().refreshable { await viewModel.load() }
        .navigationTitle("Join Requests").navigationBarTitleDisplayMode(.inline)
        .task { await viewModel.load() }
    }
}
