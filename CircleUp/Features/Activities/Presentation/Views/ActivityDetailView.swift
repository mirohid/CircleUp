import SwiftUI
import MapKit

/// ACT-001 Activity Details.
struct ActivityDetailView: View {
    @Environment(TabRouter.self) private var router
    @State var viewModel: ActivityDetailViewModel

    var body: some View {
        ActivityLoader(state: viewModel.detailState, retry: { Task { await viewModel.load() } }) { d in
            ScrollView {
                VStack(alignment: .leading, spacing: AppSpacing.lg) {
                    hero(d)
                    VStack(alignment: .leading, spacing: AppSpacing.lg) {
                        if d.isCancelled { cancelledBanner(d) }
                        if let e = viewModel.error { ErrorBanner(error: e) }
                        header(d)
                        hostRow(d)
                        section("About") { Text(d.about).font(AppTypography.body).foregroundStyle(AppColors.textPrimary) }
                        attendance(d)
                        locationCard(d)
                        reviewsSection(d)
                        section("Ground rules") {
                            ForEach(d.rules, id: \.self) { Label($0, systemImage: "checkmark.seal").font(AppTypography.subheadline).foregroundStyle(AppColors.textSecondary) }
                        }
                    }
                    .padding(.horizontal, AppSpacing.screenPadding)
                }
                .padding(.bottom, 120)
            }
            .ignoresSafeArea(edges: .top)
            .appScreenBackground()
            .safeAreaInset(edge: .bottom) { ActivityActionBar(detail: d).padding(AppSpacing.md) }
            .toolbar { toolbar(d) }
        }
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $viewModel.justSaved) {
            SavedConfirmationView { viewModel.justSaved = false; router.push(.savedActivities) }
                .presentationDetents([.height(320)])
        }
        // onAppear (not .task) so returning from join/cancel/check-in screens refreshes the state.
        .onAppear { Task { await viewModel.load() } }
    }

    private func hero(_ d: ActivityDetail) -> some View {
        LinearGradient(colors: [AppColors.primary, AppColors.primaryDark], startPoint: .topLeading, endPoint: .bottomTrailing)
            .frame(height: 240)
            .overlay(alignment: .bottomLeading) {
                Label(d.activity.category.name, systemImage: d.activity.category.symbol)
                    .font(AppTypography.subheadline.weight(.semibold)).foregroundStyle(AppColors.onPrimary)
                    .padding(.horizontal, AppSpacing.sm).padding(.vertical, AppSpacing.xxs).background(.black.opacity(0.25), in: Capsule())
                    .padding(AppSpacing.screenPadding)
            }
    }

    private func header(_ d: ActivityDetail) -> some View {
        VStack(alignment: .leading, spacing: AppSpacing.xs) {
            Text(d.activity.title).font(AppTypography.largeTitle).foregroundStyle(AppColors.textPrimary)
            Label(d.dateRangeText, systemImage: "calendar").foregroundStyle(AppColors.textSecondary)
            Label(d.activity.locationName, systemImage: AppIcons.location).foregroundStyle(AppColors.textSecondary)
            Label(d.activity.priceText ?? String(localized: "Free"), systemImage: "ticket").foregroundStyle(AppColors.textSecondary)
        }
        .font(AppTypography.subheadline)
    }

    private func hostRow(_ d: ActivityDetail) -> some View {
        Button { router.push(.attendeeProfile(activityID: d.activity.id, participant: d.host)) } label: {
            HStack(spacing: AppSpacing.sm) {
                AvatarCircle(name: d.host.name)
                VStack(alignment: .leading) {
                    Text("Hosted by").font(AppTypography.caption).foregroundStyle(AppColors.textSecondary)
                    Text(d.host.name).font(AppTypography.headline).foregroundStyle(AppColors.textPrimary)
                }
                Spacer(); Image(systemName: "chevron.right").foregroundStyle(AppColors.textSecondary)
            }.appCard()
        }.buttonStyle(.plain)
    }

    private func attendance(_ d: ActivityDetail) -> some View {
        section("Who's going") {
            HStack {
                Text(ActivityCardModel(d.activity).spotsText).font(AppTypography.subheadline.weight(.semibold))
                    .foregroundStyle(d.activity.isFull ? AppColors.warning : AppColors.success)
                if d.waitlistCount > 0 { Text("· \(d.waitlistCount) on waitlist").font(AppTypography.subheadline).foregroundStyle(AppColors.textSecondary) }
                Spacer()
                Button("See all") { router.push(.participants(id: d.activity.id)) }.font(AppTypography.subheadline.weight(.semibold))
            }
            HStack(spacing: -8) { ForEach(viewModel.participantsPreview) { AvatarCircle(name: $0.name, size: 40).overlay(Circle().stroke(AppColors.background, lineWidth: 2)) } }
        }
    }

    private func locationCard(_ d: ActivityDetail) -> some View {
        section("Location") {
            Button { router.push(.directions(id: d.activity.id)) } label: {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(d.exactAddress ?? d.activity.locationName).font(AppTypography.body).foregroundStyle(AppColors.textPrimary).multilineTextAlignment(.leading)
                        Text(d.exactAddress == nil ? "Exact address is shared once you join." : "Tap for directions").font(AppTypography.caption).foregroundStyle(AppColors.textSecondary)
                    }
                    Spacer(); Image(systemName: "map").foregroundStyle(AppColors.primary)
                }.appCard()
            }.buttonStyle(.plain)
        }
    }

    @ViewBuilder private func reviewsSection(_ d: ActivityDetail) -> some View {
        section("Reviews") {
            HStack {
                if let avg = d.averageRating { StarRatingView(rating: avg); Text("\(avg, specifier: "%.1f") (\(d.reviewCount))").font(AppTypography.subheadline).foregroundStyle(AppColors.textSecondary) }
                else { Text("No reviews yet").font(AppTypography.subheadline).foregroundStyle(AppColors.textSecondary) }
                Spacer()
                Button("See all") { router.push(.reviews(id: d.activity.id)) }.font(AppTypography.subheadline.weight(.semibold))
            }
            ForEach(viewModel.reviewsPreview) { r in
                VStack(alignment: .leading, spacing: 4) { HStack { Text(r.authorName).font(AppTypography.subheadline.weight(.semibold)); StarRatingView(rating: Double(r.rating)).font(.caption) }
                    Text(r.text).font(AppTypography.subheadline).foregroundStyle(AppColors.textSecondary) }.frame(maxWidth: .infinity, alignment: .leading).appCard()
            }
            if viewModel.previewsFailed { Text("Some details couldn't be loaded.").font(AppTypography.caption).foregroundStyle(AppColors.warning) }
        }
    }

    private func cancelledBanner(_ d: ActivityDetail) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Label("This activity was cancelled", systemImage: "xmark.circle.fill").font(AppTypography.headline).foregroundStyle(AppColors.error)
            if let r = d.cancellationReason { Text(r).font(AppTypography.subheadline).foregroundStyle(AppColors.textSecondary) }
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(AppSpacing.md)
        .background(AppColors.error.opacity(0.12), in: RoundedRectangle(cornerRadius: AppRadius.md))
    }

    @ToolbarContentBuilder private func toolbar(_ d: ActivityDetail) -> some ToolbarContent {
        ToolbarItemGroup(placement: .topBarTrailing) {
            Button { Task { await viewModel.toggleSave() } } label: { Image(systemName: d.activity.isSaved ? "heart.fill" : "heart") }
                .accessibilityLabel(d.activity.isSaved ? "Remove from saved" : "Save activity").accessibilityIdentifier("detail.save")
            Menu {
                Button("Share", systemImage: "square.and.arrow.up") { router.push(.share(id: d.activity.id)) }
                Button("Directions", systemImage: "map") { router.push(.directions(id: d.activity.id)) }
                if !d.isHost { Button("Report", systemImage: "flag", role: .destructive) { router.push(.reportActivity(id: d.activity.id)) } }
            } label: { Image(systemName: "ellipsis.circle") }.accessibilityLabel("More")
        }
    }

    private func section<C: View>(_ title: LocalizedStringKey, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) { Text(title).font(AppTypography.title).foregroundStyle(AppColors.textPrimary); content() }
    }
}

