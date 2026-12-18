import Foundation
import Observation

@MainActor @Observable
final class PrivacyViewModel {
    private(set) var state: LoadState<PrivacySettings> = .idle
    var settings = PrivacySettings()
    var error: AppError?
    private var lastSaved = PrivacySettings()
    private let useCases: SettingsUseCases
    init(useCases: SettingsUseCases) { self.useCases = useCases }

    func load() async {
        state = .loading
        do { let p = try await useCases.privacy(); settings = p; lastSaved = p; state = .loaded(p) } catch { state = .failed(AppError.from(error)) }
    }

    /// Saves on every change and reverts the control when the save fails.
    func commit() async {
        let attempted = settings
        guard attempted != lastSaved else { return }
        error = nil
        do { try await useCases.update(attempted); lastSaved = attempted } catch { settings = lastSaved; self.error = AppError.from(error) }
    }
}

@MainActor @Observable
final class HelpViewModel {
    private(set) var state: LoadState<[FAQ]> = .idle
    var query = ""
    var expanded: Set<String> = []
    private let useCases: SettingsUseCases
    init(useCases: SettingsUseCases) { self.useCases = useCases }

    func load() async {
        state = .loading
        do { let f = try await useCases.faqs(); state = f.isEmpty ? .empty : .loaded(f) } catch { state = .failed(AppError.from(error)) }
    }
    var visible: [FAQ] {
        let q = query.trimmed
        let all = state.value ?? []
        return q.isEmpty ? all : all.filter { $0.question.localizedCaseInsensitiveContains(q) || $0.answer.localizedCaseInsensitiveContains(q) }
    }
    func toggle(_ id: String) { if expanded.contains(id) { expanded.remove(id) } else { expanded.insert(id) } }
}

@MainActor @Observable
final class ContactSupportViewModel: FormViewModel {
    var topic: SupportTopic?
    var message = ""
    private(set) var sent = false
    private(set) var showErrors = false
    private let useCases: SettingsUseCases
    /// One key per compose session, so a retry after a dropped response never files two tickets.
    private let key = UUID().uuidString
    init(useCases: SettingsUseCases) { self.useCases = useCases }

    var topicError: String? { showErrors && topic == nil ? String(localized: "Choose a topic.") : nil }
    var messageError: String? {
        guard showErrors || !message.isEmpty else { return nil }
        let n = message.trimmed.count
        if n < SupportRules.minMessage { return String(localized: "Tell us a little more (at least \(SupportRules.minMessage) characters).") }
        if n > SupportRules.maxMessage { return String(localized: "Please keep it under \(SupportRules.maxMessage) characters.") }
        return nil
    }

    func send() async {
        showErrors = true
        guard topicError == nil, messageError == nil else { return }
        let t = topic, m = message
        if await submit({ try await useCases.submitSupport(topic: t, message: m, idempotencyKey: key) }) != nil { sent = true }
    }
}

@MainActor @Observable
final class ChangePasswordViewModel: FormViewModel {
    var current = ""
    var new = ""
    var confirm = ""
    private(set) var changed = false
    private(set) var showErrors = false
    private let useCases: SettingsUseCases
    init(useCases: SettingsUseCases) { self.useCases = useCases }

    var currentError: String? { showErrors && current.isEmpty ? String(localized: "Enter your current password.") : nil }
    var newError: String? { showErrors || !new.isEmpty ? Validators.password(new) : nil }
    var confirmError: String? { (showErrors || !confirm.isEmpty) && confirm != new ? String(localized: "The passwords don't match.") : nil }

    func save() async {
        showErrors = true
        guard currentError == nil, newError == nil, confirmError == nil else { return }
        let (c, n, f) = (current, new, confirm)
        if await submit({ try await useCases.changePassword(current: c, new: n, confirm: f) }) != nil {
            changed = true; current = ""; new = ""; confirm = ""
        }
    }
}

@MainActor @Observable
final class SecurityViewModel: FormViewModel {
    private(set) var signedOutEverywhere = false
    private let useCases: SettingsUseCases
    private let session: SessionManager
    init(useCases: SettingsUseCases, session: SessionManager) { self.useCases = useCases; self.session = session }

    func signOutEverywhere() async {
        if await submit({ try await useCases.signOutEverywhere() }) != nil { signedOutEverywhere = true; await session.signOut() }
    }
}

@MainActor @Observable
final class BlockedUsersViewModel {
    private(set) var state: LoadState<[PersonSummary]> = .idle
    var error: AppError?
    private(set) var unblocking: Set<String> = []
    private let people: PeopleUseCases
    init(people: PeopleUseCases) { self.people = people }

    func load() async {
        if state.value == nil { state = .loading }
        do { let b = try await people.blockedUsers(); state = b.isEmpty ? .empty : .loaded(b) } catch {
            let e = AppError.from(error); if e != .cancelled, state.value == nil { state = .failed(e) }
        }
    }

    func unblock(_ p: PersonSummary) async {
        guard let before = state.value, !unblocking.contains(p.id) else { return }
        unblocking.insert(p.id); defer { unblocking.remove(p.id) }
        error = nil
        let after = before.filter { $0.id != p.id }
        state = after.isEmpty ? .empty : .loaded(after)
        do { try await people.unblock(p.id) } catch { state = .loaded(before); self.error = AppError.from(error) }
    }
}

@MainActor @Observable
final class DeleteAccountViewModel: FormViewModel {
    static let confirmWord = "DELETE"
    var password = ""
    var confirmation = ""
    private let useCases: SettingsUseCases
    private let session: SessionManager
    init(useCases: SettingsUseCases, session: SessionManager) { self.useCases = useCases; self.session = session }

    var confirmed: Bool { confirmation.trimmed == Self.confirmWord }
    var canDelete: Bool { confirmed && !password.isEmpty && !isSubmitting }

    func delete() async {
        guard canDelete else { return }
        let p = password
        if await submit({ try await useCases.deleteAccount(password: p) }) != nil {
            password = ""
            await session.signOut()               // clears local data and returns to the signed-out flow
        }
    }
}
