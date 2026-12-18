import Foundation

/// Presentation model for an activity card; keeps formatting out of views and domain.
struct ActivityCardModel: Identifiable, Hashable {
    let id: String
    let title: String
    let categoryName: String
    let symbol: String
    let dateText: String
    let locationText: String
    let distanceText: String?
    let spotsText: String
    let priceText: String
    let isSaved: Bool
    let isFull: Bool

    init(_ a: Activity) {
        id = a.id; title = a.title; categoryName = a.category.name; symbol = a.category.symbol
        dateText = a.startsAt.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day().hour().minute())
        locationText = a.locationName
        distanceText = a.distanceKm.map { Measurement(value: $0, unit: UnitLength.kilometers).formatted(.measurement(width: .abbreviated, usage: .road, numberFormatStyle: .number.precision(.fractionLength(0...1)))) }
        if let left = a.spotsLeft { spotsText = left == 0 ? String(localized: "Full") : String(localized: "\(left) spots left") }
        else { spotsText = String(localized: "\(a.attendeeCount) going") }
        priceText = a.priceText ?? String(localized: "Free")
        isSaved = a.isSaved; isFull = a.isFull
    }
}
