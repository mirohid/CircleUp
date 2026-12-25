import SwiftUI
import PhotosUI

enum OnboardingRoute: Hashable { case interests, location, notifications, completion }

/// Post-signup flow, AUTH-009 … AUTH-013.
struct OnboardingFlowView: View {
    @Environment(AppContainer.self) private var container
    @State private var path: [OnboardingRoute] = []
    @State private var viewModel: OnboardingViewModel

    init(user: User, container: AppContainer) {
        _viewModel = State(initialValue: OnboardingViewModel(
            user: user, fetchInterests: container.fetchInterests, saveProfile: container.saveProfile,
            saveInterests: container.saveInterests, complete: container.completeOnboarding))
    }

    var body: some View {
        NavigationStack(path: $path) {
            ProfileSetupView(viewModel: viewModel) { path.append(.interests) }
                .navigationDestination(for: OnboardingRoute.self) { route in
                    switch route {
                    case .interests: SelectInterestsView(viewModel: viewModel) { path.append(.location) }
                    case .location:
                        PermissionPromptView(kind: .location, viewModel: PermissionViewModel(
                            read: { [svc = container.locationPermission] in await svc.status() },
                            request: { [svc = container.locationPermission] in await svc.requestWhenInUse() })) { path.append(.notifications) }
                    case .notifications:
                        PermissionPromptView(kind: .notifications, viewModel: PermissionViewModel(
                            read: { [svc = container.notificationPermission] in await svc.status() },
                            request: { [svc = container.notificationPermission] in await svc.request() })) { path.append(.completion) }
                    case .completion: CompletionView(viewModel: viewModel)
                    }
                }
        }
    }
}

/// AUTH-009 Profile Setup.
struct ProfileSetupView: View {
    @Bindable var viewModel: OnboardingViewModel
    var onNext: () -> Void
    @State private var photoItem: PhotosPickerItem?

    var body: some View {
        let avatarData = viewModel.avatarData
        return ScreenScaffold {
            Text("Set up your profile").appScreenTitle()
            if let e = viewModel.error { ErrorBanner(error: e) }
            PhotosPicker(selection: $photoItem, matching: .images) {
                HStack(spacing: AppSpacing.md) {
                    AvatarPreview(data: avatarData)
                    Text(avatarData == nil ? "Add a photo" : "Change photo").font(AppTypography.headline).foregroundStyle(AppColors.primary)
                }
            }
            .accessibilityIdentifier("profile.photo")
            AppTextField(title: "Display name", text: $viewModel.displayName, icon: AppIcons.person, error: viewModel.nameError, contentType: .name, identifier: "profile.name", capitalization: .words)
            AppTextField(title: "Username", text: $viewModel.username, icon: "at", error: viewModel.usernameError, contentType: .username, identifier: "profile.username")
            FormTextArea(title: "Bio (optional)", text: $viewModel.bio, limit: ProfileRules.maxBio, error: viewModel.bioError, lines: 2...5, identifier: "profile.bio")
            LoadingButton(title: "Continue", isLoading: viewModel.isSubmitting) {
                Task { if await viewModel.submitProfile() { onNext() } }
            }.accessibilityIdentifier("profile.submit")
        }
        .navigationTitle("Profile").navigationBarTitleDisplayMode(.inline)
        .onChange(of: photoItem) { _, item in
            guard let item else { viewModel.setAvatar(nil); return }
            Task {
                do { viewModel.setAvatar(try await item.loadTransferable(type: Data.self)) }
                catch { viewModel.avatarLoadFailed() }
            }
        }
    }
}

private struct AvatarPreview: View {
    let data: Data?
    var body: some View {
        Group {
            if let data, let img = UIImage(data: data) {
                Image(uiImage: img).resizable().scaledToFill()
            } else {
                Image(systemName: "camera.fill").foregroundStyle(AppColors.primary)
            }
        }
        .frame(width: 72, height: 72).background(AppColors.primaryLight).clipShape(Circle()).accessibilityHidden(true)
    }
}

/// AUTH-010 Select Interests.
struct SelectInterestsView: View {
    @Bindable var viewModel: OnboardingViewModel
    var onNext: () -> Void
    private let columns = [GridItem(.adaptive(minimum: 140), spacing: AppSpacing.sm)]

