import Foundation
import Testing
@testable import CircleUp

final class StubURLProtocol: URLProtocol, @unchecked Sendable {
    nonisolated(unsafe) static var handler: (@Sendable (URLRequest) throws -> (HTTPURLResponse, Data))?
    nonisolated(unsafe) static var requestCount = 0
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        Self.requestCount += 1
        do {
            let (resp, data) = try Self.handler!(request)
            client?.urlProtocol(self, didReceive: resp, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        } catch { client?.urlProtocol(self, didFailWithError: error) }
    }
    override func stopLoading() {}
}

/// Serialised: the stub uses shared static state.
@Suite(.serialized) struct APIClientTests {
    struct Item: Codable, Equatable, Sendable { let displayName: String }

    private func client() -> APIClient {
        let cfg = URLSessionConfiguration.ephemeral
        cfg.protocolClasses = [StubURLProtocol.self]
        StubURLProtocol.requestCount = 0
        return APIClient(environment: .init(baseURL: URL(string: "https://example.test")!, defaultHeaders: [:]),
                         session: URLSession(configuration: cfg),
                         retry: RetryPolicy(maxAttempts: 3, baseDelay: 0.001, maxDelay: 0.002))
    }
    private func respond(_ status: Int, _ body: String = "{}", headers: [String: String] = [:]) -> @Sendable (URLRequest) throws -> (HTTPURLResponse, Data) {
        { req in (HTTPURLResponse(url: req.url!, statusCode: status, httpVersion: nil, headerFields: headers)!, Data(body.utf8)) }
    }

    @Test func decodesSnakeCaseSuccess() async throws {
        StubURLProtocol.handler = respond(200, #"{"display_name":"Sam"}"#)
        let item = try await client().send(APIEndpoint(path: "x"), as: Item.self)
        #expect(item == Item(displayName: "Sam"))
    }
    @Test func decodingFailureIsTyped() async {
        StubURLProtocol.handler = respond(200, #"{"nope":1}"#)
        await #expect(throws: AppError.data(.decoding)) { try await client().send(APIEndpoint(path: "x"), as: Item.self) }
    }
    @Test func unauthorizedIsNotRetried() async {
        StubURLProtocol.handler = respond(401)
        await #expect(throws: AppError.http(status: 401)) { try await client().sendVoid(APIEndpoint(path: "x")) }
        #expect(StubURLProtocol.requestCount == 1)
    }
    @Test func serverErrorRetriesIdempotentRequests() async {
        StubURLProtocol.handler = respond(503)
        await #expect(throws: AppError.network(.serverUnavailable)) { try await client().sendVoid(APIEndpoint(path: "x")) }
        #expect(StubURLProtocol.requestCount == 3)
    }
    @Test func nonIdempotentPostIsNeverRetried() async {
        StubURLProtocol.handler = respond(503)
        await #expect(throws: AppError.self) { try await client().sendVoid(APIEndpoint(path: "x", method: .post)) }
        #expect(StubURLProtocol.requestCount == 1)
    }
    @Test func rateLimitCarriesRetryAfter() async {
        StubURLProtocol.handler = respond(429, headers: ["Retry-After": "2"])
        await #expect(throws: AppError.network(.rateLimited(retryAfter: 2))) { try await client().sendVoid(APIEndpoint(path: "x", method: .post)) }
    }
    @Test func offlineMapsToTypedError() async {
        StubURLProtocol.handler = { _ in throw URLError(.notConnectedToInternet) }
        await #expect(throws: AppError.network(.offline)) { try await client().sendVoid(APIEndpoint(path: "x", method: .post)) }
    }

    // MARK: Request building

    private struct FixedToken: AuthTokenProvider { func accessToken() async throws -> String? { "tok-1" } }
    private actor Counter { private(set) var value = 0; func increment() { value += 1 } }

    @Test func requestsCarryAuthIdempotencyAndSortedQuery() async throws {
        let c = APIClient(environment: .init(baseURL: URL(string: "https://example.test/v1")!, defaultHeaders: ["apikey": "anon", "X-Client": "ios"]), tokens: FixedToken())
        let req = try await c.buildRequest(APIEndpoint(path: "activities", method: .post, query: ["b": "2", "a": "1"], headers: ["X-Client": "override"], body: Data("{}".utf8), idempotencyKey: "key-9"))
        #expect(req.url?.absoluteString == "https://example.test/v1/activities?a=1&b=2")
        #expect(req.httpMethod == "POST" && req.httpBody == Data("{}".utf8))
        #expect(req.value(forHTTPHeaderField: "Authorization") == "Bearer tok-1")
        #expect(req.value(forHTTPHeaderField: "Idempotency-Key") == "key-9")
        #expect(req.value(forHTTPHeaderField: "apikey") == "anon" && req.value(forHTTPHeaderField: "X-Client") == "override")
        #expect(req.value(forHTTPHeaderField: "X-Request-ID")?.isEmpty == false)

        let open = try await c.buildRequest(APIEndpoint(path: "health", requiresAuth: false))
        #expect(open.value(forHTTPHeaderField: "Authorization") == nil && open.value(forHTTPHeaderField: "Idempotency-Key") == nil)
        #expect(open.url?.query == nil)
        let anonymous = try await client().buildRequest(APIEndpoint(path: "me"))          // signed out: no empty Bearer header
        #expect(anonymous.value(forHTTPHeaderField: "Authorization") == nil)
    }

    @Test func aRejectedSessionIsReportedOnceAndOnlyForSignedInCalls() async {
        let hits = Counter()
        let c: APIClient = { var c = client(); c.onAuthFailure = { await hits.increment() }; return c }()
        StubURLProtocol.handler = respond(401)
        await #expect(throws: AppError.http(status: 401)) { try await c.sendVoid(APIEndpoint(path: "me")) }
        #expect(await hits.value == 1)
        await #expect(throws: AppError.http(status: 401)) { try await c.sendVoid(APIEndpoint(path: "login", method: .post, requiresAuth: false)) }
        #expect(await hits.value == 1)                                  // a wrong password is not an expired session
        StubURLProtocol.handler = respond(403)
        await #expect(throws: AppError.http(status: 403)) { try await c.sendVoid(APIEndpoint(path: "me")) }
        StubURLProtocol.handler = respond(503)
        await #expect(throws: AppError.network(.serverUnavailable)) { try await c.sendVoid(APIEndpoint(path: "me")) }
        #expect(await hits.value == 1)
    }

    @Test func retriesStopAsSoonAsARequestSucceeds() async throws {
        StubURLProtocol.handler = { req in
            let n = StubURLProtocol.requestCount
            return (HTTPURLResponse(url: req.url!, statusCode: n < 3 ? 503 : 200, httpVersion: nil, headerFields: nil)!, Data(#"{"display_name":"Ok"}"#.utf8))
        }
        let item = try await client().send(APIEndpoint(path: "x"), as: Item.self)
        #expect(item == Item(displayName: "Ok") && StubURLProtocol.requestCount == 3)
    }

    @Test func idempotentPostsAreRetried() async {
        StubURLProtocol.handler = respond(503)
        await #expect(throws: AppError.network(.serverUnavailable)) { try await client().sendVoid(APIEndpoint(path: "x", method: .post, idempotencyKey: "k")) }
        #expect(StubURLProtocol.requestCount == 3)
    }

    @Test func otherStatusCodesKeepTheirNumber() async {
        for status in [400, 403, 404, 409, 500] {
            StubURLProtocol.handler = respond(status)
            await #expect(throws: AppError.http(status: status)) { try await client().sendVoid(APIEndpoint(path: "x", method: .post)) }
        }
    }
}
