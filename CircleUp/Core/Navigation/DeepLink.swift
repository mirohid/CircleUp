import Foundation

/// `circleup://activity/<id>` etc. Parsing is strict: unknown hosts/ids are rejected, never force-unwrapped.
enum DeepLink: Equatable, Sendable {
    case activity(String), circle(String), user(String), conversation(String)

    init?(url: URL) {
        guard url.scheme == "circleup", let host = url.host() else { return nil }
        let id = url.pathComponents.dropFirst().first ?? ""
        guard !id.isEmpty, id.count <= 64, id.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" }) else { return nil }
        switch host {
        case "activity": self = .activity(id)
        case "circle": self = .circle(id)
        case "user": self = .user(id)
        case "chat": self = .conversation(id)
        default: return nil
        }
    }
}
