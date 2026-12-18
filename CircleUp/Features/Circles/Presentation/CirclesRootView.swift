import SwiftUI
import Observation

@MainActor @Observable
final class CirclesRootViewModel {
    enum Scope: String, CaseIterable, Identifiable { case mine, explore; var id: String { rawValue } }
    private(set) var state: LoadState<[CircleSummary]> = .idle
    var scope: Scope = .mine
    private let getCircles: GetCirclesUseCase
    init(getCircles: GetCirclesUseCase) { self.getCircles = getCircles }

    var visible: [CircleSummary] { (state.value ?? []).filter { scope == .mine ? $0.isMember : !$0.isMember } }

    func load(force: Bool = false) async {
        if !force, state.value != nil { return }
        if state.value == nil { state = .loading }
        do { let c = try await getCircles(); state = c.isEmpty ? .empty : .loaded(c) }
        catch { let e = AppError.from(error); if e != .cancelled, state.value == nil { state = .failed(e) } }
    }
}

/// Circles tab root: My Circles / Explore. Detail screens are CIR-001 onward.
struct CirclesRootView: View {
    @Environment(AppContainer.self) private var container
    @Environment(TabRouter.self) private var router
    @State var viewModel: CirclesRootViewModel

    var body: some View {
        ScrollView {
            LazyVStack(spacing: AppSpacing.md) {
                Picker("Scope", selection: $viewModel.scope) {
                    Text("My Circles").tag(CirclesRootViewModel.Scope.mine)
                    Text("Explore").tag(CirclesRootViewModel.Scope.explore)
                }.pickerStyle(.segmented)
                switch viewModel.state {
                case .idle, .loading: ForEach(0..<3, id: \.self) { _ in SkeletonBlock(height: 80) }
                case .failed(let e): ErrorBanner(error: e) { Task { await viewModel.load(force: true) } }
                case .empty: EmptyStateView(icon: AppIcons.circles, title: "No Circles yet", message: "Create the first one.")
                case .loaded:
                    if viewModel.visible.isEmpty {
                        EmptyStateView(icon: AppIcons.circles, title: viewModel.scope == .mine ? "You haven't joined any Circles" : "You've joined everything here",
                                       message: viewModel.scope == .mine ? "Explore Circles to find your people." : "Check back soon for new Circles.",
                                       actionTitle: viewModel.scope == .mine ? "Explore" : nil) { viewModel.scope = .explore }
                    }
                    ForEach(viewModel.visible) { c in
                        Button { router.push(.circle(id: c.id)) } label: {
                            HStack(spacing: AppSpacing.md) {
                                Image(systemName: c.category.symbol).font(.title2).foregroundStyle(AppColors.primary)
                                    .frame(width: 56, height: 56).background(AppColors.primaryLight, in: RoundedRectangle(cornerRadius: AppRadius.md))
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(c.name).font(AppTypography.headline).foregroundStyle(AppColors.textPrimary)
                                    Text(c.summary).font(AppTypography.subheadline).foregroundStyle(AppColors.textSecondary).lineLimit(1)
                                    Text("\(c.memberCount) members").font(AppTypography.caption).foregroundStyle(AppColors.textSecondary)
                                }
                                Spacer(minLength: 0)
                            }.appCard()
                        }.buttonStyle(.plain)
                    }
                }
            }
            .padding(AppSpacing.screenPadding)
        }
        .appScreenBackground().refreshable { await viewModel.load(force: true) }
        .navigationTitle("Circles")
        .toolbar { ToolbarItemGroup { Button { router.push(.circleInvitations) } label: { Image(systemName: "envelope") }.accessibilityLabel("Invitations").accessibilityIdentifier("circles.invitations")
            Button { router.push(.createCircle(FlowRef(container.makeCircleWizard()))) } label: { Image(systemName: "plus") }.accessibilityLabel("Create Circle") } }
        .task { await viewModel.load() }
        #if DEBUG
        .task {
            // Dev hook: `-CUPushCircle k1:feed` opens a Circle screen directly (feed, members, moderation, requests, settings, comments, poll, report, invitations, home).
            let args = ProcessInfo.processInfo.arguments
            guard let i = args.firstIndex(of: "-CUPushCircle"), i + 1 < args.count, router.path.isEmpty else { return }
            let parts = args[i + 1].split(separator: ":").map(String.init)
            guard parts.count == 2 else { return }
            let id = parts[0], st: CircleMembershipStatus = id == "k1" ? .admin : id == "k2" ? .member : .none
            switch parts[1] {
            case "home": router.push(.circle(id: id))
            case "feed": router.push(.circleFeed(id: id, status: st))
            case "members": router.push(.circleMembers(id: id, status: st))
            case "moderation": router.push(.circleModeration(id: id))
            case "requests": router.push(.circleRequests(id: id))
            case "settings": router.push(.circleSettings(id: id))
            case "comments": router.push(.postComments(postID: "\(id)-p1", circleID: id, status: st))
            case "poll": router.push(.circlePoll(postID: "\(id)-p2", circleID: id, status: st))
            case "report": router.push(.reportContent(circleID: id, target: .post("\(id)-p3")))
            case "invitations": router.push(.circleInvitations)
            default: break
            }
        }
        #endif
    }
}
