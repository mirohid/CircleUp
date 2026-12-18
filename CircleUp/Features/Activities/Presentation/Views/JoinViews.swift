import SwiftUI

/// ACT-003 Join Confirmation.
struct JoinConfirmationView: View {
    @Environment(TabRouter.self) private var router
    @State var viewModel: JoinViewModel

    var body: some View {
        ActivityLoader(state: viewModel.detailState, retry: { Task { await viewModel.loadDetail() } }) { d in
            ScreenScaffold {
                Text(d.activity.isFull ? "Join the waitlist" : d.requiresApproval ? "Request to join" : "Confirm your spot")
                    .font(AppTypography.largeTitle).foregroundStyle(AppColors.textPrimary)
                VStack(alignment: .leading, spacing: AppSpacing.xs) {
                    Text(d.activity.title).font(AppTypography.headline)
                    Label(d.dateRangeText, systemImage: "calendar"); Label(d.activity.locationName, systemImage: AppIcons.location)
                    Label(d.activity.priceText ?? String(localized: "Free"), systemImage: "ticket")
                }
                .font(AppTypography.subheadline).foregroundStyle(AppColors.textSecondary).frame(maxWidth: .infinity, alignment: .leading).appCard()
                if d.activity.isFull { note("This activity is full. You'll be added to the waitlist and notified if a spot opens.") }
                else if d.requiresApproval { note("The host reviews each request. You'll hear back soon.") }
                if let e = viewModel.error { ErrorBanner(error: e) }
                if d.requiresApproval || d.activity.isFull {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Message to the host (optional)").font(AppTypography.subheadline.weight(.medium))
                        TextField("Introduce yourself", text: $viewModel.message, axis: .vertical).lineLimit(3...5).padding(AppSpacing.sm)
                            .background(AppColors.card, in: RoundedRectangle(cornerRadius: AppRadius.md)).overlay(RoundedRectangle(cornerRadius: AppRadius.md).stroke(AppColors.border))
                            .accessibilityIdentifier("join.message")
                        Text("\(viewModel.message.count)/300").font(AppTypography.caption).foregroundStyle(viewModel.message.count > 300 ? AppColors.error : AppColors.textSecondary)
                    }
                }
                Toggle(isOn: $viewModel.agreedToRules) { Text("I agree to the ground rules and community guidelines.").font(AppTypography.subheadline) }
                    .tint(AppColors.primary).accessibilityIdentifier("join.agree")
                LoadingButton(title: d.activity.isFull ? "Join waitlist" : d.requiresApproval ? "Send request" : "Join activity", isLoading: viewModel.isSubmitting) {
                    Task {
                        guard let status = await viewModel.join() else { return }
                        router.path.removeLast()                  // leave the confirmation screen
                        if status != .joined { router.push(.joinStatus(id: d.activity.id)) }
                    }
                }
                .disabled(!viewModel.canSubmit).accessibilityIdentifier("join.submit")
            }
        }
        .navigationTitle("Join").navigationBarTitleDisplayMode(.inline)
        .task { await viewModel.loadDetail() }
    }
    private func note(_ t: LocalizedStringKey) -> some View {
        Label(t, systemImage: "info.circle").font(AppTypography.subheadline).foregroundStyle(AppColors.textSecondary)
    }
}

/// ACT-004 Join Request Status.
struct JoinStatusView: View {
    @Environment(TabRouter.self) private var router
    @State var viewModel: JoinViewModel

    var body: some View {
        ActivityLoader(state: viewModel.detailState, retry: { Task { await viewModel.loadDetail() } }) { d in
            VStack(spacing: AppSpacing.lg) {
                Spacer()
                let (icon, tint, title, text) = content(d)
                Image(systemName: icon).font(.system(size: 72)).foregroundStyle(tint).accessibilityHidden(true)
                Text(title).font(AppTypography.title).foregroundStyle(AppColors.textPrimary)
                Text(text).font(AppTypography.body).foregroundStyle(AppColors.textSecondary).multilineTextAlignment(.center)
                if let e = viewModel.error { ErrorBanner(error: e) }
                Spacer()
                if d.myStatus == .requested || d.myStatus == .waitlisted {
                    LoadingButton(title: d.myStatus == .requested ? "Withdraw request" : "Leave waitlist", isLoading: viewModel.isSubmitting) {
                        Task { if await viewModel.withdraw() { router.path.removeLast() } }
                    }.accessibilityIdentifier("status.withdraw")
                }
                Button("Back to activity") { router.path.removeLast() }.buttonStyle(.appOutline)
            }
            .padding(AppSpacing.screenPadding).appScreenBackground()
        }
        .navigationTitle("Request Status").navigationBarTitleDisplayMode(.inline)
        .task { await viewModel.loadDetail() }
    }

    private func content(_ d: ActivityDetail) -> (String, Color, LocalizedStringKey, LocalizedStringKey) {
        switch d.myStatus {
        case .requested: ("hourglass", AppColors.warning, "Request sent", "Waiting for \(d.host.name) to review your request.")
        case .waitlisted: ("list.number", AppColors.warning, "You're on the waitlist", "We'll notify you if a spot opens up.")
        case .joined: (AppIcons.check, AppColors.success, "You're in!", "You're going to \(d.activity.title).")
        case .declined: ("xmark.circle.fill", AppColors.error, "Request declined", "The host couldn't accept your request this time.")
        default: ("questionmark.circle", AppColors.textSecondary, "No active request", "You haven't requested to join this activity.")
        }
    }
}

