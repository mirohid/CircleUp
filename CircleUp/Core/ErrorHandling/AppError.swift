import Foundation

/// Single typed error surfaced to the presentation layer. Raw network/SDK errors never leave the data layer.
enum AppError: Error, Equatable, Sendable {
    enum Network: Equatable, Sendable { case offline, timeout, dns, connectionLost, serverUnavailable, rateLimited(retryAfter: TimeInterval?), invalidResponse }
    enum Auth: Equatable, Sendable { case invalidCredentials, sessionExpired, refreshFailed, emailNotVerified, accountDisabled, oauthFailed, invalidOTP, emailTaken }
    enum Upload: Equatable, Sendable { case tooLarge, unsupportedFormat, permissionDenied, interrupted, storageFailure, timeout }
    enum Business: Equatable, Sendable {
        case activityFull, activityCancelled, alreadyJoined, alreadyRequested, circlePrivate
        case alreadyMember, connectionExists, userBlocked, permissionDenied, messageUnavailable
    }
    enum Data: Equatable, Sendable { case decoding, missingField(String), invalidIdentifier, duplicate, conflict, notFound }

    case network(Network)
    case http(status: Int)
    case auth(Auth)
    case data(Data)
    case upload(Upload)
    case business(Business)
    case validation(String)
    case cancelled
    case unknown

    /// Whether offering a "Retry" action makes sense.
    var isRetryable: Bool {
        switch self {
        case .network: true
        case .http(let s): s >= 500 || s == 429
        case .upload(let u): u == .interrupted || u == .timeout || u == .storageFailure
        default: false
        }
    }

    var requiresReauthentication: Bool {
        if case .auth(let a) = self { return a == .sessionExpired || a == .refreshFailed }
        if case .http(401) = self { return true }
        return false
    }

    /// User-friendly, localisable message. Never contains server internals.
    var userMessage: String {
        switch self {
        case .network(let n):
            switch n {
            case .offline: String(localized: "You're offline. Check your connection and try again.")
            case .timeout: String(localized: "The request timed out. Please try again.")
            case .dns, .connectionLost: String(localized: "We couldn't reach CircleUp. Please try again.")
            case .serverUnavailable: String(localized: "CircleUp is temporarily unavailable. Please try again soon.")
            case .rateLimited: String(localized: "Too many requests. Please wait a moment.")
            case .invalidResponse: String(localized: "We got an unexpected response. Please try again.")
            }
        case .http(let s):
            switch s {
            case 400, 422: String(localized: "Some information looks invalid. Please review and try again.")
            case 401: String(localized: "Your session has expired. Please sign in again.")
            case 403: String(localized: "You don't have permission to do that.")
            case 404: String(localized: "We couldn't find what you were looking for.")
            case 409: String(localized: "That conflicts with existing data.")
            case 429: String(localized: "Too many requests. Please wait a moment.")
            default: String(localized: "Something went wrong on our side. Please try again.")
            }
        case .auth(let a):
            switch a {
            case .invalidCredentials: String(localized: "Incorrect email or password.")
            case .sessionExpired, .refreshFailed: String(localized: "Your session has expired. Please sign in again.")
            case .emailNotVerified: String(localized: "Please verify your email to continue.")
            case .accountDisabled: String(localized: "This account has been disabled.")
            case .oauthFailed: String(localized: "Sign in was not completed. Please try again.")
            case .invalidOTP: String(localized: "That code isn't right or has expired.")
            case .emailTaken: String(localized: "An account with this email already exists.")
            }
        case .data(let d):
            switch d {
            case .notFound: String(localized: "We couldn't find that.")
            case .duplicate, .conflict: String(localized: "That already exists.")
            default: String(localized: "We couldn't read the data we received. Please try again.")
            }
        case .upload(let u):
            switch u {
            case .tooLarge: String(localized: "That image is too large.")
            case .unsupportedFormat: String(localized: "That file type isn't supported.")
            case .permissionDenied: String(localized: "CircleUp doesn't have permission to access that.")
            case .interrupted, .timeout, .storageFailure: String(localized: "The upload didn't finish. Please try again.")
            }
        case .business(let b):
            switch b {
            case .activityFull: String(localized: "This activity is full.")
            case .activityCancelled: String(localized: "This activity was cancelled.")
            case .alreadyJoined: String(localized: "You've already joined.")
            case .alreadyRequested: String(localized: "You've already requested to join.")
            case .circlePrivate: String(localized: "This Circle is private.")
            case .alreadyMember: String(localized: "You're already a member.")
            case .connectionExists: String(localized: "You're already connected or have a pending request.")
            case .userBlocked: String(localized: "This action isn't available.")
            case .permissionDenied: String(localized: "You don't have permission to do that.")
            case .messageUnavailable: String(localized: "This message is no longer available.")
            }
        case .validation(let m): m
        case .cancelled: ""
        case .unknown: String(localized: "Something went wrong. Please try again.")
        }
    }

    /// Normalises any thrown error into an `AppError`.
    static func from(_ error: Error) -> AppError {
        if let e = error as? AppError { return e }
        if error is CancellationError { return .cancelled }
        if let u = error as? URLError {
            switch u.code {
            case .notConnectedToInternet, .dataNotAllowed: return .network(.offline)
            case .timedOut: return .network(.timeout)
            case .cannotFindHost, .dnsLookupFailed: return .network(.dns)
            case .networkConnectionLost: return .network(.connectionLost)
            case .cannotConnectToHost: return .network(.serverUnavailable)
            case .cancelled: return .cancelled
            default: return .network(.invalidResponse)
            }
        }
        if error is DecodingError { return .data(.decoding) }
        return .unknown
    }
}
