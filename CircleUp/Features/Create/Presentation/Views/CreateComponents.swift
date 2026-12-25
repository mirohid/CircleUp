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

struct CategoryPicker: View {
    @Binding var selection: ActivityCategory
    var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.xs) {
            Text("Category").appFieldLabel()
            ScrollView(.horizontal, showsIndicators: false) {
                HStack {
                    ForEach(ActivityCategory.allCases) { c in
                        SelectableChip(title: c.name, systemImage: c.symbol, isSelected: selection == c) { selection = c }
                            .accessibilityIdentifier("category.\(c.rawValue)")
                    }
                }
            }
        }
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
