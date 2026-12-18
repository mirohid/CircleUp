import Foundation


struct CircleSummary: Identifiable, Hashable, Sendable {
    let id: String
    let name: String
    let summary: String
    let category: ActivityCategory
    let memberCount: Int
    var isMember: Bool
}
