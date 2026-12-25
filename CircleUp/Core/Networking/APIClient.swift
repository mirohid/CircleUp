import Foundation

struct APIEnvironment: Sendable {
    let baseURL: URL
    let defaultHeaders: [String: String]
}

protocol APIClientProtocol: Sendable {
    func send<T: Decodable & Sendable>(_ endpoint: APIEndpoint, as type: T.Type) async throws -> T
    func sendVoid(_ endpoint: APIEndpoint) async throws
}

/// URLSession-based client: builds request, attaches auth, validates status, decodes, maps errors, retries safely.
struct APIClient: APIClientProtocol {
    let environment: APIEnvironment
    let session: URLSession
    let tokens: AuthTokenProvider
    var retry = RetryPolicy()
    var decoder: JSONDecoder = .api
    /// Called when an authenticated request is rejected for good (expired session, failed refresh).
    /// The composition root points this at `SessionManager.sessionDidExpire`.
    var onAuthFailure: (@Sendable () async -> Void)?
    private let log = AppLogger(.network)

    init(environment: APIEnvironment, session: URLSession = .shared, tokens: AuthTokenProvider = NoAuthTokenProvider(), retry: RetryPolicy = RetryPolicy()) {
        self.environment = environment; self.session = session; self.tokens = tokens; self.retry = retry
    }

    func send<T: Decodable & Sendable>(_ endpoint: APIEndpoint, as type: T.Type) async throws -> T {
        let data = try await perform(endpoint)
        do { return try decoder.decode(T.self, from: data) } catch {
            log.error(error, context: "decode \(endpoint.path)")
            throw AppError.data(.decoding)
        }
    }

    func sendVoid(_ endpoint: APIEndpoint) async throws { _ = try await perform(endpoint) }

    // MARK: - Internals

    func buildRequest(_ endpoint: APIEndpoint) async throws -> URLRequest {
        guard var comps = URLComponents(url: environment.baseURL.appendingPathComponent(endpoint.path), resolvingAgainstBaseURL: false) else {
            throw AppError.validation(String(localized: "Invalid request."))
        }
        if !endpoint.query.isEmpty { comps.queryItems = endpoint.query.sorted { $0.key < $1.key }.map { URLQueryItem(name: $0.key, value: $0.value) } }
        guard let url = comps.url else { throw AppError.validation(String(localized: "Invalid request.")) }
        var req = URLRequest(url: url, timeoutInterval: 30)
        req.httpMethod = endpoint.method.rawValue
        req.httpBody = endpoint.body
        environment.defaultHeaders.forEach { req.setValue($1, forHTTPHeaderField: $0) }
        endpoint.headers.forEach { req.setValue($1, forHTTPHeaderField: $0) }
        req.setValue(UUID().uuidString, forHTTPHeaderField: "X-Request-ID")
        if let key = endpoint.idempotencyKey { req.setValue(key, forHTTPHeaderField: "Idempotency-Key") }
        if endpoint.requiresAuth, let token = try await tokens.accessToken() {
            req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        return req
    }

    private func perform(_ endpoint: APIEndpoint) async throws -> Data {
        var attempt = 1
        while true {
            do { return try await performOnce(endpoint) } catch {
                let appError = AppError.from(error)
                if endpoint.isRetrySafe, retry.shouldRetry(appError, attempt: attempt) {
                    let delay = retry.delay(attempt: attempt, error: appError)
                    log.info("retrying \(endpoint.method.rawValue) \(endpoint.path) attempt \(attempt + 1)")
                    try await Task.sleep(for: .seconds(delay))
                    attempt += 1
                    continue
                }
                if endpoint.requiresAuth, appError.requiresReauthentication { await onAuthFailure?() }
                throw appError
            }
        }
    }

    private func performOnce(_ endpoint: APIEndpoint) async throws -> Data {
        let request = try await buildRequest(endpoint)
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw AppError.network(.invalidResponse) }
        switch http.statusCode {
        case 200..<300: return data
        case 429:
            let after = (http.value(forHTTPHeaderField: "Retry-After")).flatMap(TimeInterval.init)
            throw AppError.network(.rateLimited(retryAfter: after))
        case 502, 503, 504: throw AppError.network(.serverUnavailable)
        default:
            log.error("HTTP \(http.statusCode) \(endpoint.method.rawValue) \(endpoint.path)")
            throw AppError.http(status: http.statusCode)
        }
    }
}
