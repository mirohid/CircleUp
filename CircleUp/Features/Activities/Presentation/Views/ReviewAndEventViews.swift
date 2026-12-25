import SwiftUI

/// ACT-008 Activity Reviews.
struct ReviewsView: View {
    @Environment(TabRouter.self) private var router
    @State var viewModel: ReviewsViewModel

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: AppSpacing.md) {
                if let d = viewModel.detail, let avg = d.averageRating {
                    HStack(spacing: AppSpacing.md) {
                        Text("\(avg, specifier: "%.1f")").font(.system(size: 48, weight: .bold)).foregroundStyle(AppColors.textPrimary)
                        VStack(alignment: .leading) { StarRatingView(rating: avg); Text("\(d.reviewCount) reviews").appCaption() }
                    }
                }
                switch viewModel.state {
                case .idle, .loading: ForEach(0..<3, id: \.self) { _ in SkeletonBlock(height: 72) }
                case .failed(let e): ErrorBanner(error: e) { Task { await viewModel.load() } }
                case .empty: EmptyStateView(icon: "star", title: "No reviews yet", message: "Reviews from people who attended will appear here.")
                case .loaded(let reviews):
                    ForEach(reviews) { r in
                        VStack(alignment: .leading, spacing: 4) {
                            HStack { AvatarCircle(name: r.authorName, size: 32); Text(r.authorName).font(AppTypography.subheadline.weight(.semibold)); Spacer()
                                Text(r.createdAt, format: .dateTime.month().day().year()).appCaption() }
                            StarRatingView(rating: Double(r.rating)).font(.caption)
                            if !r.text.isEmpty { Text(r.text).appSubheadSecondary() }
                        }.frame(maxWidth: .infinity, alignment: .leading).appCard()
                    }
                }
            }.padding(AppSpacing.screenPadding)
        }
        .appScreenBackground().refreshable { await viewModel.load() }
        .navigationTitle("Reviews").navigationBarTitleDisplayMode(.inline)
        .toolbar { if viewModel.detail?.myStatus == .attended || viewModel.detail?.myStatus == .checkedIn { Button("Write") { router.push(.writeReview(id: viewModel.activityID)) } } }
        .task { await viewModel.load() }
    }
}

/// ACT-009 Write Review.
struct WriteReviewView: View {
    @Environment(TabRouter.self) private var router
    @State var viewModel: WriteReviewViewModel

    var body: some View {
        ActivityLoader(state: viewModel.detailState, retry: { Task { await viewModel.loadDetail() } }) { d in
            ScreenScaffold {
                Text("How was it?").appScreenTitle()
                Text(d.activity.title).font(AppTypography.headline).foregroundStyle(AppColors.textSecondary)
                if let e = viewModel.error { ErrorBanner(error: e) }
                StarPicker(rating: $viewModel.rating)
                TextField("Share your experience (optional)", text: $viewModel.text, axis: .vertical).lineLimit(4...8).padding(AppSpacing.sm)
                    .appInputBox()
                    .accessibilityIdentifier("review.text")
                Text("\(viewModel.text.count)/500").font(AppTypography.caption).foregroundStyle(viewModel.text.count > 500 ? AppColors.error : AppColors.textSecondary)
                LoadingButton(title: "Submit review", isLoading: viewModel.isSubmitting) {
                    Task { if await viewModel.submit() { router.replaceTop(with: .reviews(id: d.activity.id)) } }
                }.disabled(!viewModel.canSubmit).accessibilityIdentifier("review.submit")
            }
        }
        .navigationTitle("Write Review").navigationBarTitleDisplayMode(.inline)
        .task { await viewModel.loadDetail() }
    }
}

/// ACT-015 Feedback (private feedback for the host).
struct FeedbackView: View {
    @Environment(TabRouter.self) private var router
    @State var viewModel: FeedbackViewModel

