import Foundation

/// Explicit screen state; avoids piles of unrelated Booleans.
enum LoadState<Value: Sendable>: Sendable {
    case idle
    case loading
    case loaded(Value)
    case empty
    case failed(AppError)

    var value: Value? { if case .loaded(let v) = self { v } else { nil } }
    var isLoading: Bool { if case .loading = self { true } else { false } }
    var isEmpty: Bool { if case .empty = self { true } else { false } }
    var error: AppError? { if case .failed(let e) = self { e } else { nil } }
}