/// Primary call-to-action that depends on the user's membership state and the event phase.
struct ActivityActionBar: View {
    @Environment(TabRouter.self) private var router
    let detail: ActivityDetail
    private var id: String { detail.activity.id }

    var body: some View {
        let phase = detail.phase(at: .now)
        VStack(spacing: AppSpacing.xs) {
            if detail.isCancelled {
                Text("Cancelled").font(AppTypography.button).foregroundStyle(AppColors.error).frame(maxWidth: .infinity, minHeight: AppSpacing.buttonHeight)
            } else {
                switch detail.myStatus {
                case .hosting: action("Host dashboard", .hostDashboard(id: id))
                case .none, .declined:
                    if phase == .ended { note("This activity has ended") }
                    else { action(detail.activity.isFull ? "Join waitlist" : detail.requiresApproval ? "Request to join" : "Join activity", .joinConfirmation(id: id), identifier: "detail.join") }
                case .requested, .waitlisted: action("View request status", .joinStatus(id: id), secondary: true)
                case .joined:
                    switch phase {
                    case .upcoming: note("You're going ✓"); Button("Cancel my spot") { router.push(.cancellation(id: id)) }.font(AppTypography.subheadline).foregroundStyle(AppColors.error)
                    case .live: action("Check in", .checkIn(id: id), identifier: "detail.checkin")
                    case .ended: action("Confirm attendance", .attendance(id: id))
                    }
                case .checkedIn: if phase == .ended { action("Confirm attendance", .attendance(id: id)) } else { note("Checked in ✓") }
                case .attended: action("Leave a review", .writeReview(id: id)); Button("Activity summary") { router.push(.activityCompletion(id: id)) }.font(AppTypography.subheadline)
                case .missed: note("You missed this one")
                }
            }
        }
        .padding(AppSpacing.md)
        .appGlass(in: RoundedRectangle(cornerRadius: AppRadius.xl))
    }

