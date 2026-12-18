import Foundation
import Observation

/// Shared submit plumbing: duplicate-tap prevention and typed error surfacing.
@MainActor @Observable
class FormViewModel {
    private(set) var isSubmitting = false
    var error: AppError?

    /// Runs `work` once at a time; returns nil on failure (error is stored for display, input preserved).
    func submit<T: Sendable>(_ work: () async throws -> T) async -> T? {
        guard !isSubmitting else { return nil }
        isSubmitting = true; error = nil
        defer { isSubmitting = false }
        do { return try await work() } catch {
            let e = AppError.from(error)
            if e != .cancelled { self.error = e; AppLogger(.error).error(error, context: "\(Self.self) submit") }
            return nil
        }
    }
}
