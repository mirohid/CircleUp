import SwiftUI

extension Date {
    /// "2 hours ago", updating with the locale.
    var relativeText: Text { Text(self, format: .relative(presentation: .named)) }
}

/// Stack of placeholder blocks shown while a list or detail loads.
struct SkeletonList: View {
    var count: Int = 4
    var height: CGFloat = 72
    /// Optional taller first block (cover image / header).
    var headerHeight: CGFloat? = nil
    var body: some View {
        VStack(spacing: AppSpacing.md) {
            if let headerHeight { SkeletonBlock(height: headerHeight) }
            ForEach(0..<count, id: \.self) { _ in SkeletonBlock(height: height) }
        }
        .padding(AppSpacing.screenPadding).frame(maxHeight: .infinity, alignment: .top)
        .accessibilityElement().accessibilityLabel("Loading")
    }
}

/// Full-screen failure with retry, pinned to the top like the skeleton it replaces.
struct LoadFailureView: View {
    let error: AppError
    var retry: () -> Void
    var body: some View { ErrorBanner(error: error, retry: retry).padding().frame(maxHeight: .infinity, alignment: .top) }
}

/// Generic wrapper for screens driven by a `LoadState`: skeleton / failure / empty / content.
struct LoadStateContent<Value: Sendable, Content: View>: View {
    let state: LoadState<Value>
    var emptyIcon: String
    var emptyTitle: LocalizedStringKey
    var emptyMessage: LocalizedStringKey
    var skeletonCount = 4
    var skeletonHeight: CGFloat = 72
    var skeletonHeader: CGFloat? = nil
    var retry: () -> Void
    @ViewBuilder var content: (Value) -> Content

    var body: some View {
        switch state {
        case .idle, .loading: SkeletonList(count: skeletonCount, height: skeletonHeight, headerHeight: skeletonHeader)
        case .failed(let e): LoadFailureView(error: e, retry: retry)
        case .empty: EmptyStateView(icon: emptyIcon, title: emptyTitle, message: emptyMessage)
        case .loaded(let v): content(v)
        }
    }
}

/// Section heading with an optional trailing action ("See all").
struct SectionHeader: View {
    enum Size { case large, regular }
    let title: String
    var size: Size = .large
    var actionTitle: LocalizedStringKey? = nil
    var actionIdentifier: String = ""
    var action: (() -> Void)? = nil

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            if size == .large { Text(title).appSectionTitle() } else { Text(title).appHeadline().accessibilityAddTraits(.isHeader) }
            Spacer()
            if let actionTitle, let action {
                Button(actionTitle, action: action).font(AppTypography.subheadline.weight(.semibold)).accessibilityIdentifier(actionIdentifier)
            }
        }
    }
}

/// Tappable row with icon tile, title, optional subtitle and badge. Used inside grouped cards.
struct SectionLink: View {
    let title: LocalizedStringKey
    var subtitle: LocalizedStringKey? = nil
    let icon: String
    var badge: Int = 0
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: AppSpacing.md) {
                IconTile(systemName: icon, size: 36)
                VStack(alignment: .leading, spacing: 0) {
                    Text(title).appHeadline()
                    if let subtitle { Text(subtitle).appCaption() }
                }
                Spacer()
                CountBadge(count: badge)
                DisclosureChevron()
            }.frame(minHeight: 48).contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
}

/// Card row that navigates somewhere: large icon tile, title, supporting lines and a chevron.
struct NavigationCard<Detail: View>: View {
    let icon: String
    let title: String
    var iconSize: CGFloat = 56
    var showsChevron = true
    let action: () -> Void
    @ViewBuilder var detail: Detail

    var body: some View {
        Button(action: action) {
            HStack(spacing: AppSpacing.md) {
                IconTile(systemName: icon, size: iconSize)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).appHeadline().multilineTextAlignment(.leading)
                    detail
                }
                Spacer(minLength: 0)
                if showsChevron { DisclosureChevron() }
            }.appCard()
        }.buttonStyle(.plain)
    }
}

/// Key/value line for summaries and account details.
struct DetailRow: View {
    let label: LocalizedStringKey
    let value: String
    var body: some View {
        HStack(alignment: .top) {
            Text(label).foregroundStyle(AppColors.textSecondary)
            Spacer()
            Text(value).foregroundStyle(AppColors.textPrimary).multilineTextAlignment(.trailing)
        }
        .font(AppTypography.subheadline)
        .accessibilityElement(children: .combine)
    }
}

/// Wrapping layout for chips.
struct FlowLayout: Layout {
    var spacing: CGFloat = 8
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxW = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, rowH: CGFloat = 0, width: CGFloat = 0
        for s in subviews {
            let size = s.sizeThatFits(.unspecified)
            if x + size.width > maxW, x > 0 { y += rowH + spacing; x = 0; rowH = 0 }
            x += size.width + spacing; rowH = max(rowH, size.height); width = max(width, x - spacing)
        }
        return CGSize(width: width, height: y + rowH)
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, rowH: CGFloat = 0
        for s in subviews {
            let size = s.sizeThatFits(.unspecified)
            if x + size.width > bounds.maxX, x > bounds.minX { y += rowH + spacing; x = bounds.minX; rowH = 0 }
            s.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size)); x += size.width + spacing; rowH = max(rowH, size.height)
        }
    }
}