    var body: some View {
        ScreenScaffold {
            Text("Feedback for the host").appScreenTitle()
            Text("Only the host sees this. It helps them improve.").appBodySecondary()
            if let e = viewModel.error { ErrorBanner(error: e) }
            StarPicker(rating: $viewModel.rating)
            Text("What went well?").appHeadline()
            FlowTags(tags: FeedbackTag.allCases, selected: viewModel.tags) { viewModel.toggle($0) }
            TextField("Anything else? (optional)", text: $viewModel.comment, axis: .vertical).lineLimit(3...6).padding(AppSpacing.sm)
                .appInputBox()
            LoadingButton(title: "Send feedback", isLoading: viewModel.isSubmitting) { Task { if await viewModel.submit() { router.pop() } } }
                .disabled(viewModel.rating == 0).accessibilityIdentifier("feedback.submit")
        }
        .navigationTitle("Feedback").navigationBarTitleDisplayMode(.inline)
    }
}

private struct FlowTags: View {
    let tags: [FeedbackTag]; let selected: Set<FeedbackTag>; var onTap: (FeedbackTag) -> Void
    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 130), spacing: AppSpacing.xs)], alignment: .leading, spacing: AppSpacing.xs) {
            ForEach(tags) { t in
                SelectableChip(title: t.name, isSelected: selected.contains(t), fillsWidth: true) { onTap(t) }
                    .accessibilityIdentifier("feedback.tag.\(t.id)")
            }
        }
    }
}

/// ACT-010 Host Dashboard.
struct HostDashboardView: View {
    @Environment(TabRouter.self) private var router
    @State var viewModel: HostDashboardViewModel

    var body: some View {
        ActivityLoader(state: viewModel.detailState, retry: { Task { await viewModel.load() } }) { d in
            ScreenScaffold {
                Text(d.activity.title).appSectionTitle()
                if d.isCancelled { Label("Cancelled", systemImage: "xmark.circle.fill").foregroundStyle(AppColors.error) }
                StatTileRow {
                    StatTile(value: d.activity.attendeeCount, label: "Going"); StatTile(text: d.activity.spotsLeft.map(String.init) ?? "∞", label: "Spots left")
                    StatTile(value: viewModel.pendingRequests, label: "Requests"); StatTile(value: d.waitlistCount, label: "Waitlist")
                }
                if let code = d.checkInCode {
                    VStack(spacing: 4) { Text("Check-in code").appCaption()
                        Text(code).font(.system(size: 40, weight: .bold, design: .monospaced)).foregroundStyle(AppColors.primary).accessibilityIdentifier("host.code")
                        Text("Share this with attendees when they arrive.").appCaption() }
                        .frame(maxWidth: .infinity).appCard()
                }
                VStack(spacing: 0) {
                    link("Join requests", "tray.full", .joinRequests(id: d.activity.id), badge: viewModel.pendingRequests); Divider()
                    link("Participants", "person.2", .participants(id: d.activity.id)); Divider()
                    link("Waitlist", "list.number", .waitlist(id: d.activity.id)); Divider()
                    link("Reviews", "star", .reviews(id: d.activity.id)); Divider()
                    link("Edit activity", "pencil", .editActivity(id: d.activity.id)); Divider()
                    link("Share", "square.and.arrow.up", .share(id: d.activity.id))
                }.appGroupedCard()
                if !d.isCancelled { Button("Cancel activity", role: .destructive) { router.push(.cancellation(id: d.activity.id)) }.buttonStyle(.appOutline).accessibilityIdentifier("host.cancel") }
            }
        }
        .navigationTitle("Host Dashboard").navigationBarTitleDisplayMode(.inline)
        .onAppear { Task { await viewModel.load() } }
    }

    private func link(_ t: LocalizedStringKey, _ icon: String, _ r: Route, badge: Int = 0) -> some View {
        Button { router.push(r) } label: {
            HStack { Label(t, systemImage: icon).foregroundStyle(AppColors.textPrimary); Spacer()
                CountBadge(count: badge, tint: AppColors.primary)
                DisclosureChevron() }
                .padding(AppSpacing.md).frame(minHeight: 48)
        }.accessibilityIdentifier("host.link")
    }
}

