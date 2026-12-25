import Foundation
import Observation

struct ProfileOverview: Sendable { let profile: MyProfile; let stats: ProfileStats }

@MainActor @Observable
final class MyProfileViewModel {
    private(set) var state: LoadState<ProfileOverview> = .idle
    private let useCases: ProfileUseCases
    init(useCases: ProfileUseCases) { self.useCases = useCases }

    func load() async {
        if state.value == nil { state = .loading }
        do {
            async let p = useCases.profile()
            async let s = useCases.stats()
            state = .loaded(ProfileOverview(profile: try await p, stats: try await s))
        } catch {
            let e = AppError.from(error)
            if e != .cancelled, state.value == nil { state = .failed(e) }       // keep showing what we have if a refresh fails
        }
    }
}

@MainActor @Observable
final class EditProfileViewModel: FormViewModel {
    var displayName = ""
    var username = ""
    var bio = ""
    var city = ""
    private(set) var newAvatar: Data?
    var removeAvatar = false
    private(set) var loadState: LoadState<MyProfile> = .idle
    private(set) var showErrors = false
    private(set) var usernameTaken = false
    private var original: MyProfile?
    private let useCases: ProfileUseCases
    private let onSaved: (MyProfile) -> Void

    init(useCases: ProfileUseCases, onSaved: @escaping (MyProfile) -> Void = { _ in }) { self.useCases = useCases; self.onSaved = onSaved }

    func load() async {
        loadState = .loading
        do {
            let p = try await useCases.profile()
            original = p; displayName = p.displayName; username = p.username; bio = p.bio; city = p.city
            newAvatar = nil; removeAvatar = false
            loadState = .loaded(p)
        } catch { loadState = .failed(AppError.from(error)) }
    }

    var avatarPreview: Data? { removeAvatar ? nil : (newAvatar ?? original?.avatarData) }
    var hasAvatar: Bool { avatarPreview != nil }

    var nameError: String? { showErrors || !displayName.isEmpty ? ProfileRules.nameError(displayName) : nil }
    var usernameError: String? {
        if usernameTaken { return String(localized: "That username is taken.") }
        return showErrors || !username.isEmpty ? ProfileRules.usernameError(username.lowercased()) : nil
    }
    var bioError: String? { ProfileRules.bioError(bio) }
    var cityError: String? { ProfileRules.cityError(city) }
    private var hasErrors: Bool { [ProfileRules.nameError(displayName), ProfileRules.usernameError(username.lowercased()), bioError, cityError].contains { $0 != nil } }

    var isDirty: Bool {
        guard let o = original else { return false }
        return displayName.trimmed != o.displayName || username.trimmed.lowercased() != o.username || bio.trimmed != o.bio || city.trimmed != o.city
            || newAvatar != nil || (removeAvatar && o.avatarData != nil)
    }
    var canSave: Bool { isDirty && !isSubmitting }

    func usernameChanged() { usernameTaken = false }

    func pick(_ result: Result<Data?, Error>) {
        switch result {
        case .success(let d): if let d { newAvatar = d; removeAvatar = false }
        case .failure(let e): error = AppError.from(e)
        }
    }
    func removePhoto() { newAvatar = nil; removeAvatar = true }

    @discardableResult func save() async -> Bool {
        showErrors = true
        guard !hasErrors else { return false }
        let update = ProfileUpdate(displayName: displayName, username: username, bio: bio, city: city, avatar: removeAvatar ? .remove : .keep)
        let avatar = newAvatar
        guard let saved = await submit({ try await useCases.update(update, avatarData: avatar) }) else {
            if error == .data(.duplicate) { usernameTaken = true; error = nil }      // a field problem, shown on the field
            return false
        }
        original = saved; newAvatar = nil; removeAvatar = false; showErrors = false
        displayName = saved.displayName; username = saved.username; bio = saved.bio; city = saved.city
        onSaved(saved)
        return true
    }
}

extension String { var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) } }

@MainActor @Observable
final class MyActivitiesViewModel {
    enum Mode { case upcoming, history }
    enum Scope: String, CaseIterable, Identifiable { case all, hosting, going; var id: String { rawValue } }
    let mode: Mode
    var scope: Scope = .all
    private(set) var state: LoadState<[MyActivity]> = .idle
    private let useCases: ProfileUseCases
    private var generation = 0

    init(mode: Mode, useCases: ProfileUseCases) { self.mode = mode; self.useCases = useCases }

    func load() async {
        generation += 1; let g = generation
        if state.value == nil { state = .loading }
        do {
            let items = mode == .upcoming ? try await useCases.upcoming() : try await useCases.history()
            guard g == generation else { return }
            state = items.isEmpty ? .empty : .loaded(items)
        } catch {
            guard g == generation else { return }
            let e = AppError.from(error); if e != .cancelled, state.value == nil { state = .failed(e) }
        }
    }