    @ViewBuilder private func action(_ title: LocalizedStringKey, _ route: Route, secondary: Bool = false, identifier: String = "detail.action") -> some View {
        if secondary { Button(title) { router.push(route) }.buttonStyle(.appSecondary).accessibilityIdentifier(identifier) }
        else { Button(title) { router.push(route) }.buttonStyle(.appPrimary).accessibilityIdentifier(identifier) }
    }
    private func note(_ text: LocalizedStringKey) -> some View {
        Text(text).font(AppTypography.button).foregroundStyle(AppColors.textPrimary).frame(maxWidth: .infinity, minHeight: AppSpacing.buttonHeight)
    }
}

/// ACT-002 Activity Preview: lightweight quick look from a card (also reusable before publishing).
struct ActivityPreviewView: View {
    let activity: Activity
    var onOpen: () -> Void

    var body: some View {
        let m = ActivityCardModel(activity)
        ScreenScaffold {
            Label(m.categoryName, systemImage: m.symbol).font(AppTypography.subheadline.weight(.semibold)).foregroundStyle(AppColors.primary)
            Text(m.title).font(AppTypography.title).foregroundStyle(AppColors.textPrimary)
            Label(m.dateText, systemImage: "calendar"); Label([m.locationText, m.distanceText].compactMap { $0 }.joined(separator: " · "), systemImage: AppIcons.location)
            Label("Hosted by \(activity.hostName)", systemImage: "person"); Label(m.priceText, systemImage: "ticket")
            Text(activity.summary).font(AppTypography.body).foregroundStyle(AppColors.textSecondary)
            Button("View full details", action: onOpen).buttonStyle(.appPrimary).accessibilityIdentifier("preview.open")
        }
        .font(AppTypography.subheadline).foregroundStyle(AppColors.textSecondary)
    }
}

/// ACT-017 Saved Confirmation.
struct SavedConfirmationView: View {
    var onViewSaved: () -> Void
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        VStack(spacing: AppSpacing.md) {
            Image(systemName: "heart.circle.fill").font(.system(size: 64)).foregroundStyle(AppColors.error).accessibilityHidden(true)
            Text("Saved!").font(AppTypography.title).foregroundStyle(AppColors.textPrimary)
            Text("Find it any time in your saved activities.").font(AppTypography.body).foregroundStyle(AppColors.textSecondary)
            Button("View saved activities", action: onViewSaved).buttonStyle(.appPrimary)
            Button("Done") { dismiss() }.buttonStyle(.appOutline)
        }
        .padding(AppSpacing.screenPadding).appScreenBackground()
    }
}

/// ACT-006 Location and Directions. Non-participants only ever see an approximate area.
struct DirectionsView: View {
    @State var viewModel: ActivityScopedViewModel
    @State private var camera: MapCameraPosition = .automatic

    var body: some View {
        ActivityLoader(state: viewModel.detailState, retry: { Task { await viewModel.loadDetail() } }) { d in
            let c = CLLocationCoordinate2D(latitude: d.activity.coordinate.latitude, longitude: d.activity.coordinate.longitude)
            let exact = d.exactAddress != nil
            Map(position: $camera) {
                if exact { Marker(d.activity.title, systemImage: d.activity.category.symbol, coordinate: c).tint(AppColors.primary) }
                else { MapCircle(center: c, radius: 600).foregroundStyle(AppColors.primary.opacity(0.2)).stroke(AppColors.primary, lineWidth: 2) }
            }
            .onAppear { camera = .region(MKCoordinateRegion(center: c, latitudinalMeters: exact ? 1500 : 3000, longitudinalMeters: exact ? 1500 : 3000)) }
            .safeAreaInset(edge: .bottom) {
                VStack(alignment: .leading, spacing: AppSpacing.sm) {
                    Text(d.exactAddress ?? d.activity.locationName).font(AppTypography.headline).foregroundStyle(AppColors.textPrimary)
                    if exact {
                        Button { open(in: c, name: d.activity.title) } label: { Label("Open in Maps", systemImage: "arrow.triangle.turn.up.right.diamond") }.buttonStyle(.appPrimary)
                    } else {
                        Label("Showing the approximate area. The exact address is shared once you join.", systemImage: "lock").font(AppTypography.caption).foregroundStyle(AppColors.textSecondary)
                    }
                }
                .padding(AppSpacing.md).appGlass(in: RoundedRectangle(cornerRadius: AppRadius.xl)).padding(AppSpacing.md)
            }
        }
        .navigationTitle("Directions").navigationBarTitleDisplayMode(.inline)
        .task { await viewModel.loadDetail() }
    }

