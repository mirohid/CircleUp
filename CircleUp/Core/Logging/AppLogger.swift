import OSLog

/// Structured logging. Never pass passwords, tokens, message bodies or precise locations.
struct AppLogger: Sendable {
    enum Category: String { case app, network, auth, upload, error, navigation }
    private let logger: Logger

    init(_ category: Category) {
        logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "CircleUp", category: category.rawValue)
    }
    func debug(_ message: String) { logger.debug("\(message, privacy: .public)") }
    func info(_ message: String) { logger.info("\(message, privacy: .public)") }
    func error(_ message: String) { logger.error("\(message, privacy: .public)") }
    func error(_ error: Error, context: String) {
        logger.error("\(context, privacy: .public): \(String(describing: type(of: error)), privacy: .public)")
    }
}
