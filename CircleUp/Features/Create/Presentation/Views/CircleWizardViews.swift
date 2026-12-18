import SwiftUI

/// Circle fields shared by CRT-005 (create) and CRT-012 (edit).
struct CircleDetailsSection: View {
    @Bindable var wizard: CircleWizardViewModel
    var body: some View {
        CoverPhotoPicker(data: wizard.draft.coverImage, title: "Add a Circle cover") { r in
            switch r { case .success(let d): wizard.setCover(d); case .failure(let e): wizard.error = AppError.from(e) }
        }
        AppTextField(title: "Circle name", text: $wizard.draft.name, icon: AppIcons.circles, error: wizard.errors[.name], identifier: "circle.name")
        FormTextArea(title: "What's it about?", text: $wizard.draft.summary, limit: 300, error: wizard.errors[.summary], identifier: "circle.summary")
        CategoryPicker(selection: $wizard.draft.category)
        VStack(spacing: AppSpacing.sm) {
            ToggleRow(title: "Private Circle", subtitle: "Only members can see posts and activities.", isOn: $wizard.draft.isPrivate, identifier: "circle.private")
            if wizard.draft.isPrivate {
                Divider()
                ToggleRow(title: "Approve new members", subtitle: "Admins review every join request.", isOn: $wizard.draft.requiresApproval, identifier: "circle.approval")
            }
        }
        .padding(AppSpacing.md).background(AppColors.card, in: RoundedRectangle(cornerRadius: AppRadius.lg)).overlay(RoundedRectangle(cornerRadius: AppRadius.lg).stroke(AppColors.border))
        VStack(alignment: .leading, spacing: AppSpacing.xs) {
            Text("Community rules (optional)").font(AppTypography.subheadline.weight(.medium)).foregroundStyle(AppColors.textPrimary)
            ForEach(Array(wizard.draft.rules.enumerated()), id: \.offset) { i, rule in
                HStack { Text("\(i + 1). \(rule)").font(AppTypography.subheadline).foregroundStyle(AppColors.textPrimary); Spacer()
                    Button { wizard.removeRule(at: IndexSet(integer: i)) } label: { Image(systemName: "minus.circle.fill").foregroundStyle(AppColors.error).frame(minWidth: 44, minHeight: 44) }
                        .accessibilityLabel("Remove rule \(i + 1)") }
            }
            if wizard.draft.rules.count < 5 {
                HStack {
                    TextField("Add a rule", text: $wizard.newRule).onSubmit { wizard.addRule() }.accessibilityIdentifier("circle.rule")
                    Button("Add") { wizard.addRule() }.disabled(!wizard.canAddRule)
                }
                .padding(.horizontal, AppSpacing.md).frame(minHeight: AppSpacing.inputHeight).background(AppColors.card, in: RoundedRectangle(cornerRadius: AppRadius.md))
                .overlay(RoundedRectangle(cornerRadius: AppRadius.md).stroke(AppColors.border))
            }
            FieldErrorText(message: wizard.errors[.rules])
        }
    }
}

/// CRT-005 Create Circle.
struct CreateCircleView: View {
    @Environment(TabRouter.self) private var router
    let flow: FlowRef
    @State var wizard: CircleWizardViewModel

    var body: some View {
        ScreenScaffold {
            Text("Start a Circle").font(AppTypography.largeTitle).foregroundStyle(AppColors.textPrimary)
            if let e = wizard.error { ErrorBanner(error: e) }
            CircleDetailsSection(wizard: wizard)
            Button("Preview") {
                guard wizard.validate() else { return }
                Task { await wizard.autosave(); router.push(.circlePreview(flow)) }
            }.buttonStyle(.appPrimary).accessibilityIdentifier("circle.preview")
        }
        .navigationTitle("New Circle").navigationBarTitleDisplayMode(.inline)
        .toolbar { Button("Save draft") { Task { await wizard.saveDraftExplicitly() } }.accessibilityIdentifier("circle.saveDraft") }
    }
}

/// CRT-007 Circle Preview.
struct CirclePreviewView: View {
    @Environment(TabRouter.self) private var router
    @State var wizard: CircleWizardViewModel

