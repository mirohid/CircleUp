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
                        VStack(alignment: .leading) { StarRatingView(rating: avg); Text("\(d.reviewCount) reviews").font(AppTypography.caption).foregroundStyle(AppColors.textSecondary) }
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
                                Text(r.createdAt, format: .dateTime.month().day().year()).font(AppTypography.caption).foregroundStyle(AppColors.textSecondary) }
                            StarRatingView(rating: Double(r.rating)).font(.caption)
                            if !r.text.isEmpty { Text(r.text).font(AppTypography.subheadline).foregroundStyle(AppColors.textSecondary) }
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
                Text("How was it?").font(AppTypography.largeTitle).foregroundStyle(AppColors.textPrimary)
                Text(d.activity.title).font(AppTypography.headline).foregroundStyle(AppColors.textSecondary)
                if let e = viewModel.error { ErrorBanner(error: e) }
                StarPicker(rating: $viewModel.rating)
                TextField("Share your experience (optional)", text: $viewModel.text, axis: .vertical).lineLimit(4...8).padding(AppSpacing.sm)
                    .background(AppColors.card, in: RoundedRectangle(cornerRadius: AppRadius.md)).overlay(RoundedRectangle(cornerRadius: AppRadius.md).stroke(AppColors.border))
                    .accessibilityIdentifier("review.text")
                Text("\(viewModel.text.count)/500").font(AppTypography.caption).foregroundStyle(viewModel.text.count > 500 ? AppColors.error : AppColors.textSecondary)
                LoadingButton(title: "Submit review", isLoading: viewModel.isSubmitting) {
                    Task { if await viewModel.submit() { router.path.removeLast(); router.push(.reviews(id: d.activity.id)) } }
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
            Text("Feedback for the host").font(AppTypography.largeTitle).foregroundStyle(AppColors.textPrimary)
            Text("Only the host sees this. It helps them improve.").font(AppTypography.body).foregroundStyle(AppColors.textSecondary)
            if let e = viewModel.error { ErrorBanner(error: e) }
            StarPicker(rating: $viewModel.rating)
            Text("What went well?").font(AppTypography.headline).foregroundStyle(AppColors.textPrimary)
            FlowTags(tags: FeedbackTag.allCases, selected: viewModel.tags) { viewModel.toggle($0) }
            TextField("Anything else? (optional)", text: $viewModel.comment, axis: .vertical).lineLimit(3...6).padding(AppSpacing.sm)
                .background(AppColors.card, in: RoundedRectangle(cornerRadius: AppRadius.md)).overlay(RoundedRectangle(cornerRadius: AppRadius.md).stroke(AppColors.border))
            LoadingButton(title: "Send feedback", isLoading: viewModel.isSubmitting) { Task { if await viewModel.submit() { router.path.removeLast() } } }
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
                let on = selected.contains(t)
                Button { onTap(t) } label: {
                    Text(t.name).font(AppTypography.subheadline).frame(maxWidth: .infinity, minHeight: 44)
                        .background(on ? AppColors.primary : AppColors.card, in: Capsule()).foregroundStyle(on ? AppColors.onPrimary : AppColors.textPrimary)
                        .overlay(Capsule().stroke(on ? .clear : AppColors.border))
                }.accessibilityAddTraits(on ? .isSelected : [])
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
                Text(d.activity.title).font(AppTypography.title).foregroundStyle(AppColors.textPrimary)
                if d.isCancelled { Label("Cancelled", systemImage: "xmark.circle.fill").foregroundStyle(AppColors.error) }
                HStack(spacing: AppSpacing.sm) {
                    stat("\(d.activity.attendeeCount)", "Going"); stat(d.activity.spotsLeft.map(String.init) ?? "∞", "Spots left")
                    stat("\(viewModel.pendingRequests)", "Requests"); stat("\(d.waitlistCount)", "Waitlist")
                }
                if let code = d.checkInCode {
                    VStack(spacing: 4) { Text("Check-in code").font(AppTypography.caption).foregroundStyle(AppColors.textSecondary)
                        Text(code).font(.system(size: 40, weight: .bold, design: .monospaced)).foregroundStyle(AppColors.primary).accessibilityIdentifier("host.code")
                        Text("Share this with attendees when they arrive.").font(AppTypography.caption).foregroundStyle(AppColors.textSecondary) }
                        .frame(maxWidth: .infinity).appCard()
                }
                VStack(spacing: 0) {
                    link("Join requests", "tray.full", .joinRequests(id: d.activity.id), badge: viewModel.pendingRequests); Divider()
                    link("Participants", "person.2", .participants(id: d.activity.id)); Divider()
                    link("Waitlist", "list.number", .waitlist(id: d.activity.id)); Divider()
                    link("Reviews", "star", .reviews(id: d.activity.id)); Divider()
                    link("Edit activity", "pencil", .editActivity(id: d.activity.id)); Divider()
                    link("Share", "square.and.arrow.up", .share(id: d.activity.id))
                }.background(AppColors.card, in: RoundedRectangle(cornerRadius: AppRadius.lg)).overlay(RoundedRectangle(cornerRadius: AppRadius.lg).stroke(AppColors.border))
                if !d.isCancelled { Button("Cancel activity", role: .destructive) { router.push(.cancellation(id: d.activity.id)) }.buttonStyle(.appOutline).accessibilityIdentifier("host.cancel") }
            }
        }
        .navigationTitle("Host Dashboard").navigationBarTitleDisplayMode(.inline)
        .onAppear { Task { await viewModel.load() } }
    }

    private func stat(_ v: String, _ l: LocalizedStringKey) -> some View {
        VStack { Text(v).font(AppTypography.title).foregroundStyle(AppColors.textPrimary); Text(l).font(AppTypography.caption).foregroundStyle(AppColors.textSecondary) }
            .frame(maxWidth: .infinity).padding(.vertical, AppSpacing.sm).appCard().padding(-AppSpacing.xs + 4)
    }
    private func link(_ t: LocalizedStringKey, _ icon: String, _ r: Route, badge: Int = 0) -> some View {
        Button { router.push(r) } label: {
            HStack { Label(t, systemImage: icon).foregroundStyle(AppColors.textPrimary); Spacer()
                if badge > 0 { Text("\(badge)").font(AppTypography.caption.weight(.bold)).padding(.horizontal, 8).padding(.vertical, 2).background(AppColors.primary, in: Capsule()).foregroundStyle(AppColors.onPrimary) }
                Image(systemName: "chevron.right").font(.caption).foregroundStyle(AppColors.textSecondary) }
                .padding(AppSpacing.md).frame(minHeight: 48)
        }.accessibilityIdentifier("host.link")
    }
}

