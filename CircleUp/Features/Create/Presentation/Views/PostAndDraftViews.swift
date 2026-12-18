import SwiftUI
import PhotosUI

/// CRT-004 Create Post.
struct CreatePostView: View {
    @Environment(AppContainer.self) private var container
    @Environment(TabRouter.self) private var router
    @State var viewModel: CreatePostViewModel
    @State private var photo: PhotosPickerItem?
    @State private var published = false

    var body: some View {
        ScreenScaffold {
            if let e = viewModel.error { ErrorBanner(error: e) { Task { await publish() } } }
            circlePicker
            Picker("Type", selection: $viewModel.draft.kind) {
                Text("Post").tag(PostDraft.Kind.post); Text("Poll").tag(PostDraft.Kind.poll)
                if viewModel.canAnnounce { Text("Announcement").tag(PostDraft.Kind.announcement) }
            }.pickerStyle(.segmented).accessibilityIdentifier("post.kind")
            FormTextArea(title: viewModel.draft.kind == .poll ? "Ask a question" : viewModel.draft.kind == .announcement ? "Announcement" : "What's on your mind?",
                         text: $viewModel.draft.body, limit: 2000, error: viewModel.errors[.body], identifier: "post.body")
            if viewModel.draft.kind == .poll { pollEditor }
            else { imagePicker }
            LoadingButton(title: viewModel.draft.kind == .announcement ? "Publish announcement" : "Post", isLoading: viewModel.isSubmitting) { Task { await publish() } }
                .accessibilityIdentifier("post.submit")
        }
        .navigationTitle("New Post").navigationBarTitleDisplayMode(.inline)
        .task { await viewModel.load() }
        .alert("Posted", isPresented: $published) { Button("OK") { router.popToRoot() } } message: { Text("Your post is now in the Circle feed.") }
    }

    private func publish() async { published = await viewModel.publish() }

    @ViewBuilder private var circlePicker: some View {
        switch viewModel.circles {
        case .idle, .loading: SkeletonBlock(height: 52)
        case .failed(let e): ErrorBanner(error: e) { Task { await viewModel.load() } }
        case .empty: EmptyStateView(icon: AppIcons.circles, title: "Join a Circle first", message: "You can post once you're a member of a Circle.", actionTitle: "Create a Circle") { router.push(.createCircle(FlowRef(container.makeCircleWizard()))) }
        case .loaded(let list):
            VStack(alignment: .leading, spacing: 4) {
                Text("Post to").font(AppTypography.subheadline.weight(.medium)).foregroundStyle(AppColors.textPrimary)
                Menu {
                    ForEach(list) { c in Button(c.name) { Task { await viewModel.select(c.id) } } }
                } label: {
                    HStack { Text(list.first { $0.id == viewModel.draft.circleID }?.name ?? String(localized: "Choose a Circle")).foregroundStyle(AppColors.textPrimary)
                        Spacer(); Image(systemName: "chevron.up.chevron.down").foregroundStyle(AppColors.textSecondary) }
                        .padding(.horizontal, AppSpacing.md).frame(minHeight: AppSpacing.inputHeight).background(AppColors.card, in: RoundedRectangle(cornerRadius: AppRadius.md))
                        .overlay(RoundedRectangle(cornerRadius: AppRadius.md).stroke(viewModel.errors[.circle] == nil ? AppColors.border : AppColors.error))
                }.accessibilityIdentifier("post.circle")
                FieldErrorText(message: viewModel.errors[.circle])
            }
        }
    }

    private var pollEditor: some View {
        VStack(alignment: .leading, spacing: AppSpacing.xs) {
            ForEach(viewModel.draft.pollOptions.indices, id: \.self) { i in
                HStack {
                    TextField("Option \(i + 1)", text: $viewModel.draft.pollOptions[i]).padding(.horizontal, AppSpacing.md).frame(minHeight: AppSpacing.inputHeight)
                        .background(AppColors.card, in: RoundedRectangle(cornerRadius: AppRadius.md)).overlay(RoundedRectangle(cornerRadius: AppRadius.md).stroke(AppColors.border))
                        .accessibilityIdentifier("post.option.\(i)")
                    if viewModel.draft.pollOptions.count > 2 { Button { viewModel.removeOption(at: i) } label: { Image(systemName: "minus.circle.fill").foregroundStyle(AppColors.error).frame(minWidth: 44, minHeight: 44) }.accessibilityLabel("Remove option \(i + 1)") }
                }
            }
            if viewModel.canAddOption { Button("Add option", systemImage: "plus") { viewModel.addOption() } }
            FieldErrorText(message: viewModel.errors[.poll])
        }
    }

    private var imagePicker: some View {
        VStack(alignment: .leading, spacing: AppSpacing.xs) {
            CoverPhotoPicker(data: viewModel.draft.image, title: "Add a photo") { r in
                switch r { case .success(let d): viewModel.setImage(d); case .failure(let e): viewModel.error = AppError.from(e) }
            }
        }
    }
}

/// CRT-010 Drafts.
struct DraftsView: View {
    @Environment(AppContainer.self) private var container
    @Environment(TabRouter.self) private var router
    @State var viewModel: DraftsViewModel

    var body: some View {
        Group {
            switch viewModel.state {
            case .idle, .loading: VStack(spacing: AppSpacing.md) { ForEach(0..<3, id: \.self) { _ in SkeletonBlock(height: 64) } }.padding(AppSpacing.screenPadding).frame(maxHeight: .infinity, alignment: .top)
            case .failed(let e): ErrorBanner(error: e) { Task { await viewModel.load() } }.padding().frame(maxHeight: .infinity, alignment: .top)
            case .empty: EmptyStateView(icon: "doc.text", title: "No drafts", message: "Unfinished activities and Circles are saved here automatically.")
            case .loaded(let drafts):
                List {
                    if let e = viewModel.error { ErrorBanner(error: e).listRowBackground(Color.clear) }
                    ForEach(drafts) { d in
                        Button { resume(d) } label: { row(d) }
                            .swipeActions { Button("Delete", role: .destructive) { Task { await viewModel.delete(d) } } }
                    }
                }.listStyle(.plain)
            }
        }
        .appScreenBackground().navigationTitle("Drafts").navigationBarTitleDisplayMode(.inline)
        .onAppear { Task { await viewModel.load() } }
    }

    private func row(_ d: Draft) -> some View {
        let (icon, title, kind): (String, String, LocalizedStringKey) = switch d {
        case .activity(let a): ("calendar", a.title.isEmpty ? String(localized: "Untitled activity") : a.title, "Activity")
        case .circle(let c): (AppIcons.circles, c.name.isEmpty ? String(localized: "Untitled Circle") : c.name, "Circle")
        }
        return HStack(spacing: AppSpacing.sm) {
            Image(systemName: icon).foregroundStyle(AppColors.primary).frame(width: 44, height: 44).background(AppColors.primaryLight, in: RoundedRectangle(cornerRadius: AppRadius.sm))
            VStack(alignment: .leading) {
                Text(title).font(AppTypography.headline).foregroundStyle(AppColors.textPrimary)
                HStack { Text(kind); Text("·"); Text(d.updatedAt, format: .relative(presentation: .named)) }.font(AppTypography.caption).foregroundStyle(AppColors.textSecondary)
            }
        }
    }

    private func resume(_ d: Draft) {
        switch d {
        case .activity(let a): router.push(.createActivity(FlowRef(container.makeActivityWizard(draft: a))))
        case .circle(let c): router.push(.createCircle(FlowRef(container.makeCircleWizard(draft: c))))
        }
    }
}