    var body: some View {
        let d = wizard.draft
        ScreenScaffold {
            Text("Preview").font(AppTypography.largeTitle).foregroundStyle(AppColors.textPrimary)
            if let e = wizard.error { ErrorBanner(error: e) { Task { await publish() } } }
            VStack(alignment: .leading, spacing: AppSpacing.sm) {
                Group {
                    if let data = d.coverImage, let img = UIImage(data: data) { Image(uiImage: img).resizable().scaledToFill() }
                    else { LinearGradient(colors: [AppColors.primary, AppColors.primaryDark], startPoint: .topLeading, endPoint: .bottomTrailing).overlay(Image(systemName: d.category.symbol).font(.largeTitle).foregroundStyle(AppColors.onPrimary)) }
                }.frame(height: 140).frame(maxWidth: .infinity).clipShape(RoundedRectangle(cornerRadius: AppRadius.md))
                Text(d.name).font(AppTypography.title).foregroundStyle(AppColors.textPrimary)
                HStack { Label(d.category.name, systemImage: d.category.symbol); Label(d.isPrivate ? "Private" : "Public", systemImage: d.isPrivate ? "lock" : "globe") }
                    .font(AppTypography.caption).foregroundStyle(AppColors.textSecondary)
                Text(d.summary).font(AppTypography.body).foregroundStyle(AppColors.textSecondary)
                if !d.rules.isEmpty {
                    Divider(); Text("Rules").font(AppTypography.headline).foregroundStyle(AppColors.textPrimary)
                    ForEach(Array(d.rules.enumerated()), id: \.offset) { Text("\($0.offset + 1). \($0.element)").font(AppTypography.subheadline).foregroundStyle(AppColors.textSecondary) }
                }
            }.appCard()
            LoadingButton(title: "Create Circle", isLoading: wizard.isSubmitting) { Task { await publish() } }.accessibilityIdentifier("circle.publish")
            Button("Edit") { router.path.removeLast() }.buttonStyle(.appOutline)
        }
        .navigationTitle("Preview").navigationBarTitleDisplayMode(.inline)
    }

    private func publish() async {
        let name = wizard.draft.name
        if let id = await wizard.publish() { router.path = [.circlePublished(id: id, name: name)] }
    }
}

/// CRT-009 Circle Published.
struct CirclePublishedView: View {
    @Environment(TabRouter.self) private var router
    let id: String
    let name: String

    var body: some View {
        VStack(spacing: AppSpacing.lg) {
            Spacer()
            Image(systemName: AppIcons.check).font(.system(size: 72)).foregroundStyle(AppColors.success).accessibilityHidden(true)
            Text("\(name) is ready").font(AppTypography.largeTitle).foregroundStyle(AppColors.textPrimary).multilineTextAlignment(.center)
            Text("Invite people to get the conversation going.").font(AppTypography.body).foregroundStyle(AppColors.textSecondary)
            Spacer()
            if let url = URL(string: "circleup://circle/\(id)") {
                ShareLink(item: url, subject: Text(name), message: Text("Join \(name) on CircleUp")) { Label("Share invite link", systemImage: "square.and.arrow.up").frame(maxWidth: .infinity, minHeight: AppSpacing.buttonHeight) }
                    .buttonStyle(.appSecondary)
            }
            Button("Open Circle") { router.path = [.circle(id: id)] }.buttonStyle(.appPrimary).accessibilityIdentifier("circlePublished.open")
            Button("Invite members") { router.push(.inviteMembers(id: id)) }.buttonStyle(.appOutline)
            Button("Done") { router.popToRoot() }.font(AppTypography.subheadline)
        }
        .padding(AppSpacing.screenPadding).appScreenBackground().navigationBarBackButtonHidden()
    }
}

/// CRT-012 Edit Circle.
struct EditCircleView: View {
    @Environment(TabRouter.self) private var router
    @State var wizard: CircleWizardViewModel

    var body: some View {
        Group {
            switch wizard.loadState {
            case .idle, .loading: VStack(spacing: AppSpacing.md) { SkeletonBlock(height: 160); SkeletonBlock(height: 52); SkeletonBlock(height: 120) }.padding(AppSpacing.screenPadding).frame(maxHeight: .infinity, alignment: .top)
            case .failed(let e): ErrorBanner(error: e) { Task { await wizard.loadForEdit() } }.padding().frame(maxHeight: .infinity, alignment: .top)
            case .empty, .loaded:
                ScreenScaffold {
                    if let e = wizard.error { ErrorBanner(error: e) }
                    CircleDetailsSection(wizard: wizard)
                    LoadingButton(title: "Save changes", isLoading: wizard.isSubmitting) { Task { if await wizard.saveChanges() { router.path.removeLast() } } }
                        .accessibilityIdentifier("editCircle.save")
                }
            }
        }
        .appScreenBackground().navigationTitle("Edit Circle").navigationBarTitleDisplayMode(.inline)
        .task { if case .idle = wizard.loadState { await wizard.loadForEdit() } }
    }
}
