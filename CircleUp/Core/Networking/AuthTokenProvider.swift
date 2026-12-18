import Foundation

/// Supplies the current access token. With Supabase, the SDK owns refresh/storage; this protocol only reads it.
protocol AuthTokenProvider: Sendable {
    func accessToken() async throws -> String?
}

struct NoAuthTokenProvider: AuthTokenProvider {
    func accessToken() async throws -> String? { nil }
}
