import SwiftUI

/// Basics fields, shared by CRT-002 (create) and CRT-011 (edit).
struct ActivityBasicsSection: View {
    @Bindable var wizard: ActivityWizardViewModel
    var body: some View {
        CoverPhotoPicker(data: wizard.draft.coverImage) { r in
            switch r { case .success(let d): wizard.setCover(d); case .failure(let e): wizard.error = AppError.from(e) }
        }
        VStack(alignment: .leading, spacing: 4) {
            AppTextField(title: "Title", text: $wizard.draft.title, error: wizard.errors[.title], identifier: "activity.title", capitalization: .sentences, autocorrection: true)
        }
        FormTextArea(title: "Description", text: $wizard.draft.description, limit: 1000, error: wizard.errors[.description], identifier: "activity.description")
        CategoryPicker(selection: $wizard.draft.category)
        VStack(alignment: .leading, spacing: AppSpacing.xxs) {
            DatePicker("Starts", selection: $wizard.draft.startsAt, in: (wizard.isEditing ? Date.distantPast : Date())..., displayedComponents: [.date, .hourAndMinute])
                .accessibilityIdentifier("activity.starts")
            FieldErrorText(message: wizard.errors[.startsAt])
            Picker("Duration", selection: $wizard.draft.durationMinutes) {
                ForEach(DurationOption.minutes, id: \.self) { Text(DurationOption.label($0)).tag($0) }
            }.accessibilityIdentifier("activity.duration")
            FieldErrorText(message: wizard.errors[.duration])
        }
        .appGroupedCard(padding: AppSpacing.md)
    }
}

/// Where / how many / how much — shared by CRT-003 (create) and CRT-011 (edit).
struct ActivityLogisticsSection: View {
    @Bindable var wizard: ActivityWizardViewModel
    @State private var pickPlace = false

    var body: some View {
        AppTextField(title: "Venue", text: $wizard.draft.venueName, icon: AppIcons.location, error: wizard.errors[.venue], identifier: "activity.venue", capitalization: .words)
        VStack(alignment: .leading, spacing: 4) {
            Text("City or area").appFieldLabel()
            Button { pickPlace = true } label: {
                HStack { Text(wizard.draft.place?.name ?? String(localized: "Choose a city")).foregroundStyle(wizard.draft.place == nil ? AppColors.textSecondary : AppColors.textPrimary)
                    Spacer(); DisclosureChevron() }
                    .padding(.horizontal, AppSpacing.md).frame(minHeight: AppSpacing.inputHeight)
                    .background(AppColors.card, in: RoundedRectangle(cornerRadius: AppRadius.md))
                    .overlay(RoundedRectangle(cornerRadius: AppRadius.md).stroke(wizard.errors[.place] == nil ? AppColors.border : AppColors.error))
            }.accessibilityIdentifier("activity.place")
            FieldErrorText(message: wizard.errors[.place])
            Text("Shown publicly as an approximate area.").appCaption()
        }
        VStack(alignment: .leading, spacing: 4) {
            AppTextField(title: "Exact address (private)", text: $wizard.draft.exactAddress, icon: "lock", identifier: "activity.address", capitalization: .words)
            Text("Only people who join will see this.").appCaption()
        }
        VStack(spacing: AppSpacing.sm) {
            ToggleRow(title: "Limit attendees", isOn: Binding(get: { wizard.hasCapacityLimit }, set: { wizard.hasCapacityLimit = $0 }), identifier: "activity.limit")
            if wizard.hasCapacityLimit {
                Stepper(value: Binding(get: { wizard.draft.capacity ?? 10 }, set: { wizard.draft.capacity = $0 }), in: 2...500) {
                    Text("Up to \(wizard.draft.capacity ?? 10) people").foregroundStyle(AppColors.textPrimary)
                }
                FieldErrorText(message: wizard.errors[.capacity])
            }
            Divider()
            ToggleRow(title: "Free to join", isOn: Binding(get: { wizard.isFree }, set: { wizard.isFree = $0 }), identifier: "activity.free")
            if !wizard.isFree {
                Stepper(value: Binding(get: { wizard.draft.price ?? 5 }, set: { wizard.draft.price = $0 }), in: 1...1000, step: 1) {
                    Text("Price: $\((wizard.draft.price ?? 5).formatted(.number.precision(.fractionLength(0...2))))").foregroundStyle(AppColors.textPrimary)
                }
                FieldErrorText(message: wizard.errors[.price])
            }
            Divider()
            ToggleRow(title: "Approve requests manually", subtitle: "People ask to join and you decide.", isOn: $wizard.draft.requiresApproval, identifier: "activity.approval")
        }
        .appGroupedCard(padding: AppSpacing.md)
        .sheet(isPresented: $pickPlace) { PlacePickerSheet(wizard: wizard) }
    }
}

