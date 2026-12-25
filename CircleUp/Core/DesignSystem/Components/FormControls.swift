import SwiftUI

/// Validation message under a control. Renders nothing when there is no message.
struct FieldErrorText: View {
    let message: String?
    var body: some View { if let message { Text(message).font(AppTypography.caption).foregroundStyle(AppColors.error) } }
}

/// "12/300" counter that turns red past the limit.
struct CharacterCount: View {
    let count: Int
    let limit: Int
    var body: some View {
        Text("\(count)/\(limit)").font(AppTypography.caption).foregroundStyle(count > limit ? AppColors.error : AppColors.textSecondary)
            .accessibilityLabel("\(count) of \(limit) characters")
    }
}

/// Multi-line text input with optional label, placeholder, counter and validation message.
struct FormTextArea: View {
    var title: LocalizedStringKey? = nil
    var placeholder: LocalizedStringKey? = nil
    @Binding var text: String
    var limit: Int? = nil
    var error: String? = nil
    var lines: ClosedRange<Int> = 3...8
    var identifier: String = ""
    @FocusState private var focused: Bool

    init(title: LocalizedStringKey? = nil, placeholder: LocalizedStringKey? = nil, text: Binding<String>, limit: Int? = nil,
         error: String? = nil, lines: ClosedRange<Int> = 3...8, identifier: String = "") {
        self.title = title; self.placeholder = placeholder; _text = text; self.limit = limit; self.error = error; self.lines = lines; self.identifier = identifier
    }

    var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.xxs) {
            if let title { Text(title).appFieldLabel() }
            TextField(placeholder ?? title ?? "", text: $text, axis: .vertical).lineLimit(lines).focused($focused).padding(AppSpacing.sm)
                .appInputBox(isError: error != nil || isOverLimit, isFocused: focused)
                .accessibilityIdentifier(identifier)
            if error != nil || limit != nil {
                HStack { FieldErrorText(message: error); Spacer(); if let limit { CharacterCount(count: text.count, limit: limit) } }
            }
        }
    }

    private var isOverLimit: Bool { limit.map { text.count > $0 } ?? false }
}

/// Large centred numeric code input (email OTP, host check-in code).
struct CodeField: View {
    @Binding var code: String
    let length: Int
    var isError = false
    var identifier: String = ""
    var contentType: UITextContentType? = nil
    @FocusState private var focused: Bool

    /// Keeps digits only and caps the length; view models apply the same rule to their stored value.
    nonisolated static func sanitize(_ raw: String, length: Int) -> String { String(raw.filter(\.isNumber).prefix(max(length, 0))) }

    var body: some View {
        TextField(String(repeating: "0", count: length), text: $code)
            .keyboardType(.numberPad).textContentType(contentType).focused($focused)
            .font(.system(.largeTitle, design: .monospaced).weight(.semibold)).multilineTextAlignment(.center)
            .frame(minHeight: AppSpacing.inputHeight)
            .appInputBox(isError: isError, isFocused: focused)
            .accessibilityLabel("\(length)-digit code")
            .accessibilityIdentifier(identifier)
            .onAppear { focused = true }
    }
}

/// Toggle with a title and optional explanation.
struct ToggleRow: View {
    let title: LocalizedStringKey
    var subtitle: LocalizedStringKey? = nil
    @Binding var isOn: Bool
    var identifier: String = ""
    var body: some View {
        Toggle(isOn: $isOn) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(AppTypography.body).foregroundStyle(AppColors.textPrimary)
                if let subtitle { Text(subtitle).appCaption() }
            }
        }.tint(AppColors.primary).accessibilityIdentifier(identifier)
    }
}

/// Pill that can be switched on and off: categories, interests, feedback tags.
struct SelectableChip: View {
    let title: String
    var systemImage: String? = nil
    let isSelected: Bool
    var fillsWidth = false
    var shape: ChipShape = .capsule
    /// Idle chips use the brand tint instead of a bordered card (navigation shortcuts rather than form choices).
    var tinted = false
    let action: () -> Void

    enum ChipShape { case capsule, rounded }

    var body: some View {
        Button(action: action) {
            Group {
                if let systemImage { Label(title, systemImage: systemImage) } else { Text(title) }
            }
            .font(AppTypography.subheadline.weight(.medium)).lineLimit(1)
            .padding(.horizontal, AppSpacing.md)
            .frame(maxWidth: fillsWidth ? .infinity : nil, minHeight: 44)
            .foregroundStyle(isSelected ? AppColors.onPrimary : (tinted ? AppColors.primary : AppColors.textPrimary))
            .background(isSelected ? AppColors.primary : (tinted ? AppColors.primaryLight : AppColors.card), in: chipShape)
            .overlay(chipShape.stroke(isSelected || tinted ? Color.clear : AppColors.border, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var chipShape: AnyShape { shape == .capsule ? AnyShape(Capsule()) : AnyShape(RoundedRectangle(cornerRadius: AppRadius.md)) }
}

/// Single-choice list in a card (radio buttons).
struct OptionList<Option: Identifiable & Equatable>: View {
    let options: [Option]
    @Binding var selection: Option?
    let title: (Option) -> String
    /// Prefix for each row's accessibility identifier, followed by `identifier(option)`.
    var identifierPrefix: String = "option"
    var identifier: (Option) -> String = { "\($0.id)" }

    var body: some View {
        VStack(spacing: 0) {
            ForEach(options) { option in
                let on = selection == option
                Button { selection = option } label: {
                    HStack {
                        Text(title(option)).foregroundStyle(AppColors.textPrimary).multilineTextAlignment(.leading)
                        Spacer()
                        Image(systemName: on ? "largecircle.fill.circle" : "circle").foregroundStyle(AppColors.primary)
                    }
                    .padding(AppSpacing.md).frame(minHeight: 48).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
                .accessibilityIdentifier("\(identifierPrefix).\(identifier(option))")
                if option != options.last { Divider() }
            }
        }
        .appGroupedCard()
    }
}

/// Progress bar for multi-step flows.
struct StepIndicator: View {
    let step: Int
    var total: Int = 3
    var body: some View {
        HStack(spacing: 6) {
            ForEach(1...max(total, 1), id: \.self) { Capsule().fill($0 <= step ? AppColors.primary : AppColors.border).frame(height: 4) }
        }
        .accessibilityElement().accessibilityLabel("Step \(step) of \(total)")
    }
}