/// ACT-013 Check-In.
struct CheckInView: View {
    @Environment(TabRouter.self) private var router
    @State var viewModel: CheckInViewModel
    @FocusState private var focused: Bool

    var body: some View {
        ActivityLoader(state: viewModel.detailState, retry: { Task { await viewModel.loadDetail() } }) { d in
            VStack(spacing: AppSpacing.lg) {
                Spacer()
                if d.myStatus == .checkedIn {
                    Image(systemName: AppIcons.check).font(.system(size: 80)).foregroundStyle(AppColors.success).accessibilityHidden(true)
                    Text("You're checked in!").font(AppTypography.title).foregroundStyle(AppColors.textPrimary)
                    Text("Enjoy \(d.activity.title).").font(AppTypography.body).foregroundStyle(AppColors.textSecondary)
                    Spacer(); Button("Done") { router.path.removeLast() }.buttonStyle(.appPrimary).accessibilityIdentifier("checkin.done")
                } else {
                    Image(systemName: "qrcode.viewfinder").font(.system(size: 64)).foregroundStyle(AppColors.primary).accessibilityHidden(true)
                    Text("Enter the host's code").font(AppTypography.title).foregroundStyle(AppColors.textPrimary)
                    Text("Ask \(d.host.name) for the 4-digit check-in code.").font(AppTypography.body).foregroundStyle(AppColors.textSecondary).multilineTextAlignment(.center)
                    if let e = viewModel.error { ErrorBanner(error: e) }
                    TextField("0000", text: $viewModel.code).keyboardType(.numberPad).focused($focused)
                        .font(.system(.largeTitle, design: .monospaced).weight(.semibold)).multilineTextAlignment(.center).frame(minHeight: AppSpacing.inputHeight)
                        .background(AppColors.card, in: RoundedRectangle(cornerRadius: AppRadius.md)).overlay(RoundedRectangle(cornerRadius: AppRadius.md).stroke(AppColors.border))
                        .accessibilityIdentifier("checkin.code")
                    Spacer()
                    LoadingButton(title: "Check in", isLoading: viewModel.isSubmitting) { Task { _ = await viewModel.checkIn() } }
                        .disabled(viewModel.code.count != 4).accessibilityIdentifier("checkin.submit")
                }
            }
            .padding(AppSpacing.screenPadding).appScreenBackground()
        }
        .navigationTitle("Check-In").navigationBarTitleDisplayMode(.inline)
        .task { await viewModel.loadDetail(); focused = true }
    }
}