/// ACT-012 Cancellation: hosts cancel the activity; attendees cancel their spot.
struct CancellationView: View {
    @Environment(TabRouter.self) private var router
    @State var viewModel: CancellationViewModel
    @State private var confirm = false

    var body: some View {
        ActivityLoader(state: viewModel.detailState, retry: { Task { await viewModel.loadDetail() } }) { d in
            ScreenScaffold {
                Text(d.isHost ? "Cancel this activity?" : "Cancel your spot?").font(AppTypography.largeTitle).foregroundStyle(AppColors.textPrimary)
                Text(d.isHost ? "All \(d.activity.attendeeCount) attendees will be notified. This can't be undone."
                              : "Your spot will be released for others. You can rejoin later if there's room.")
                    .font(AppTypography.body).foregroundStyle(AppColors.textSecondary)
                if let e = viewModel.error { ErrorBanner(error: e) }
                if d.isHost {
                    TextField("Reason for cancelling", text: $viewModel.reason, axis: .vertical).lineLimit(3...5).padding(AppSpacing.sm)
                        .background(AppColors.card, in: RoundedRectangle(cornerRadius: AppRadius.md)).overlay(RoundedRectangle(cornerRadius: AppRadius.md).stroke(AppColors.border))
                        .accessibilityIdentifier("cancel.reason")
                }
                Button(d.isHost ? "Cancel activity" : "Cancel my spot", role: .destructive) { confirm = true }
                    .buttonStyle(.appPrimary).tint(AppColors.error).disabled(viewModel.isSubmitting).accessibilityIdentifier("cancel.submit")
                Button("Keep it") { router.path.removeLast() }.buttonStyle(.appOutline)
            }
            .confirmationDialog("Are you sure?", isPresented: $confirm, titleVisibility: .visible) {
                Button(d.isHost ? "Cancel activity" : "Cancel my spot", role: .destructive) { Task { if await viewModel.confirm() { router.path.removeLast() } } }
            }
        }
        .navigationTitle("Cancellation").navigationBarTitleDisplayMode(.inline)
        .task { await viewModel.loadDetail() }
    }
}

/// ACT-016 Report Activity.
struct ReportActivityView: View {
    @Environment(TabRouter.self) private var router
    @State var viewModel: ReportActivityViewModel
    @State private var sent = false

    var body: some View {
        if sent {
            VStack(spacing: AppSpacing.lg) {
                Spacer(); Image(systemName: AppIcons.check).font(.system(size: 72)).foregroundStyle(AppColors.success)
                Text("Thanks for letting us know").font(AppTypography.title).foregroundStyle(AppColors.textPrimary)
                Text("Our team will review this activity. Your report is confidential.").font(AppTypography.body).foregroundStyle(AppColors.textSecondary).multilineTextAlignment(.center)
                Spacer(); Button("Done") { router.path.removeLast() }.buttonStyle(.appPrimary)
            }.padding(AppSpacing.screenPadding).appScreenBackground().navigationBarBackButtonHidden()
        } else {
            ScreenScaffold {
                Text("Report activity").font(AppTypography.largeTitle).foregroundStyle(AppColors.textPrimary)
                Text("What's wrong with this activity?").font(AppTypography.body).foregroundStyle(AppColors.textSecondary)
                if let e = viewModel.error { ErrorBanner(error: e) }
                VStack(spacing: 0) {
                    ForEach(ReportReason.allCases) { r in
                        Button { viewModel.reason = r } label: {
                            HStack { Text(r.name).foregroundStyle(AppColors.textPrimary); Spacer()
                                Image(systemName: viewModel.reason == r ? "largecircle.fill.circle" : "circle").foregroundStyle(AppColors.primary) }
                                .padding(AppSpacing.md).frame(minHeight: 48)
                        }
                        .accessibilityAddTraits(viewModel.reason == r ? .isSelected : []).accessibilityIdentifier("report.\(r.rawValue)")
                        if r != ReportReason.allCases.last { Divider() }
                    }
                }.background(AppColors.card, in: RoundedRectangle(cornerRadius: AppRadius.lg)).overlay(RoundedRectangle(cornerRadius: AppRadius.lg).stroke(AppColors.border))
                TextField("Add details (optional)", text: $viewModel.details, axis: .vertical).lineLimit(3...6).padding(AppSpacing.sm)
                    .background(AppColors.card, in: RoundedRectangle(cornerRadius: AppRadius.md)).overlay(RoundedRectangle(cornerRadius: AppRadius.md).stroke(AppColors.border))
                LoadingButton(title: "Submit report", isLoading: viewModel.isSubmitting) { Task { sent = await viewModel.submit() } }
                    .disabled(viewModel.reason == nil).accessibilityIdentifier("report.submit")
            }
            .navigationTitle("Report").navigationBarTitleDisplayMode(.inline)
        }
    }
}
