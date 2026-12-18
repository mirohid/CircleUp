import SwiftUI
import PhotosUI

/// Cover/photo picker with preview and remove. Reports failures instead of swallowing them.
struct CoverPhotoPicker: View {
    let data: Data?
    var title: String = "Add a cover photo"
    var onPick: (Result<Data?, Error>) -> Void
    @State private var item: PhotosPickerItem?

    var body: some View {
        let title = title, data = data       // PhotosPicker's label closure is nonisolated; capture plain values
        return VStack(spacing: AppSpacing.xs) {
            PhotosPicker(selection: $item, matching: .images) {
                ZStack {
                    if let data, let img = UIImage(data: data) { Image(uiImage: img).resizable().scaledToFill() }
                    else {
                        VStack(spacing: 6) { Image(systemName: "photo.badge.plus").font(.title); Text(LocalizedStringKey(title)).font(AppTypography.subheadline.weight(.medium)) }
                            .foregroundStyle(AppColors.primary)
                    }
                }
                .frame(maxWidth: .infinity).frame(height: 160).background(AppColors.primaryLight).clipShape(RoundedRectangle(cornerRadius: AppRadius.lg))
                .overlay(RoundedRectangle(cornerRadius: AppRadius.lg).stroke(AppColors.border))
            }
            .accessibilityIdentifier("create.cover")
            if data != nil { Button("Remove photo", role: .destructive) { item = nil; onPick(.success(nil)) }.font(AppTypography.caption) }
        }
        .onChange(of: item) { _, newItem in
            guard let newItem else { return }
            Task {
                do { onPick(.success(try await newItem.loadTransferable(type: Data.self))) } catch { onPick(.failure(error)) }
            }
        }
    }
}

struct FieldErrorText: View {
    let message: String?
    var body: some View { if let message { Text(message).font(AppTypography.caption).foregroundStyle(AppColors.error) } }
}

struct FormTextArea: View {
    let title: LocalizedStringKey
    @Binding var text: String
    var limit: Int
    var error: String?
    var identifier: String = ""
    var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.xxs) {
            Text(title).font(AppTypography.subheadline.weight(.medium)).foregroundStyle(AppColors.textPrimary)
            TextField(title, text: $text, axis: .vertical).lineLimit(3...8).padding(AppSpacing.sm)
                .background(AppColors.card, in: RoundedRectangle(cornerRadius: AppRadius.md))
                .overlay(RoundedRectangle(cornerRadius: AppRadius.md).stroke(error == nil ? AppColors.border : AppColors.error))
                .accessibilityIdentifier(identifier)
            HStack { FieldErrorText(message: error); Spacer()
                Text("\(text.count)/\(limit)").font(AppTypography.caption).foregroundStyle(text.count > limit ? AppColors.error : AppColors.textSecondary) }
        }
    }
}

struct CategoryPicker: View {
    @Binding var selection: ActivityCategory
    var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.xs) {
            Text("Category").font(AppTypography.subheadline.weight(.medium)).foregroundStyle(AppColors.textPrimary)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack {
                    ForEach(ActivityCategory.allCases) { c in
                        let on = selection == c
                        Button { selection = c } label: {
                            Label(c.name, systemImage: c.symbol).font(AppTypography.subheadline).padding(.horizontal, AppSpacing.md).frame(minHeight: 44)
                                .background(on ? AppColors.primary : AppColors.card, in: Capsule()).foregroundStyle(on ? AppColors.onPrimary : AppColors.textPrimary)
                                .overlay(Capsule().stroke(on ? .clear : AppColors.border))
                        }.accessibilityAddTraits(on ? .isSelected : []).accessibilityIdentifier("category.\(c.rawValue)")
                    }
                }
            }
        }
    }
}

struct ToggleRow: View {
    let title: LocalizedStringKey
    var subtitle: LocalizedStringKey? = nil
    @Binding var isOn: Bool
    var identifier: String = ""
    var body: some View {
        Toggle(isOn: $isOn) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(AppTypography.body).foregroundStyle(AppColors.textPrimary)
                if let subtitle { Text(subtitle).font(AppTypography.caption).foregroundStyle(AppColors.textSecondary) }
            }
        }.tint(AppColors.primary).accessibilityIdentifier(identifier)
    }
}

extension ActivityDraft {
    /// Presentation-only conversion used by the review screen so it can reuse the standard card.
    var previewActivity: Activity {
        Activity(id: id, title: title.isEmpty ? String(localized: "Untitled activity") : title, summary: description, category: category, startsAt: startsAt,
                 locationName: [venueName, place?.name].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ", "),
                 coordinate: place?.coordinate ?? Coordinate(latitude: 0, longitude: 0), hostName: "You", attendeeCount: 0, capacity: capacity,
                 priceText: (price ?? 0) > 0 ? "$" + (price ?? 0).formatted(.number.precision(.fractionLength(0...2))) : nil, isSaved: false, distanceKm: nil)
    }
}

enum DurationOption {
    static let minutes = [30, 60, 90, 120, 180, 240, 360, 480]
    static func label(_ m: Int) -> String {
        Duration.seconds(m * 60).formatted(.units(allowed: [.hours, .minutes], width: .abbreviated))
    }
}
