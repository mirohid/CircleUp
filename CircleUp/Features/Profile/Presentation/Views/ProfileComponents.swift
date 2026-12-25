import SwiftUI
import PhotosUI

/// Four stats in a row on normal screens; wraps to 2×2 when narrow or at large text sizes.
struct StatsRow: View {
    let stats: ProfileStats
    var body: some View {
        StatTileRow {
            StatTile(value: stats.hosted, label: "Hosted"); StatTile(value: stats.attended, label: "Attended")
            StatTile(value: stats.circles, label: "Circles"); StatTile(value: stats.connections, label: "Connections")
        }
    }
}

struct MembershipChip: View {
    let status: MembershipStatus
    var body: some View {
        let (text, color): (String?, Color) = switch status {
        case .hosting: (String(localized: "Hosting"), AppColors.primary)
        case .joined: (String(localized: "Going"), AppColors.success)
        case .checkedIn: (String(localized: "Checked in"), AppColors.success)
        case .attended: (String(localized: "Attended"), AppColors.success)
        case .missed: (String(localized: "Missed"), AppColors.warning)
        case .requested: (String(localized: "Requested"), AppColors.textSecondary)
        case .waitlisted: (String(localized: "Waitlisted"), AppColors.warning)
        case .declined, .none: (nil, AppColors.textSecondary)       // nothing to show
        }
        if let text { TagPill(text, tint: color) }
    }
}

struct MyActivityRow: View {
    @Environment(TabRouter.self) private var router
    let item: MyActivity
    var body: some View {
        Button { router.push(.activity(id: item.id)) } label: {
            HStack(spacing: AppSpacing.md) {
                IconTile(systemName: item.activity.category.symbol)
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.activity.title).appHeadline().multilineTextAlignment(.leading)
                    Text(item.activity.startsAt, format: .dateTime.weekday(.abbreviated).month().day().hour().minute()).appCaption()
                    MembershipChip(status: item.status)
                }
                Spacer(minLength: 0)
                DisclosureChevron()
            }.appCard()
        }.buttonStyle(.plain).accessibilityIdentifier("myactivity.\(item.id)")
    }
}

/// Round avatar picker with remove action.
struct AvatarPicker: View {
    let name: String
    let data: Data?
    var onPick: (Result<Data?, Error>) -> Void
    var onRemove: () -> Void
    @State private var item: PhotosPickerItem?

    var body: some View {
        let name = name, data = data
        return VStack(spacing: AppSpacing.xs) {
            PhotosPicker(selection: $item, matching: .images) {
                ZStack(alignment: .bottomTrailing) {
                    ProfileAvatar(name: name, data: data, size: 96)
                    Image(systemName: "camera.fill").font(.footnote).foregroundStyle(AppColors.onPrimary).frame(width: 30, height: 30)
                        .background(AppColors.primary, in: Circle()).overlay(Circle().stroke(AppColors.background, lineWidth: 2))
                }
            }.accessibilityLabel("Change profile photo").accessibilityIdentifier("profile.avatar")
            if data != nil { Button("Remove photo", role: .destructive) { item = nil; onRemove() }.font(AppTypography.caption) }
        }
        .onChange(of: item) { _, new in
            guard let new else { return }
            Task { do { onPick(.success(try await new.loadTransferable(type: Data.self))) } catch { onPick(.failure(error)) } }
        }
    }
}
