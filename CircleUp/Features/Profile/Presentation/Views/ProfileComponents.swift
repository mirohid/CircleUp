import SwiftUI
import PhotosUI

/// Avatar showing the user's photo when there is one, otherwise their initial.
struct ProfileAvatar: View {
    let name: String
    var data: Data?
    var size: CGFloat = 72
    var body: some View {
        Group {
            if let data, let img = UIImage(data: data) { Image(uiImage: img).resizable().scaledToFill() }
            else { Text(String(name.prefix(1)).uppercased()).font(.system(size: size * 0.4, weight: .semibold)).foregroundStyle(AppColors.onPrimary).frame(width: size, height: size).background(AppColors.primary) }
        }
        .frame(width: size, height: size).clipShape(Circle()).accessibilityHidden(true)
    }
}

struct StatTile: View {
    let value: Int
    let label: LocalizedStringKey
    var body: some View {
        VStack(spacing: 2) {
            Text("\(value)").font(AppTypography.title).foregroundStyle(AppColors.textPrimary)
            Text(label).font(AppTypography.caption).foregroundStyle(AppColors.textSecondary).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, minHeight: 64).padding(.vertical, AppSpacing.xs).appCard()
        .accessibilityElement(children: .combine)
    }
}

/// Four stats in a row on normal screens; wraps to 2×2 when narrow or at large text sizes.
struct StatsRow: View {
    let stats: ProfileStats
    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: AppSpacing.sm) { tiles }
            LazyVGrid(columns: [GridItem(.flexible(), spacing: AppSpacing.sm), GridItem(.flexible(), spacing: AppSpacing.sm)], spacing: AppSpacing.sm) { tiles }
        }
    }
    @ViewBuilder private var tiles: some View {
        StatTile(value: stats.hosted, label: "Hosted"); StatTile(value: stats.attended, label: "Attended")
        StatTile(value: stats.circles, label: "Circles"); StatTile(value: stats.connections, label: "Connections")
    }
}

struct InterestChips: View {
    let names: [String]
    var body: some View {
        FlowLayout(spacing: AppSpacing.xs) {
            ForEach(names, id: \.self) { n in
                Text(n).font(AppTypography.caption.weight(.medium)).foregroundStyle(AppColors.primary)
                    .padding(.horizontal, AppSpacing.sm).padding(.vertical, 6).background(AppColors.primaryLight, in: Capsule())
            }
        }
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

struct MembershipChip: View {
    let status: MembershipStatus
    var body: some View {
        let (text, color): (LocalizedStringKey, Color) = switch status {
        case .hosting: ("Hosting", AppColors.primary)
        case .joined: ("Going", AppColors.success)
        case .checkedIn: ("Checked in", AppColors.success)
        case .attended: ("Attended", AppColors.success)
        case .missed: ("Missed", AppColors.warning)
        case .requested: ("Requested", AppColors.textSecondary)
        case .waitlisted: ("Waitlisted", AppColors.warning)
        case .declined, .none: ("", AppColors.textSecondary)
        }
        Text(text).font(AppTypography.caption.weight(.semibold)).foregroundStyle(color)
            .padding(.horizontal, 8).padding(.vertical, 2).background(color.opacity(0.14), in: Capsule())
    }
}

struct MyActivityRow: View {
    @Environment(TabRouter.self) private var router
    let item: MyActivity
    var body: some View {
        Button { router.push(.activity(id: item.id)) } label: {
            HStack(spacing: AppSpacing.md) {
                Image(systemName: item.activity.category.symbol).font(.title3).foregroundStyle(AppColors.primary)
                    .frame(width: 48, height: 48).background(AppColors.primaryLight, in: RoundedRectangle(cornerRadius: AppRadius.md)).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.activity.title).font(AppTypography.headline).foregroundStyle(AppColors.textPrimary).multilineTextAlignment(.leading)
                    Text(item.activity.startsAt, format: .dateTime.weekday(.abbreviated).month().day().hour().minute()).font(AppTypography.caption).foregroundStyle(AppColors.textSecondary)
                    MembershipChip(status: item.status)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.footnote).foregroundStyle(AppColors.textSecondary).accessibilityHidden(true)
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
