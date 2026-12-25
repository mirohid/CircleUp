import SwiftUI

struct ConnectionBadge: View {
    let state: ConnectionState
    var body: some View {
        switch state {
        case .connected: Label("Connected", systemImage: "checkmark").font(AppTypography.caption.weight(.semibold)).foregroundStyle(AppColors.success)
        case .requestSent: Label("Requested", systemImage: "hourglass").appCaption()
        case .requestReceived: Label("Wants to connect", systemImage: "person.badge.plus").font(AppTypography.caption.weight(.semibold)).foregroundStyle(AppColors.primary)
        case .isSelf, .none: EmptyView()
        }
    }
}

/// Tappable person row used by every People list.
struct PersonRow: View {
    @Environment(TabRouter.self) private var router
    let person: PersonSummary
    var showMutuals = true

    var body: some View {
        Button { router.push(.user(id: person.id)) } label: {
            HStack(spacing: AppSpacing.sm) {
                AvatarCircle(name: person.name, size: 48)
                VStack(alignment: .leading, spacing: 2) {
                    Text(person.name).appHeadline()
                    Text(person.headline).appCaption().lineLimit(1)
                    HStack(spacing: AppSpacing.xs) {
                        if showMutuals, person.mutualCount > 0 { Text("\(person.mutualCount) mutual").appCaption() }
                        ConnectionBadge(state: person.connection)
                    }
                }
                Spacer(minLength: 0)
            }.frame(minHeight: 56).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityIdentifier("person.\(person.id)")
    }
}

/// Paged list of people with the shared loading / empty / error handling.
struct PeopleListBody: View {
    let state: LoadState<[PersonSummary]>
    let visible: [PersonSummary]
    var emptyTitle: LocalizedStringKey
    var emptyMessage: LocalizedStringKey
    var emptyIcon = "person.2"
    var showMutuals = true
    var error: AppError?
    var retry: () -> Void
    var loadMore: () -> Void = {}
    var swipe: ((PersonSummary) -> AnyView)? = nil

    var body: some View {
        LoadStateContent(state: state, emptyIcon: emptyIcon, emptyTitle: emptyTitle, emptyMessage: emptyMessage, retry: retry) { _ in
            AppList {
                if let error { ErrorBanner(error: error).listRowBackground(Color.clear) }
                if visible.isEmpty { Text("No matches").foregroundStyle(AppColors.textSecondary).listRowBackground(Color.clear) }
                ForEach(visible) { p in
                    Group {
                        if let swipe { PersonRow(person: p, showMutuals: showMutuals).swipeActions { swipe(p) } } else { PersonRow(person: p, showMutuals: showMutuals) }
                    }.onAppear { if p.id == visible.last?.id { loadMore() } }
                }
            }
        }
    }
}
