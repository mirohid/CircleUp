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
}
