import SwiftUI

/// ACT-003 Join Confirmation.
struct JoinConfirmationView: View {
    @Environment(TabRouter.self) private var router
    @State var viewModel: JoinViewModel

    var body: some View {
        ActivityLoader(state: viewModel.detailState, retry: { Task { await viewModel.loadDetail() } }) { d in
            ScreenScaffold {
                Text(d.activity.isFull ? "Join the waitlist" : d.requiresApproval ? "Request to join" : "Confirm your spot")
                    .appScreenTitle()
                VStack(alignment: .leading, spacing: AppSpacing.xs) {
                    Text(d.activity.title).font(AppTypography.headline)
                    Label(d.dateRangeText, systemImage: "calendar"); Label(d.activity.locationName, systemImage: AppIcons.location)
                    Label(d.activity.priceText ?? String(localized: "Free"), systemImage: "ticket")
                }
                .appSubheadSecondary().frame(maxWidth: .infinity, alignment: .leading).appCard()
                if d.activity.isFull { note("This activity is full. You'll be added to the waitlist and notified if a spot opens.") }
                else if d.requiresApproval { note("The host reviews each request. You'll hear back soon.") }
                if let e = viewModel.error { ErrorBanner(error: e) }
                if d.requiresApproval || d.activity.isFull {
                    FormTextArea(title: "Message to the host (optional)", placeholder: "Introduce yourself", text: $viewModel.message,
                                 limit: 300, lines: 3...5, identifier: "join.message")
                }
                ToggleRow(title: "I agree to the ground rules and community guidelines.", isOn: $viewModel.agreedToRules, identifier: "join.agree")
                LoadingButton(title: d.activity.isFull ? "Join waitlist" : d.requiresApproval ? "Send request" : "Join activity", isLoading: viewModel.isSubmitting) {
                    Task {
                        guard let status = await viewModel.join() else { return }
                        if status == .joined { router.pop() } else { router.replaceTop(with: .joinStatus(id: d.activity.id)) }
                    }
                }
                .disabled(!viewModel.canSubmit).accessibilityIdentifier("join.submit")
            }
        }
        .navigationTitle("Join").navigationBarTitleDisplayMode(.inline)
        .task { await viewModel.loadDetail() }
    }
    private func note(_ t: LocalizedStringKey) -> some View {
        Label(t, systemImage: "info.circle").appSubheadSecondary()
    }
}

/// ACT-004 Join Request Status.
struct JoinStatusView: View {
    @Environment(TabRouter.self) private var router
    @State var viewModel: JoinViewModel

    var body: some View {
        ActivityLoader(state: viewModel.detailState, retry: { Task { await viewModel.loadDetail() } }) { d in
            let (icon, tint, title, text) = content(d)
            StatusScreen(icon: icon, tint: tint, title: title, message: text) {
                if let e = viewModel.error { ErrorBanner(error: e) }
            } actions: {
                if d.myStatus == .requested || d.myStatus == .waitlisted {
                    LoadingButton(title: d.myStatus == .requested ? "Withdraw request" : "Leave waitlist", isLoading: viewModel.isSubmitting) {
                        Task { if await viewModel.withdraw() { router.pop() } }
                    }.accessibilityIdentifier("status.withdraw")
                }
                Button("Back to activity") { router.pop() }.buttonStyle(.appOutline)
            }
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
                Text(d.isHost ? "Cancel this activity?" : "Cancel your spot?").appScreenTitle()
                Text(d.isHost ? "All \(d.activity.attendeeCount) attendees will be notified. This can't be undone."
                              : "Your spot will be released for others. You can rejoin later if there's room.")
                    .appBodySecondary()
                if let e = viewModel.error { ErrorBanner(error: e) }
                if d.isHost {
                    FormTextArea(placeholder: "Reason for cancelling", text: $viewModel.reason, lines: 3...5, identifier: "cancel.reason")
                }
                Button(d.isHost ? "Cancel activity" : "Cancel my spot", role: .destructive) { confirm = true }
                    .buttonStyle(.appDestructive).disabled(viewModel.isSubmitting).accessibilityIdentifier("cancel.submit")
                Button("Keep it") { router.pop() }.buttonStyle(.appOutline)
            }
            .confirmationDialog("Are you sure?", isPresented: $confirm, titleVisibility: .visible) {
                Button(d.isHost ? "Cancel activity" : "Cancel my spot", role: .destructive) { Task { if await viewModel.confirm() { router.pop() } } }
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
            ReportSentView(message: "Our team will review this activity. Your report is confidential.", identifierPrefix: "report") { router.pop() }
        } else {
            ReportForm(title: "Report activity", prompt: "What's wrong with this activity?", reason: $viewModel.reason, details: $viewModel.details, error: viewModel.error,
                       isSubmitting: viewModel.isSubmitting, identifierPrefix: "report") { Task { sent = await viewModel.submit() } }
        }
    }
}