struct PlacePickerSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var wizard: ActivityWizardViewModel

    var body: some View {
        NavigationStack {
            List {
                switch wizard.placeResults {
                case .idle, .loading: ProgressView()
                case .failed(let e): Text(e.userMessage).foregroundStyle(AppColors.error)
                case .empty: Text("No places found").foregroundStyle(AppColors.textSecondary)
                case .loaded(let places):
                    ForEach(places) { p in
                        Button { wizard.draft.place = p; dismiss() } label: {
                            HStack { Text(p.name).foregroundStyle(AppColors.textPrimary); Spacer()
                                if wizard.draft.place?.id == p.id { Image(systemName: "checkmark").foregroundStyle(AppColors.primary) } }
                        }
                    }
                }
            }
            .searchable(text: $wizard.placeQuery, prompt: "Search city")
            .task(id: wizard.placeQuery) { await wizard.searchPlaces() }
            .navigationTitle("City or area").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
        }
    }
}

/// CRT-002 Create Activity.
struct CreateActivityView: View {
    @Environment(TabRouter.self) private var router
    let flow: FlowRef
    @State var wizard: ActivityWizardViewModel

    var body: some View {
        ScreenScaffold {
            Text("Tell people what's happening").appScreenTitle()
            StepIndicator(step: 1)
            if let e = wizard.error { ErrorBanner(error: e) }
            ActivityBasicsSection(wizard: wizard)
            Button("Next: location & settings") {
                guard wizard.validateBasics() else { return }
                Task { await wizard.autosave(); router.push(.activityLogistics(flow)) }
            }.buttonStyle(.appPrimary).accessibilityIdentifier("activity.next")
        }
        .navigationTitle("New Activity").navigationBarTitleDisplayMode(.inline)
        .toolbar { Button("Save draft") { Task { await wizard.saveDraftExplicitly() } }.accessibilityIdentifier("activity.saveDraft") }
        .appToast("Draft saved", trigger: wizard.draftSavedAt)
    }
}

/// CRT-003 Activity Location and Settings.
struct ActivityLogisticsView: View {
    @Environment(TabRouter.self) private var router
    let flow: FlowRef
    @State var wizard: ActivityWizardViewModel

    var body: some View {
        ScreenScaffold {
            Text("Where and who").appScreenTitle()
            StepIndicator(step: 2)
            ActivityLogisticsSection(wizard: wizard)
            Button("Next: review") {
                guard wizard.validateLogistics() else { return }
                Task { await wizard.autosave(); router.push(.activityReview(flow)) }
            }.buttonStyle(.appPrimary).accessibilityIdentifier("activity.review")
        }
        .navigationTitle("Location & Settings").navigationBarTitleDisplayMode(.inline)
    }
}

/// CRT-006 Activity Review.
struct ActivityReviewView: View {
    @Environment(TabRouter.self) private var router
    @State var wizard: ActivityWizardViewModel