    var visible: [MyActivity] {
        let all = state.value ?? []
        switch scope { case .all: return all; case .hosting: return all.filter(\.isHosting); case .going: return all.filter { !$0.isHosting } }
    }

    /// History grouped by month, newest first.
    var groupedByMonth: [(month: Date, items: [MyActivity])] {
        let cal = Calendar.current
        let groups = Dictionary(grouping: visible) { cal.date(from: cal.dateComponents([.year, .month], from: $0.activity.startsAt)) ?? $0.activity.startsAt }
        return groups.keys.sorted(by: >).map { ($0, (groups[$0] ?? []).sorted { $0.activity.startsAt > $1.activity.startsAt }) }
    }
}

@MainActor @Observable
final class SavedActivitiesViewModel {
    private(set) var state: LoadState<[Activity]> = .idle
    var error: AppError?
    private let useCases: ProfileUseCases
    init(useCases: ProfileUseCases) { self.useCases = useCases }

    func load() async {
        if state.value == nil { state = .loading }
        do { let a = try await useCases.saved(); state = a.isEmpty ? .empty : .loaded(a) } catch {
            let e = AppError.from(error); if e != .cancelled, state.value == nil { state = .failed(e) }
        }
    }

    /// Optimistic removal; restored if the server refuses.
    func unsave(_ id: String) async {
        guard let before = state.value, let idx = before.firstIndex(where: { $0.id == id }) else { return }
        var after = before; let removed = after.remove(at: idx)
        state = after.isEmpty ? .empty : .loaded(after); error = nil
        do { try await useCases.unsave(id) } catch {
            var restored = state.value ?? []; restored.insert(removed, at: min(idx, restored.count))
            state = .loaded(restored); self.error = AppError.from(error)
        }
    }
}

@MainActor @Observable
final class MyCirclesViewModel {
    private(set) var state: LoadState<[CircleSummary]> = .idle
    private let useCases: ProfileUseCases
    init(useCases: ProfileUseCases) { self.useCases = useCases }
    func load() async {
        if state.value == nil { state = .loading }
        do { let c = try await useCases.myCircles(); state = c.isEmpty ? .empty : .loaded(c) } catch {
            let e = AppError.from(error); if e != .cancelled, state.value == nil { state = .failed(e) }
        }
    }
}

@MainActor @Observable
final class InterestsViewModel: FormViewModel {
    private(set) var state: LoadState<[Interest]> = .idle
    private(set) var selected: Set<String> = []
    private(set) var saved = false
    private var original: Set<String> = []
    private let useCases: ProfileUseCases
    init(useCases: ProfileUseCases) { self.useCases = useCases }

    static var minimum: Int { SaveInterestsUseCase.minimum }
    static var maximum: Int { ProfileRules.maxInterests }

    func load() async {
        state = .loading
        do {
            async let all = useCases.allInterests()
            async let me = useCases.profile()
            let (interests, profile) = try await (all, me)
            selected = profile.interestIDs; original = selected
            state = interests.isEmpty ? .empty : .loaded(interests)
        } catch { state = .failed(AppError.from(error)) }
    }

    var isDirty: Bool { selected != original }
    var canSave: Bool { isDirty && (Self.minimum...Self.maximum).contains(selected.count) && !isSubmitting }
    var hint: String? {
        if selected.count < Self.minimum { return String(localized: "Pick at least \(Self.minimum) (\(selected.count) chosen)") }
        if selected.count >= Self.maximum { return String(localized: "You've reached the limit of \(Self.maximum)") }
        return nil
    }

    func toggle(_ i: Interest) {
        saved = false
        if selected.contains(i.id) { selected.remove(i.id) } else if selected.count < Self.maximum { selected.insert(i.id) }
    }

    func save() async -> Bool {
        guard canSave, await submit({ try await useCases.setInterests(selected) }) != nil else { return false }
        original = selected; saved = true
        return true
    }
}

@MainActor @Observable
final class AchievementsViewModel {
    private(set) var state: LoadState<[Achievement]> = .idle
    private(set) var stats = ProfileStats()
    private let useCases: ProfileUseCases
    init(useCases: ProfileUseCases) { self.useCases = useCases }
    var unlockedCount: Int { state.value?.filter(\.isUnlocked).count ?? 0 }
    func load() async {
        if state.value == nil { state = .loading }
        do { stats = try await useCases.stats(); state = .loaded(useCases.achievements(stats: stats)) } catch {
            let e = AppError.from(error); if e != .cancelled, state.value == nil { state = .failed(e) }
        }
    }
}

@MainActor @Observable
final class AccountInfoViewModel {
    private(set) var state: LoadState<AccountInfo> = .idle
    private let useCases: ProfileUseCases
    init(useCases: ProfileUseCases) { self.useCases = useCases }
    func load() async {
        state = .loading
        do { state = .loaded(try await useCases.accountInfo()) } catch { state = .failed(AppError.from(error)) }
    }
}