/// ACT-013 Check-In.
struct CheckInView: View {
    @Environment(TabRouter.self) private var router
    @State var viewModel: CheckInViewModel

    var body: some View {
        ActivityLoader(state: viewModel.detailState, retry: { Task { await viewModel.loadDetail() } }) { d in
            if d.myStatus == .checkedIn {
                StatusScreen(icon: AppIcons.check, tint: AppColors.success, title: "You're checked in!", message: "Enjoy \(d.activity.title).", iconSize: 80) {
                    Button("Done") { router.pop() }.buttonStyle(.appPrimary).accessibilityIdentifier("checkin.done")
                }
            } else {
                StatusScreen(icon: "qrcode.viewfinder", title: "Enter the host's code", message: "Ask \(d.host.name) for the \(CheckInViewModel.codeLength)-digit check-in code.", iconSize: 64) {
                    if let e = viewModel.error { ErrorBanner(error: e) }
                    CodeField(code: $viewModel.code, length: CheckInViewModel.codeLength, isError: viewModel.error != nil, identifier: "checkin.code")
                } actions: {
                    LoadingButton(title: "Check in", isLoading: viewModel.isSubmitting) { Task { _ = await viewModel.checkIn() } }
                        .disabled(!viewModel.canSubmit).accessibilityIdentifier("checkin.submit")
                }
            }
        }
        .navigationTitle("Check-In").navigationBarTitleDisplayMode(.inline)
        .task { await viewModel.loadDetail() }
    }
}

/// ACT-014 Attendance Confirmation.
struct AttendanceConfirmationView: View {
    @Environment(TabRouter.self) private var router
    @State var viewModel: AttendanceViewModel

    var body: some View {
        ActivityLoader(state: viewModel.detailState, retry: { Task { await viewModel.loadDetail() } }) { d in
            StatusScreen(icon: "person.badge.clock", title: "Did you attend?", iconSize: 64) {
                Text(d.activity.title).font(AppTypography.headline).foregroundStyle(AppColors.textSecondary)
                if let e = viewModel.error { ErrorBanner(error: e) }
            } actions: {
                LoadingButton(title: "Yes, I was there", isLoading: viewModel.isSubmitting) {
                    Task { if await viewModel.confirm(attended: true) { router.replaceTop(with: .activityCompletion(id: d.activity.id)) } }
                }.accessibilityIdentifier("attendance.yes")
                Button("No, I couldn't make it") { Task { if await viewModel.confirm(attended: false) { router.pop() } } }
                    .buttonStyle(.appOutline).disabled(viewModel.isSubmitting).accessibilityIdentifier("attendance.no")
            }
        }
        .navigationTitle("Attendance").navigationBarTitleDisplayMode(.inline)
        .task { await viewModel.loadDetail() }
    }
}

/// ACT-019 Activity Completion.
struct ActivityCompletionView: View {
    @Environment(TabRouter.self) private var router
    @State var viewModel: ActivityScopedViewModel

    var body: some View {
        ActivityLoader(state: viewModel.detailState, retry: { Task { await viewModel.loadDetail() } }) { d in
            StatusScreen(icon: "party.popper.fill", title: "Thanks for coming!",
                         message: "You joined \(d.activity.title) with \(max(0, d.activity.attendeeCount - 1)) others.", prominent: true) {
                Button("Leave a review") { router.push(.writeReview(id: d.activity.id)) }.buttonStyle(.appPrimary).accessibilityIdentifier("completion.review")
                Button("Give private feedback") { router.push(.feedback(id: d.activity.id)) }.buttonStyle(.appSecondary)
                Button("Find more activities") { router.popToRoot() }.buttonStyle(.appOutline)
            }
        }
        .navigationTitle("Activity Complete").navigationBarTitleDisplayMode(.inline)
        .task { await viewModel.loadDetail() }
    }
}