    var body: some View {
        let d = wizard.draft
        ScreenScaffold {
            Text("Review and publish").appScreenTitle()
            StepIndicator(step: 3)
            if let e = wizard.error { ErrorBanner(error: e) { Task { await publish() } } }
            if let msg = wizard.errors.values.sorted().first { FieldErrorText(message: msg) }
            ActivityCardView(model: ActivityCardModel(d.previewActivity)) {}.allowsHitTesting(false)
            VStack(alignment: .leading, spacing: AppSpacing.sm) {
                row("Starts", d.startsAt.formatted(date: .complete, time: .shortened)); Divider()
                row("Duration", DurationOption.label(d.durationMinutes)); Divider()
                row("Capacity", d.capacity.map { "\($0)" } ?? String(localized: "Unlimited")); Divider()
                row("Joining", d.requiresApproval ? String(localized: "Host approval") : String(localized: "Instant")); Divider()
                row("Exact address", d.exactAddress.isEmpty ? String(localized: "Not set") : d.exactAddress)
            }.appCard()
            if !d.description.isEmpty { Text(d.description).appBodySecondary() }
            LoadingButton(title: "Publish activity", isLoading: wizard.isSubmitting) { Task { await publish() } }.accessibilityIdentifier("activity.publish")
            Text("You can edit details after publishing.").appCaption()
        }
        .navigationTitle("Review").navigationBarTitleDisplayMode(.inline)
    }

    private func publish() async {
        let title = wizard.draft.title
        if let id = await wizard.publish() { router.path = [.activityPublished(id: id, title: title)] }
    }
    private func row(_ k: LocalizedStringKey, _ v: String) -> some View {
        HStack(alignment: .top) { Text(k).foregroundStyle(AppColors.textSecondary); Spacer(); Text(v).foregroundStyle(AppColors.textPrimary).multilineTextAlignment(.trailing) }.font(AppTypography.subheadline)
    }
}

/// CRT-008 Activity Published.
struct ActivityPublishedView: View {
    @Environment(TabRouter.self) private var router
    let id: String
    let title: String

    var body: some View {
        StatusScreen(icon: "party.popper.fill", title: "It's live!", message: "\(title) is now visible to people nearby.", prominent: true) {
            if let url = DeepLink.activity(id).url {
                ShareLink(item: url, subject: Text(title), message: Text("Join me at \(title) on CircleUp")) { Label("Share", systemImage: "square.and.arrow.up").frame(maxWidth: .infinity, minHeight: AppSpacing.buttonHeight) }
                    .buttonStyle(.appSecondary)
            }
            Button("View activity") { router.path = [.activity(id: id)] }.buttonStyle(.appPrimary).accessibilityIdentifier("published.view")
            Button("Host dashboard") { router.path = [.hostDashboard(id: id)] }.buttonStyle(.appOutline)
            Button("Done") { router.popToRoot() }.font(AppTypography.subheadline).accessibilityIdentifier("published.done")
        }
        .navigationBarBackButtonHidden()
    }
}

/// CRT-011 Edit Activity.
struct EditActivityView: View {
    @Environment(TabRouter.self) private var router
    @State var wizard: ActivityWizardViewModel

    var body: some View {
        Group {
            switch wizard.loadState {
            case .idle, .loading: SkeletonList(count: 2, height: 86, headerHeight: 160)
            case .failed(let e): LoadFailureView(error: e) { Task { await wizard.loadForEdit() } }
            case .empty, .loaded:
                ScreenScaffold {
                    if let e = wizard.error { ErrorBanner(error: e) { Task { await save() } } }
                    ActivityBasicsSection(wizard: wizard)
                    ActivityLogisticsSection(wizard: wizard)
                    LoadingButton(title: "Save changes", isLoading: wizard.isSubmitting) { Task { await save() } }.accessibilityIdentifier("edit.save")
                    if let id = wizard.editedID {
                        Button("Cancel this activity", role: .destructive) { router.push(.cancellation(id: id)) }.buttonStyle(.appOutline)
                    }
                }
            }
        }
        .appScreenBackground().navigationTitle("Edit Activity").navigationBarTitleDisplayMode(.inline)
        .task { if case .idle = wizard.loadState { await wizard.loadForEdit() } }
    }
    private func save() async { if await wizard.saveChanges() { router.pop() } }
}
