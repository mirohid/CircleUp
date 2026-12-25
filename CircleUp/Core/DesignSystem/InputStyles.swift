import SwiftUI

/// Labelled text field with validation message. Secure variant supports reveal toggle.
struct AppTextField: View {
    let title: LocalizedStringKey
    @Binding var text: String
    var icon: String? = nil
    var isSecure = false
    var error: String? = nil
    var contentType: UITextContentType? = nil
    var keyboard: UIKeyboardType = .default
    var identifier: String = ""
    /// Defaults suit emails, usernames and passwords. Use `.words` for names and `.sentences` for free text.
    var capitalization: TextInputAutocapitalization = .never
    var autocorrection = false
    @State private var revealed = false
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.xxs) {
            Text(title).appFieldLabel()
            HStack(spacing: AppSpacing.xs) {
                if let icon { Image(systemName: icon).foregroundStyle(AppColors.textSecondary).accessibilityHidden(true) }
                field
                if isSecure {
                    Button { revealed.toggle() } label: {
                        Image(systemName: revealed ? AppIcons.eyeSlash : AppIcons.eye).foregroundStyle(AppColors.textSecondary)
                    }
                    .accessibilityLabel(revealed ? "Hide password" : "Show password")
                }
            }
            .padding(.horizontal, AppSpacing.md)
            .frame(minHeight: AppSpacing.inputHeight)
            .appInputBox(isError: error != nil, isFocused: focused)
            if let error { FieldErrorText(message: error).accessibilityIdentifier("\(identifier).error") }
        }
    }

    @ViewBuilder private var field: some View {
        Group {
            if isSecure && !revealed { SecureField(title, text: $text) } else { TextField(title, text: $text) }
        }
        .textContentType(contentType)
        .keyboardType(keyboard)
        .textInputAutocapitalization(isSecure ? .never : capitalization)
        .autocorrectionDisabled(isSecure || !autocorrection)
        .focused($focused)
        .accessibilityIdentifier(identifier)
    }
}
