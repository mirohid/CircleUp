import Foundation

enum HTTPMethod: String, Sendable { case get = "GET", post = "POST", put = "PUT", patch = "PATCH", delete = "DELETE" }

/// Describes one REST request. Endpoints are declared by the data layer per feature.
struct APIEndpoint: Sendable {
    var path: String
    var method: HTTPMethod = .get
    var query: [String: String] = [:]
    var headers: [String: String] = [:]
    var body: Data? = nil
    /// Only set for mutations the backend de-duplicates; enables safe retry.
    var idempotencyKey: String? = nil
    var requiresAuth = true

    /// Safe to retry automatically?
    var isRetrySafe: Bool {
        switch method {
        case .get, .put, .delete: true
        case .post, .patch: idempotencyKey != nil
        }
    }

    static func json<T: Encodable>(_ path: String, method: HTTPMethod, body: T, encoder: JSONEncoder = .api, idempotencyKey: String? = nil) throws -> APIEndpoint {
        APIEndpoint(path: path, method: method, headers: ["Content-Type": "application/json"], body: try encoder.encode(body), idempotencyKey: idempotencyKey)
    }
}

extension JSONEncoder {
    static var api: JSONEncoder { let e = JSONEncoder(); e.dateEncodingStrategy = .iso8601; e.keyEncodingStrategy = .convertToSnakeCase; return e }
}
extension JSONDecoder {
    static var api: JSONDecoder {
        let d = JSONDecoder()
        d.keyDecodingStrategy = .convertFromSnakeCase
        d.dateDecodingStrategy = .custom { decoder in
            let s = try decoder.singleValueContainer().decode(String.self)
            let f = ISO8601DateFormatter()
            f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            if let date = f.date(from: s) { return date }
            f.formatOptions = [.withInternetDateTime]
            if let date = f.date(from: s) { return date }
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Invalid date"))
        }
        return d
    }
}