    var body: some View {
        ScreenScaffold {
            Text("What are you into?").appScreenTitle()
            Text("Pick at least \(SaveInterestsUseCase.minimum). We'll use these to suggest activities and Circles.")
                .appBodySecondary()
            if let e = viewModel.error { ErrorBanner(error: e) }
            content
            Button("Continue") { Task { if await viewModel.submitInterests() { onNext() } } }
                .buttonStyle(.appPrimary).disabled(!viewModel.canContinueInterests || viewModel.isSubmitting)
                .accessibilityIdentifier("interests.submit")
        }
        .navigationTitle("Interests").navigationBarTitleDisplayMode(.inline)
        .task { await viewModel.loadInterests() }
    }

    @ViewBuilder private var content: some View {
        switch viewModel.interests {
        case .idle, .loading:
            LazyVGrid(columns: columns, spacing: AppSpacing.sm) { ForEach(0..<8, id: \.self) { _ in SkeletonBlock(height: 48) } }
        case .failed(let e): ErrorBanner(error: e) { Task { await viewModel.loadInterests() } }
        case .empty: EmptyStateView(icon: "sparkles", title: "No interests available", message: "Please check back soon.")
        case .loaded(let list):
            LazyVGrid(columns: columns, spacing: AppSpacing.sm) {
                ForEach(list) { item in
                    SelectableChip(title: item.name, systemImage: item.symbol, isSelected: viewModel.selected.contains(item.id), fillsWidth: true, shape: .rounded) { viewModel.toggle(item) }
                        .accessibilityIdentifier("interest.\(item.id)")
                }
            }
        }
    }
}

enum PermissionKind {
    case location, notifications
    var icon: String { self == .location ? AppIcons.location : AppIcons.bell }
    var title: LocalizedStringKey { self == .location ? "Find activities near you" : "Never miss a plan" }
    var message: LocalizedStringKey {
        self == .location ? "CircleUp uses your approximate location to show nearby activities. You can change this any time."
                          : "Get updates about activities you've joined, messages and connection requests."
    }
    var allow: LocalizedStringKey { self == .location ? "Allow location" : "Turn on notifications" }
}

/// AUTH-011 Location Setup / AUTH-012 Notification Permission.
struct PermissionPromptView: View {
    let kind: PermissionKind
    @State var viewModel: PermissionViewModel
    var onNext: () -> Void
    @Environment(\.openURL) private var openURL

    var body: some View {
        StatusScreen(icon: kind.icon, title: kind.title, message: kind.message, iconSize: 64, hero: true) {
            if viewModel.status == .denied || viewModel.status == .restricted {
                Text("This is turned off. You can enable it in Settings.").font(AppTypography.caption).foregroundStyle(AppColors.warning)
            }
        } actions: {
            if viewModel.status == .denied {
                Button("Open Settings") { if let u = URL(string: UIApplication.openSettingsURLString) { openURL(u) } }.buttonStyle(.appSecondary)
            } else if viewModel.status != .granted {
                LoadingButton(title: kind.allow, isLoading: viewModel.isRequesting) {
                    Task { await viewModel.requestAccess(); if viewModel.status != .notDetermined && viewModel.status != .denied { onNext() } }
                }.accessibilityIdentifier("permission.allow")
            }
            if viewModel.status == .granted {
                Button("Continue", action: onNext).buttonStyle(.appPrimary).accessibilityIdentifier("permission.skip")
            } else {
                Button("Not now", action: onNext).buttonStyle(.appOutline).accessibilityIdentifier("permission.skip")
            }
        }
        .navigationBarBackButtonHidden()
        .task { await viewModel.refresh() }
    }
}

/// AUTH-013 Onboarding Completion.
struct CompletionView: View {
    @Environment(AppContainer.self) private var container
    @Bindable var viewModel: OnboardingViewModel

    var body: some View {
        StatusScreen(icon: "party.popper.fill", title: "You're all set!", message: "Time to find your people.", prominent: true) {
            if let e = viewModel.error { ErrorBanner(error: e) { Task { await finish() } } }
        } actions: {
            LoadingButton(title: "Start exploring", isLoading: viewModel.isSubmitting) { Task { await finish() } }
                .accessibilityIdentifier("completion.start")
        }
        .navigationBarBackButtonHidden()
    }

    private func finish() async { if let user = await viewModel.finish() { container.session.didAuthenticate(user) } }
}
