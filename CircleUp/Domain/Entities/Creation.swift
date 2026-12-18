import Foundation

/// Fields that can fail validation; lets screens show errors next to the right input.
enum DraftField: Hashable, Sendable { case title, description, startsAt, duration, venue, place, capacity, price, name, summary, rules, body, poll, circle }

struct ActivityDraft: Equatable, Identifiable, Sendable {
    var id = UUID().uuidString
    var title = ""
    var description = ""
    var category: ActivityCategory = .social
    var startsAt: Date = Calendar.current.date(bySettingHour: 18, minute: 0, second: 0, of: Date().addingTimeInterval(86400)) ?? Date().addingTimeInterval(86400)
    var durationMinutes = 120
    /// Public venue name and approximate area.
    var venueName = ""
    var place: DiscoveryPlace?
    /// Private: only shared with participants after they join.
    var exactAddress = ""
    var capacity: Int?
    /// `nil` means free.
    var price: Double?
    var requiresApproval = false
    var coverImage: Data?
    var updatedAt = Date()

    var isBlank: Bool { title.isEmpty && description.isEmpty && venueName.isEmpty && coverImage == nil }
}

struct CircleDraft: Equatable, Identifiable, Sendable {
    var id = UUID().uuidString
    var name = ""
    var summary = ""
    var category: ActivityCategory = .social
    var isPrivate = false
    var requiresApproval = false
    var rules: [String] = []
    var coverImage: Data?
    var updatedAt = Date()

    var isBlank: Bool { name.isEmpty && summary.isEmpty && rules.isEmpty && coverImage == nil }
}

struct PostDraft: Equatable, Sendable {
    enum Kind: String, CaseIterable, Identifiable, Sendable { case post, poll, announcement; var id: String { rawValue } }
    var circleID: String?
    var kind: Kind = .post
    var body = ""
    var image: Data?
    var pollOptions = ["", ""]
}

/// A saved, unpublished item.
enum Draft: Identifiable, Equatable, Sendable {
    case activity(ActivityDraft)
    case circle(CircleDraft)
    var id: String { switch self { case .activity(let d): d.id; case .circle(let d): d.id } }
    var updatedAt: Date { switch self { case .activity(let d): d.updatedAt; case .circle(let d): d.updatedAt } }
}

/// Pure validation shared by client and (mirrored on) server.
enum DraftValidator {
    static let minLeadTime: TimeInterval = 15 * 60

    static func activityBasics(_ d: ActivityDraft, now: Date) -> [DraftField: String] {
        var e: [DraftField: String] = [:]
        let title = d.title.trimmingCharacters(in: .whitespacesAndNewlines)
        if !(3...80).contains(title.count) { e[.title] = String(localized: "Title must be 3–80 characters.") }
        if d.description.count > 1000 { e[.description] = String(localized: "Keep the description under 1,000 characters.") }
        if d.startsAt < now.addingTimeInterval(minLeadTime) { e[.startsAt] = String(localized: "Start time must be at least 15 minutes from now.") }
        if !(15...720).contains(d.durationMinutes) { e[.duration] = String(localized: "Duration must be between 15 minutes and 12 hours.") }
        return e
    }

    static func activityLogistics(_ d: ActivityDraft) -> [DraftField: String] {
        var e: [DraftField: String] = [:]
        if d.venueName.trimmingCharacters(in: .whitespacesAndNewlines).count < 2 { e[.venue] = String(localized: "Enter where it's happening.") }
        if d.place == nil { e[.place] = String(localized: "Choose a city or area.") }
        if let c = d.capacity, !(2...500).contains(c) { e[.capacity] = String(localized: "Capacity must be between 2 and 500.") }
        if let p = d.price, !(0...1000).contains(p) { e[.price] = String(localized: "Price must be between 0 and 1,000.") }
        return e
    }

    static func circle(_ d: CircleDraft) -> [DraftField: String] {
        var e: [DraftField: String] = [:]
        if !(3...50).contains(d.name.trimmingCharacters(in: .whitespacesAndNewlines).count) { e[.name] = String(localized: "Name must be 3–50 characters.") }
        if !(10...300).contains(d.summary.trimmingCharacters(in: .whitespacesAndNewlines).count) { e[.summary] = String(localized: "Describe your Circle in 10–300 characters.") }
        if d.rules.count > 5 || d.rules.contains(where: { $0.trimmingCharacters(in: .whitespaces).isEmpty || $0.count > 100 }) {
            e[.rules] = String(localized: "Up to 5 rules, each 1–100 characters.")
        }
        return e
    }

    static func post(_ d: PostDraft) -> [DraftField: String] {
        var e: [DraftField: String] = [:]
        if d.circleID == nil { e[.circle] = String(localized: "Choose a Circle.") }
        let body = d.body.trimmingCharacters(in: .whitespacesAndNewlines)
        if d.body.count > 2000 { e[.body] = String(localized: "Posts can be up to 2,000 characters.") }
        if d.kind == .poll {
            if body.isEmpty { e[.body] = String(localized: "Ask a question for your poll.") }
            let options = d.pollOptions.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            if options.contains(where: \.isEmpty) || !(2...4).contains(options.count) || Set(options.map { $0.lowercased() }).count != options.count || options.contains(where: { $0.count > 60 }) {
                e[.poll] = String(localized: "Add 2–4 different options, up to 60 characters each.")
            }
        } else if body.isEmpty && d.image == nil { e[.body] = String(localized: "Write something or add a photo.") }
        return e
    }
}
