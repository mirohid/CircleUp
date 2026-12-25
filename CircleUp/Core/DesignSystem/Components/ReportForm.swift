import SwiftUI

/// Reason picker + optional details + submit. One form for reporting activities, people and Circle content.
struct ReportForm<Extra: View>: View {
    let title: LocalizedStringKey
    var prompt: LocalizedStringKey? = nil
    @Binding var reason: ReportReason?
    @Binding var details: String
    var error: AppError?
    var isSubmitting: Bool
    /// Prefix for accessibility identifiers: `<prefix>.<reason>`, `<prefix>.details`, `<prefix>.submit`.
    var identifierPrefix: String
    @ViewBuilder var extra: Extra
    var submit: () -> Void

    nonisolated static var detailsLimit: Int { 500 }

    var body: some View {
        ScreenScaffold {
            Text(title).appScreenTitle()
            if let prompt { Text(prompt).appBodySecondary() }
            if let error { ErrorBanner(error: error) }
            OptionList(options: ReportReason.allCases, selection: $reason, title: \.name, identifierPrefix: identifierPrefix, identifier: \.rawValue)
            FormTextArea(title: "Details (optional)", placeholder: "What happened?", text: $details, limit: Self.detailsLimit, lines: 3...6, identifier: "\(identifierPrefix).details")
            extra
            LoadingButton(title: "Submit report", isLoading: isSubmitting, action: submit)
                .disabled(reason == nil || details.count > Self.detailsLimit)
                .accessibilityIdentifier("\(identifierPrefix).submit")
        }
        .navigationTitle("Report").navigationBarTitleDisplayMode(.inline)
    }
}

extension ReportForm where Extra == EmptyView {
    init(title: LocalizedStringKey, prompt: LocalizedStringKey? = nil, reason: Binding<ReportReason?>, details: Binding<String>,
         error: AppError?, isSubmitting: Bool, identifierPrefix: String, submit: @escaping () -> Void) {
        self.init(title: title, prompt: prompt, reason: reason, details: details, error: error, isSubmitting: isSubmitting,
                  identifierPrefix: identifierPrefix, extra: { EmptyView() }, submit: submit)
    }
}

/// Confirmation shown after any report is filed.
struct ReportSentView: View {
    let message: LocalizedStringKey
    var identifierPrefix: String
    var done: () -> Void
    var body: some View {
        StatusScreen(icon: AppIcons.check, tint: AppColors.success, title: "Thanks for letting us know", message: message) {
            Button("Done", action: done).buttonStyle(.appPrimary).accessibilityIdentifier("\(identifierPrefix).done")
        }
        .navigationBarBackButtonHidden()
    }
}
