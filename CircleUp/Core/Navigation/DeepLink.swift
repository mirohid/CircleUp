import Foundation

/// `circleup://activity/<id>` etc. Parsing is strict: unknown hosts/ids are rejected, never force-unwrapped.
enum DeepLink: Equatable, Sendable {
    case activity(String), circle(String), user(String), conversation(String)

    init?(url: URL) {
        guard url.scheme == Self.scheme, let host = url.host() else { return nil }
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

    static let scheme = "circleup"

    /// The shareable URL for this link. `nil` when the id isn't one this app would accept back.
    var url: URL? {
        let (host, id): (String, String) = switch self {
        case .activity(let id): ("activity", id)
        case .circle(let id): ("circle", id)
        case .user(let id): ("user", id)
        case .conversation(let id): ("chat", id)
        }
        var c = URLComponents(); c.scheme = Self.scheme; c.host = host; c.path = "/" + id
        guard let url = c.url, DeepLink(url: url) == self else { return nil }
        return url
    }
}
