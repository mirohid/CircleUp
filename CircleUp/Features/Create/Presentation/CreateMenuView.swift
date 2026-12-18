import SwiftUI
import Foundation

/// CRT-001 Create Menu.
struct CreateMenuView: View {
    @Environment(AppContainer.self) private var container
    @Environment(TabRouter.self) private var router

    var body: some View {
        ScreenScaffold {
            Text("What do you want to create?").font(AppTypography.title).foregroundStyle(AppColors.textPrimary)
            option("Activity", "Host something and invite people nearby.", "calendar.badge.plus", "create.activity", .createActivity(FlowRef(container.makeActivityWizard())))
            option("Circle", "Start a community around a shared interest.", AppIcons.circles, "create.circle", .createCircle(FlowRef(container.makeCircleWizard())))
            option("Post", "Share an update with one of your Circles.", "square.and.pencil", "create.post", .createPost(circleID: nil))
            Button { router.push(.drafts) } label: { Label("Drafts", systemImage: "doc.text") }.buttonStyle(.appOutline).accessibilityIdentifier("create.drafts")
        }
        .navigationTitle("Create")
        #if DEBUG
        .task {
            // Dev hook: `-CUPush activity|circle|post|drafts` opens that screen from the menu.
            let args = ProcessInfo.processInfo.arguments
            guard let i = args.firstIndex(of: "-CUPush"), i + 1 < args.count, router.path.isEmpty else { return }
            switch args[i + 1] {
            case "activity": router.push(.createActivity(FlowRef(container.makeActivityWizard())))
            case "circle": router.push(.createCircle(FlowRef(container.makeCircleWizard())))
            case "post": router.push(.createPost(circleID: nil))
            case "drafts": router.push(.drafts)
            default: break
            }
        }
        #endif
    }

    private func option(_ title: LocalizedStringKey, _ text: LocalizedStringKey, _ icon: String, _ id: String, _ route: @autoclosure @escaping () -> Route) -> some View {
        Button { router.push(route()) } label: {
            HStack(spacing: AppSpacing.md) {
                Image(systemName: icon).font(.title2).foregroundStyle(AppColors.primary)
                    .frame(width: 56, height: 56).background(AppColors.primaryLight, in: RoundedRectangle(cornerRadius: AppRadius.md))
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(AppTypography.headline).foregroundStyle(AppColors.textPrimary)
                    Text(text).font(AppTypography.subheadline).foregroundStyle(AppColors.textSecondary).multilineTextAlignment(.leading)
                }
                Spacer(minLength: 0); Image(systemName: "chevron.right").foregroundStyle(AppColors.textSecondary)
            }.appCard()
        }
        .buttonStyle(.plain).accessibilityIdentifier("create.\(id)")
    }
}