    private func open(in c: CLLocationCoordinate2D, name: String) {
        let item: MKMapItem
        if #available(iOS 26.0, *) { item = MKMapItem(location: CLLocation(latitude: c.latitude, longitude: c.longitude), address: nil) }
        else { item = MKMapItem(placemark: MKPlacemark(coordinate: c)) }
        item.name = name
        item.openInMaps()
    }
}

/// ACT-007 Activity Sharing. Uses the app's deep link until universal links are configured.
struct ActivityShareView: View {
    @State var viewModel: ActivityScopedViewModel
    @State private var copied = false

    var body: some View {
        ActivityLoader(state: viewModel.detailState, retry: { Task { await viewModel.loadDetail() } }) { d in
            let url = URL(string: "circleup://activity/\(d.activity.id)")!
            ScreenScaffold {
                Text(d.activity.title).font(AppTypography.title).foregroundStyle(AppColors.textPrimary)
                Text(d.dateRangeText).font(AppTypography.subheadline).foregroundStyle(AppColors.textSecondary)
                Text(url.absoluteString).font(.system(.footnote, design: .monospaced)).padding(AppSpacing.md).frame(maxWidth: .infinity, alignment: .leading)
                    .background(AppColors.primaryLight, in: RoundedRectangle(cornerRadius: AppRadius.md)).textSelection(.enabled)
                ShareLink(item: url, subject: Text(d.activity.title), message: Text("Join me at \(d.activity.title) on CircleUp")) { Label("Share…", systemImage: "square.and.arrow.up").frame(maxWidth: .infinity, minHeight: AppSpacing.buttonHeight) }
                    .buttonStyle(.appPrimary)
                Button { UIPasteboard.general.url = url; copied = true } label: { Label(copied ? "Copied" : "Copy link", systemImage: copied ? "checkmark" : "doc.on.doc") }.buttonStyle(.appOutline)
                if d.isCancelled { Label("This activity was cancelled.", systemImage: AppIcons.warning).font(AppTypography.caption).foregroundStyle(AppColors.warning) }
            }
        }
        .navigationTitle("Share").navigationBarTitleDisplayMode(.inline)
        .task { await viewModel.loadDetail() }
    }
}

/// ACT-018 Attendee Profile.
struct AttendeeProfileView: View {
    @Environment(AppContainer.self) private var container
    @Environment(TabRouter.self) private var router
    let participant: Participant
    @State private var isOpeningChat = false
    @State private var chatError: AppError?

    var body: some View {
        ScreenScaffold {
            VStack(spacing: AppSpacing.sm) {
                AvatarCircle(name: participant.name, size: 96)
                Text(participant.name).font(AppTypography.title).foregroundStyle(AppColors.textPrimary)
                if participant.role == .host { Text("Host").font(AppTypography.caption.weight(.semibold)).padding(.horizontal, 10).padding(.vertical, 3).background(AppColors.primaryLight, in: Capsule()).foregroundStyle(AppColors.primary) }
            }.frame(maxWidth: .infinity)
            if !participant.bio.isEmpty { Text(participant.bio).font(AppTypography.body).foregroundStyle(AppColors.textSecondary) }
            if !participant.interests.isEmpty {
                Text("Interests").font(AppTypography.headline).foregroundStyle(AppColors.textPrimary)
                HStack { ForEach(participant.interests, id: \.self) { Text($0).font(AppTypography.caption).padding(.horizontal, 10).padding(.vertical, 5).background(AppColors.primaryLight, in: Capsule()).foregroundStyle(AppColors.primary) } }
            }
            if let e = chatError { ErrorBanner(error: e) }
            Button("View full profile") { router.push(.user(id: participant.id)) }.buttonStyle(.appPrimary)
            Button {
                guard !isOpeningChat else { return }
                isOpeningChat = true; chatError = nil
                Task {
                    defer { isOpeningChat = false }
                    do { router.push(.conversation(id: try await container.chat.openDirect(with: participant.id))) } catch { chatError = AppError.from(error) }
                }
            } label: { Label("Message", systemImage: "bubble.left") }.buttonStyle(.appSecondary).disabled(isOpeningChat)
            Button("Report user", role: .destructive) { router.push(.reportUser(id: participant.id, name: participant.name)) }.font(AppTypography.subheadline).frame(maxWidth: .infinity).frame(minHeight: 44)
        }
        .navigationTitle("Profile").navigationBarTitleDisplayMode(.inline)
    }
}
