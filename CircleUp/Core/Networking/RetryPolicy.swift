import Foundation

/// Bounded exponential backoff with jitter; honours Retry-After.
struct RetryPolicy: Sendable {
    var maxAttempts = 3
    var baseDelay: TimeInterval = 0.5
    var maxDelay: TimeInterval = 8

    static let none = RetryPolicy(maxAttempts: 1)

    func shouldRetry(_ error: AppError, attempt: Int) -> Bool {
        guard attempt < maxAttempts, error.isRetryable else { return false }
        return true
    }

    func delay(attempt: Int, error: AppError) -> TimeInterval {
        if case .network(.rateLimited(let retryAfter?)) = error { return min(retryAfter, maxDelay * 4) }
        let exp = min(maxDelay, baseDelay * pow(2, Double(attempt - 1)))
        return exp * Double.random(in: 0.5...1.0)
    }
}