/// ACT-014 Attendance Confirmation.
struct AttendanceConfirmationView: View {
    @Environment(TabRouter.self) private var router
    @State var viewModel: AttendanceViewModel

    var body: some View {
        ActivityLoader(state: viewModel.detailState, retry: { Task { await viewModel.loadDetail() } }) { d in
            VStack(spacing: AppSpacing.lg) {
                Spacer()
                Image(systemName: "person.badge.clock").font(.system(size: 64)).foregroundStyle(AppColors.primary).accessibilityHidden(true)
                Text("Did you attend?").font(AppTypography.title).foregroundStyle(AppColors.textPrimary)
                Text(d.activity.title).font(AppTypography.headline).foregroundStyle(AppColors.textSecondary)
                if let e = viewModel.error { ErrorBanner(error: e) }
                Spacer()
                LoadingButton(title: "Yes, I was there", isLoading: viewModel.isSubmitting) {
                    Task { if await viewModel.confirm(attended: true) { router.path.removeLast(); router.push(.activityCompletion(id: d.activity.id)) } }
                }.accessibilityIdentifier("attendance.yes")
                Button("No, I couldn't make it") { Task { if await viewModel.confirm(attended: false) { router.path.removeLast() } } }
                    .buttonStyle(.appOutline).disabled(viewModel.isSubmitting).accessibilityIdentifier("attendance.no")
            }
            .padding(AppSpacing.screenPadding).appScreenBackground()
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
            VStack(spacing: AppSpacing.lg) {
                Spacer()
                Image(systemName: "party.popper.fill").font(.system(size: 72)).foregroundStyle(AppColors.primary).accessibilityHidden(true)
                Text("Thanks for coming!").font(AppTypography.largeTitle).foregroundStyle(AppColors.textPrimary)
                Text("You joined \(d.activity.title) with \(max(0, d.activity.attendeeCount - 1)) others.").font(AppTypography.body).foregroundStyle(AppColors.textSecondary).multilineTextAlignment(.center)
                Spacer()
                Button("Leave a review") { router.push(.writeReview(id: d.activity.id)) }.buttonStyle(.appPrimary).accessibilityIdentifier("completion.review")
                Button("Give private feedback") { router.push(.feedback(id: d.activity.id)) }.buttonStyle(.appSecondary)
                Button("Find more activities") { router.popToRoot() }.buttonStyle(.appOutline)
            }
            .padding(AppSpacing.screenPadding).appScreenBackground()
        }
        .navigationTitle("Activity Complete").navigationBarTitleDisplayMode(.inline)
        .task { await viewModel.loadDetail() }
    }
}