/// Wrapping row of read-only tags (interests).
struct InterestChips: View {
    let names: [String]
    var body: some View {
        FlowLayout(spacing: AppSpacing.xs) {
            ForEach(names, id: \.self) { TagPill($0, size: .regular) }
        }
    }
}

/// Centred icon + title + message with actions pinned to the bottom.
/// Used for confirmations, results, prompts and "are you sure" screens.
struct StatusScreen<Extra: View, Actions: View>: View {
    let icon: String
    var tint: Color = AppColors.primary
    let title: LocalizedStringKey
    var message: LocalizedStringKey? = nil
    /// Large-title weight for celebratory or high-stakes screens.
    var prominent = false
    var iconSize: CGFloat = 72
    /// Shows the icon inside a tinted circle (permission prompts, intros).
    var hero = false
    @ViewBuilder var extra: Extra
    @ViewBuilder var actions: Actions

    var body: some View {
        VStack(spacing: AppSpacing.lg) {
            Spacer(minLength: 0)
            if hero { HeroIcon(systemName: icon, diameter: iconSize * 2.2, tint: tint) }
            else { Image(systemName: icon).font(.system(size: iconSize)).foregroundStyle(tint).accessibilityHidden(true) }
            Group { if prominent { Text(title).appScreenTitle() } else { Text(title).appSectionTitle() } }.multilineTextAlignment(.center)
            if let message { Text(message).appBodySecondary().multilineTextAlignment(.center) }
            extra
            Spacer(minLength: 0)
            actions
        }
        .padding(AppSpacing.screenPadding)
        .readableWidth()
        .appScreenBackground()
    }
}

extension StatusScreen where Extra == EmptyView {
    init(icon: String, tint: Color = AppColors.primary, title: LocalizedStringKey, message: LocalizedStringKey? = nil,
         prominent: Bool = false, iconSize: CGFloat = 72, hero: Bool = false, @ViewBuilder actions: () -> Actions) {
        self.init(icon: icon, tint: tint, title: title, message: message, prominent: prominent, iconSize: iconSize, hero: hero, extra: { EmptyView() }, actions: actions)
    }
}

/// Footer for paged lists: spinner while the next page loads, retry when it failed.
struct LoadMoreFooter: View {
    let isLoading: Bool
    let failed: Bool
    var retry: () -> Void
    var body: some View {
        if isLoading { ProgressView().frame(maxWidth: .infinity).padding() }
        else if failed {
            Button("Couldn't load more. Tap to retry", action: retry)
                .font(AppTypography.subheadline).frame(maxWidth: .infinity, minHeight: 44).accessibilityIdentifier("list.retryMore")
        }
    }
}

/// Brief confirmation pinned to the top of a screen ("Draft saved"). Shows each time `trigger` changes, then hides itself.
private struct ToastModifier<Trigger: Equatable>: ViewModifier {
    let message: LocalizedStringKey
    let icon: String
    let trigger: Trigger?
    let duration: Duration
    @State private var visible = false

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .top) {
                if visible {
                    Label(message, systemImage: icon).font(AppTypography.caption).padding(AppSpacing.xs).appGlass(in: Capsule())
                        .padding(.top, AppSpacing.xs).transition(.move(edge: .top).combined(with: .opacity))
                        .accessibilityAddTraits(.isStaticText)
                }
            }
            .animation(.easeInOut(duration: 0.2), value: visible)
            .task(id: trigger) {
                guard trigger != nil else { return }
                visible = true
                try? await Task.sleep(for: duration)
                if !Task.isCancelled { visible = false }
            }
    }
}

extension View {
    func appToast<Trigger: Equatable>(_ message: LocalizedStringKey, icon: String = AppIcons.check, trigger: Trigger?, duration: Duration = .seconds(2)) -> some View {
        modifier(ToastModifier(message: message, icon: icon, trigger: trigger, duration: duration))
    }
}

/// "By continuing you agree…" with tappable links when the URLs are configured.
struct LegalNotice: View {
    let termsURL: URL?
    let privacyURL: URL?

    /// Markdown for the notice; plain words where a link isn't configured.
    nonisolated static func markdown(termsURL: URL?, privacyURL: URL?) -> String {
        let terms = termsURL.map { "[Terms](\($0.absoluteString))" } ?? "Terms"
        let privacy = privacyURL.map { "[Privacy Policy](\($0.absoluteString))" } ?? "Privacy Policy"
        return "By continuing you agree to the \(terms) and \(privacy)."
    }

    var body: some View {
        Text(.init(Self.markdown(termsURL: termsURL, privacyURL: privacyURL))).appCaption().tint(AppColors.primary)
            .accessibilityIdentifier("legal.notice")
    }
}
