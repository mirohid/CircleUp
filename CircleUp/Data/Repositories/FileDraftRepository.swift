import Foundation

/// Persists unpublished drafts on device (Application Support, file-protected, excluded from backup).
/// Covers are stored as sibling files so the JSON index stays small.
actor FileDraftRepository: DraftRepository {
    private struct ActivityDTO: Codable {
        var id: String, title: String, description: String, category: String, startsAt: Date, durationMinutes: Int
        var venueName: String, placeID: String?, placeName: String?, latitude: Double?, longitude: Double?
        var exactAddress: String, capacity: Int?, price: Double?, requiresApproval: Bool, updatedAt: Date
    }
    private struct CircleDTO: Codable {
        var id: String, name: String, summary: String, category: String, isPrivate: Bool, requiresApproval: Bool, rules: [String], updatedAt: Date
    }
    private struct Index: Codable { var activities: [ActivityDTO] = []; var circles: [CircleDTO] = [] }

    private let directory: URL
    private var index: Index?

    init(directory: URL) { self.directory = directory }

    static func defaultDirectory(for userScope: String = "current") -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("Drafts", isDirectory: true).appendingPathComponent(userScope, isDirectory: true)
    }

    func drafts() throws -> [Draft] {
        let idx = try loadIndex()
        return idx.activities.map { .activity(activity($0)) } + idx.circles.map { .circle(circle($0)) }
    }

    func save(_ draft: Draft) throws {
        var idx = try loadIndex()
        switch draft {
        case .activity(let d):
            idx.activities.removeAll { $0.id == d.id }
            idx.activities.append(ActivityDTO(id: d.id, title: d.title, description: d.description, category: d.category.rawValue, startsAt: d.startsAt,
                durationMinutes: d.durationMinutes, venueName: d.venueName, placeID: d.place?.id, placeName: d.place?.name,
                latitude: d.place?.coordinate.latitude, longitude: d.place?.coordinate.longitude, exactAddress: d.exactAddress,
                capacity: d.capacity, price: d.price, requiresApproval: d.requiresApproval, updatedAt: d.updatedAt))
            try writeCover(d.coverImage, id: d.id)
        case .circle(let d):
            idx.circles.removeAll { $0.id == d.id }
            idx.circles.append(CircleDTO(id: d.id, name: d.name, summary: d.summary, category: d.category.rawValue, isPrivate: d.isPrivate,
                requiresApproval: d.requiresApproval, rules: d.rules, updatedAt: d.updatedAt))
            try writeCover(d.coverImage, id: d.id)
        }
        try persist(idx)
    }

    func delete(id: String) throws {
        var idx = try loadIndex()
        idx.activities.removeAll { $0.id == id }; idx.circles.removeAll { $0.id == id }
        try? FileManager.default.removeItem(at: coverURL(id))
        try persist(idx)
    }

    func clear() {
        try? FileManager.default.removeItem(at: directory)
        index = nil
    }

    // MARK: - Mapping (DTO <-> domain)

    private func activity(_ d: ActivityDTO) -> ActivityDraft {
        var a = ActivityDraft()
        a.id = d.id; a.title = d.title; a.description = d.description; a.category = ActivityCategory(serverValue: d.category)
        a.startsAt = d.startsAt; a.durationMinutes = d.durationMinutes; a.venueName = d.venueName; a.exactAddress = d.exactAddress
        a.capacity = d.capacity; a.price = d.price; a.requiresApproval = d.requiresApproval; a.updatedAt = d.updatedAt
        if let pid = d.placeID, let name = d.placeName, let lat = d.latitude, let lon = d.longitude {
            a.place = DiscoveryPlace(id: pid, name: name, coordinate: Coordinate(latitude: lat, longitude: lon))
        }
        a.coverImage = try? Data(contentsOf: coverURL(d.id))
        return a
    }

    private func circle(_ d: CircleDTO) -> CircleDraft {
        var c = CircleDraft()
        c.id = d.id; c.name = d.name; c.summary = d.summary; c.category = ActivityCategory(serverValue: d.category)
        c.isPrivate = d.isPrivate; c.requiresApproval = d.requiresApproval; c.rules = d.rules; c.updatedAt = d.updatedAt
        c.coverImage = try? Data(contentsOf: coverURL(d.id))
        return c
    }

    // MARK: - Storage

    private var indexURL: URL { directory.appendingPathComponent("index.json") }
    private func coverURL(_ id: String) -> URL { directory.appendingPathComponent("\(id).cover") }

    private func loadIndex() throws -> Index {
        if let index { return index }
        guard let data = try? Data(contentsOf: indexURL) else { index = Index(); return Index() }
        // A corrupt index must not brick the Create flow: start clean instead of throwing forever.
        let idx = (try? JSONDecoder().decode(Index.self, from: data)) ?? Index()
        index = idx
        return idx
    }

    private func persist(_ idx: Index) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        var dir = directory
        var values = URLResourceValues(); values.isExcludedFromBackup = true
        try? dir.setResourceValues(values)
        try JSONEncoder().encode(idx).write(to: indexURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        index = idx
    }

    private func writeCover(_ data: Data?, id: String) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        if let data { try data.write(to: coverURL(id), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication]) }
        else { try? FileManager.default.removeItem(at: coverURL(id)) }
    }
}
