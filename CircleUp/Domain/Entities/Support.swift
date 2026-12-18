import Foundation

struct FAQ: Identifiable, Hashable, Sendable {
    let id: String
    let question: String
    let answer: String
}

enum SupportTopic: String, CaseIterable, Identifiable, Sendable {
    case account, activities, circles, safety, bug, other
    var id: String { rawValue }
    var name: String {
        switch self {
        case .account: String(localized: "My account")
        case .activities: String(localized: "Activities")
        case .circles: String(localized: "Circles")
        case .safety: String(localized: "Safety concern")
        case .bug: String(localized: "Something isn't working")
        case .other: String(localized: "Something else")
        }
    }
}

enum SupportRules { static let minMessage = 10, maxMessage = 1000 }
