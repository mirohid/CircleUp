import MapKit

/// Finds cities and neighbourhoods by name.
protocol PlaceSearchProvider: Sendable {
    func search(_ query: String) async throws -> [DiscoveryPlace]
}

/// One search result before it becomes a `DiscoveryPlace` (kept separate so naming/de-duplication is testable).
struct PlaceCandidate: Equatable, Sendable {
    var subLocality: String?; var locality: String?; var administrativeArea: String?; var country: String?
    var latitude: Double; var longitude: Double
}

enum PlaceSearchMapper {
    /// City-level results only, named "City, Region" (or "Area, City"), without duplicates, in the order returned.
    static func places(from candidates: [PlaceCandidate], limit: Int = 12) -> [DiscoveryPlace] {
        var seen = Set<String>(); var out: [DiscoveryPlace] = []
        for c in candidates {
            guard c.locality != nil || c.subLocality != nil,
                  let name = ApproximateLocation.name(subLocality: c.subLocality, locality: c.locality, administrativeArea: c.administrativeArea, country: c.country),
                  seen.insert(name.lowercased()).inserted else { continue }
            let coordinate = ApproximateLocation.round(CLLocationCoordinate2D(latitude: c.latitude, longitude: c.longitude))
            out.append(DiscoveryPlace(id: "place:\(coordinate.latitude),\(coordinate.longitude)", name: name, coordinate: coordinate))
            if out.count == limit { break }
        }
        return out
    }
}

/// Apple Maps search: as-you-type suggestions (so partial names work), each resolved to a city-level place.
/// Needs a network connection.
struct MapKitPlaceSearch: PlaceSearchProvider {
    func search(_ query: String) async throws -> [DiscoveryPlace] {
        let candidates = try await Self.candidates(for: query)
        return PlaceSearchMapper.places(from: candidates)
    }

    @MainActor private static func candidates(for query: String) async throws -> [PlaceCandidate] {
        do {
            let suggestions = try await SuggestionFetcher().suggestions(for: query)
            var out: [PlaceCandidate] = []
            for suggestion in suggestions.prefix(6) {
                try Task.checkCancellation()
                let request = MKLocalSearch.Request(completion: suggestion)
                request.resultTypes = .address
                guard let item = try? await MKLocalSearch(request: request).start().mapItems.first else { continue }
                let p = item.placemark
                // Keep the neighbourhood only when the suggestion itself is one; a city result is named by its city.
                let isArea = p.subLocality != nil && suggestion.title.localizedCaseInsensitiveContains(p.subLocality ?? "")
                out.append(PlaceCandidate(subLocality: isArea ? p.subLocality : nil, locality: p.locality, administrativeArea: p.administrativeArea, country: p.country,
                                          latitude: p.coordinate.latitude, longitude: p.coordinate.longitude))
            }
            return out
        } catch is CancellationError {
            throw AppError.cancelled
        } catch let error as MKError where error.code == .placemarkNotFound {
            return []
        } catch let error as MKError where error.code == .loadingThrottled {
            throw AppError.network(.rateLimited(retryAfter: nil))
        } catch let error as AppError {
            throw error
        } catch {
            throw AppError.network(.serverUnavailable)
        }
    }
}

/// One-shot wrapper around `MKLocalSearchCompleter`.
@MainActor
private final class SuggestionFetcher: NSObject, MKLocalSearchCompleterDelegate {
    private let completer = MKLocalSearchCompleter()
    private var continuation: CheckedContinuation<Void, Error>?

    func suggestions(for query: String) async throws -> [MKLocalSearchCompletion] {
        completer.delegate = self
        completer.resultTypes = .address
        if #available(iOS 18.0, *) { completer.addressFilter = MKAddressFilter(including: [.locality, .subLocality]) }
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { cont in
                continuation = cont
                completer.queryFragment = query
                Task { [weak self] in
                    try? await Task.sleep(for: .seconds(10))
                    self?.finish(.failure(AppError.network(.timeout)))
                }
            }
        } onCancel: {
            Task { @MainActor [weak self] in self?.completer.cancel(); self?.finish(.failure(CancellationError())) }
        }
        return completer.results
    }

    private func finish(_ result: Result<Void, Error>) {
        guard let cont = continuation else { return }
        continuation = nil
        cont.resume(with: result)
    }

    nonisolated func completerDidUpdateResults(_ completer: MKLocalSearchCompleter) {
        Task { @MainActor in self.finish(.success(())) }
    }
    nonisolated func completer(_ completer: MKLocalSearchCompleter, didFailWithError error: Error) {
        let notFound = (error as? MKError)?.code == .placemarkNotFound
        Task { @MainActor in self.finish(notFound ? .success(()) : .failure(AppError.network(.serverUnavailable))) }
    }
}
