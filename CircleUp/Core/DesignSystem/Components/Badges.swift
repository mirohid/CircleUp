import SwiftUI

/// Small rounded label: roles, statuses, interests.
struct TagPill: View {
    enum Size { case small, regular }
    let text: String
    var tint: Color = AppColors.primary
    var size: Size = .small

    init(_ text: String, tint: Color = AppColors.primary, size: Size = .small) { self.text = text; self.tint = tint; self.size = size }

    var body: some View {
        Text(text)
            .font(AppTypography.caption.weight(size == .small ? .semibold : .medium))
            .foregroundStyle(tint)
            .padding(.horizontal, size == .small ? AppSpacing.xs : AppSpacing.sm)
            .padding(.vertical, size == .small ? 2 : 6)
            .background(tint.softFill, in: Capsule())
    }
}

extension Color {
    /// Low-contrast fill that pairs with this colour as a foreground (brand purple uses its dedicated token).
    var softFill: Color { self == AppColors.primary ? AppColors.primaryLight : opacity(0.14) }
}

/// Numeric badge (unread counts, pending requests). Hidden at zero; caps at 99+.
struct CountBadge: View {
    let count: Int
    var tint: Color = AppColors.error

    nonisolated static func text(for count: Int) -> String { count > 99 ? "99+" : "\(count)" }

    var body: some View {
        if count > 0 {
            Text(Self.text(for: count))
                .font(AppTypography.caption.weight(.bold)).foregroundStyle(AppColors.onPrimary)
                .padding(.horizontal, AppSpacing.xs).padding(.vertical, 2)
                .background(tint, in: Capsule())
                .accessibilityLabel("\(count) new")
        }
    }
}

/// Symbol on a tinted rounded square: list rows, menu options, category tiles.
struct IconTile: View {
    let systemName: String
    var size: CGFloat = 48
    var tint: Color = AppColors.primary
    var circular = false

    var body: some View {
        Image(systemName: systemName)
            .font(.system(size: size * 0.42)).foregroundStyle(tint)
            .frame(width: size, height: size)
            .background(tint.softFill, in: circular ? AnyShape(Circle()) : AnyShape(RoundedRectangle(cornerRadius: size >= 48 ? AppRadius.md : AppRadius.sm)))
            .accessibilityHidden(true)
    }
}

/// Large symbol in a tinted circle: intros, permission prompts, empty and result screens.
struct HeroIcon: View {
    let systemName: String
    var diameter: CGFloat = 140
    var tint: Color = AppColors.primary

    var body: some View {
        Image(systemName: systemName)
            .font(.system(size: diameter * 0.46)).foregroundStyle(tint)
            .frame(width: diameter, height: diameter)
            .background(tint.softFill, in: Circle())
            .accessibilityHidden(true)
    }
}

/// Trailing disclosure arrow for tappable rows.
struct DisclosureChevron: View {
    var body: some View {
        Image(systemName: "chevron.right").font(.footnote).foregroundStyle(AppColors.textSecondary).accessibilityHidden(true)
    }
}

/// Initial-letter avatar used wherever a person has no photo.
struct AvatarCircle: View {
    let name: String
    var size: CGFloat = 44

    nonisolated static func initial(for name: String) -> String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.first.map { String($0).uppercased() } ?? "?"
    }

    var body: some View {
        Text(Self.initial(for: name)).font(.system(size: size * 0.4, weight: .semibold)).foregroundStyle(AppColors.primary)
            .frame(width: size, height: size).background(AppColors.primaryLight, in: Circle()).accessibilityHidden(true)
    }
}

/// Avatar showing the person's photo when there is one, otherwise their initial.
struct ProfileAvatar: View {
    let name: String
    var data: Data?
    var size: CGFloat = 72
    var body: some View {
        Group {
            if let data, let img = UIImage(data: data) { Image(uiImage: img).resizable().scaledToFill() }
            else {
                Text(AvatarCircle.initial(for: name)).font(.system(size: size * 0.4, weight: .semibold)).foregroundStyle(AppColors.onPrimary)
                    .frame(width: size, height: size).background(AppColors.primary)
            }
        }
        .frame(width: size, height: size).clipShape(Circle()).accessibilityHidden(true)
    }
}

/// Read-only star rating.
struct StarRatingView: View {
    let rating: Double
    var body: some View {
        HStack(spacing: 2) {
            ForEach(1...5, id: \.self) { i in Image(systemName: Double(i) <= rating.rounded() ? "star.fill" : "star").foregroundStyle(AppColors.warning) }
        }
        .accessibilityElement(children: .ignore).accessibilityLabel("Rated \(rating, specifier: "%.1f") out of 5")
    }
}

/// Tap-to-rate stars (44pt targets).
struct StarPicker: View {
    @Binding var rating: Int
    var body: some View {
        HStack {
            ForEach(1...5, id: \.self) { i in
                Button { rating = i } label: { Image(systemName: i <= rating ? "star.fill" : "star").font(.title).foregroundStyle(AppColors.warning).frame(minWidth: 44, minHeight: 44) }
                    .accessibilityLabel("\(i) star\(i == 1 ? "" : "s")").accessibilityAddTraits(i == rating ? .isSelected : [])
                    .accessibilityIdentifier("star.\(i)")
            }
        }
    }
}

/// Value over label, in a card. Used for profile stats and host dashboards.
struct StatTile: View {
    let value: String
    let label: LocalizedStringKey

    init(value: Int, label: LocalizedStringKey) { self.value = "\(value)"; self.label = label }
    init(text: String, label: LocalizedStringKey) { value = text; self.label = label }

    var body: some View {
        VStack(spacing: 2) {
            Text(value).font(AppTypography.title).foregroundStyle(AppColors.textPrimary).lineLimit(1).minimumScaleFactor(0.6)
            Text(label).appCaption().multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, minHeight: 64).padding(.vertical, AppSpacing.xs).appCard()
        .accessibilityElement(children: .combine)
    }
}

/// Up to four stat tiles in a row; wraps to two columns when narrow or at large text sizes.
struct StatTileRow<Tiles: View>: View {
    @ViewBuilder var tiles: Tiles
    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: AppSpacing.sm) { tiles }
            LazyVGrid(columns: [GridItem(.flexible(), spacing: AppSpacing.sm), GridItem(.flexible(), spacing: AppSpacing.sm)], spacing: AppSpacing.sm) { tiles }
        }
    }
}
