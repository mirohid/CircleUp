import SwiftUI

/// Shared loading / error shell for screens that need an `ActivityDetail`.
struct ActivityLoader<Content: View>: View {
    let state: LoadState<ActivityDetail>
    var retry: () -> Void
    @ViewBuilder var content: (ActivityDetail) -> Content

    var body: some View {
        switch state {
        case .idle, .loading:
            VStack(spacing: AppSpacing.md) { SkeletonBlock(height: 160); SkeletonBlock(height: 24); SkeletonBlock(height: 16); SkeletonBlock(height: 16) }
                .padding(AppSpacing.screenPadding).frame(maxHeight: .infinity, alignment: .top).appScreenBackground()
        case .failed(let e): ErrorBanner(error: e, retry: retry).padding().frame(maxHeight: .infinity, alignment: .top).appScreenBackground()
        case .empty: EmptyStateView(icon: "questionmark.circle", title: "Activity not found", message: "It may have been removed.")
        case .loaded(let d): content(d)
        }
    }
}

extension ActivityDetail {
    var dateRangeText: String {
        let day = activity.startsAt.formatted(.dateTime.weekday(.wide).month(.wide).day())
        let from = activity.startsAt.formatted(date: .omitted, time: .shortened), to = endsAt.formatted(date: .omitted, time: .shortened)
        return "\(day) · \(from) – \(to)"
    }
}

/// Card that opens details on tap and offers a Quick Look preview (ACT-002) from its context menu.
struct ActivityCardLink: View {
    @Environment(TabRouter.self) private var router
    let activity: Activity
    var onSave: () -> Void
    @State private var preview = false

    var body: some View {
        Button { router.push(.activity(id: activity.id)) } label: { ActivityCardView(model: ActivityCardModel(activity), onSave: onSave) }
            .buttonStyle(.plain)
            .contextMenu { Button("Quick look", systemImage: "eye") { preview = true } }
            .sheet(isPresented: $preview) {
                ActivityPreviewView(activity: activity) { preview = false; router.push(.activity(id: activity.id)) }
                    .presentationDetents([.medium, .large])
            }
    }
}
