import Foundation
import Testing
import UIKit
@testable import CircleUp

private func validActivity(now: Date = .now) -> ActivityDraft {
    var d = ActivityDraft()
    d.title = "Picnic in the park"; d.description = "Bring snacks."; d.venueName = "Dolores Park"
    d.place = MockPlaceRepository.places[0]; d.startsAt = now.addingTimeInterval(86400); d.exactAddress = "Near the playground"
    return d
}

private func tempDir() -> URL { FileManager.default.temporaryDirectory.appendingPathComponent("circleup-tests-\(UUID().uuidString)") }

struct DraftValidatorTests {
    @Test func activityBasicsRules() {
        let now = Date.now
        #expect(DraftValidator.activityBasics(validActivity(now: now), now: now).isEmpty)
        var d = validActivity(now: now); d.title = "ab"
        #expect(DraftValidator.activityBasics(d, now: now)[.title] != nil)
        d = validActivity(now: now); d.startsAt = now.addingTimeInterval(600)           // < 15 min lead time
        #expect(DraftValidator.activityBasics(d, now: now)[.startsAt] != nil)
        d = validActivity(now: now); d.durationMinutes = 5
        #expect(DraftValidator.activityBasics(d, now: now)[.duration] != nil)
        d = validActivity(now: now); d.description = String(repeating: "x", count: 1001)
        #expect(DraftValidator.activityBasics(d, now: now)[.description] != nil)
    }

    @Test func logisticsRules() {
        var d = validActivity()
        #expect(DraftValidator.activityLogistics(d).isEmpty)
        d.place = nil; d.venueName = " "; d.capacity = 1; d.price = 5000
        let e = DraftValidator.activityLogistics(d)
        #expect(e[.place] != nil && e[.venue] != nil && e[.capacity] != nil && e[.price] != nil)
    }

    @Test func circleRules() {
        var c = CircleDraft(); c.name = "Hi"; c.summary = "short"
        #expect(DraftValidator.circle(c).keys.contains(.name) && DraftValidator.circle(c).keys.contains(.summary))
        c.name = "Trail Runners"; c.summary = "Early morning trail runs for everyone."
        #expect(DraftValidator.circle(c).isEmpty)
        c.rules = Array(repeating: "Be kind", count: 6)
        #expect(DraftValidator.circle(c)[.rules] != nil)
    }

    @Test func postAndPollRules() {
        var p = PostDraft(circleID: nil); p.body = "hello"
        #expect(DraftValidator.post(p)[.circle] != nil)
        p.circleID = "k1"; #expect(DraftValidator.post(p).isEmpty)
        p.body = " "; #expect(DraftValidator.post(p)[.body] != nil)
        p.kind = .poll; p.body = "Pizza or tacos?"; p.pollOptions = ["Pizza", "pizza"]
        #expect(DraftValidator.post(p)[.poll] != nil)                       // duplicates (case-insensitive)
        p.pollOptions = ["Pizza", ""]; #expect(DraftValidator.post(p)[.poll] != nil)
        p.pollOptions = ["Pizza", "Tacos"]; #expect(DraftValidator.post(p).isEmpty)
    }
}

struct ImageProcessorTests {
    private func png(_ w: CGFloat, _ h: CGFloat) -> Data {
        UIGraphicsImageRenderer(size: CGSize(width: w, height: h)).pngData { ctx in UIColor.purple.setFill(); ctx.fill(CGRect(x: 0, y: 0, width: w, height: h)) }
    }
    @Test func downscalesAndReencodesAsJPEG() throws {
        let out = try ImageProcessor.prepare(png(3200, 2000))
        let img = try #require(UIImage(data: out))
        #expect(max(img.size.width, img.size.height) <= 1600)
        #expect(out.count <= ImageProcessor.maxOutputBytes)
        #expect(out.prefix(2) == Data([0xFF, 0xD8]))                      // JPEG magic number
    }
    @Test func rejectsNonImagesAndHugeInputs() {
        #expect(throws: AppError.upload(.unsupportedFormat)) { try ImageProcessor.prepare(Data("not an image".utf8)) }
        #expect(throws: AppError.upload(.tooLarge)) { try ImageProcessor.prepare(Data(count: ImageProcessor.maxInputBytes + 1)) }
    }
}

struct FileDraftRepositoryTests {
    @Test func roundTripsActivityAndCircleDraftsWithCovers() async throws {
        let repo = FileDraftRepository(directory: tempDir())
        var a = validActivity(); a.coverImage = Data([1, 2, 3]); a.capacity = 12; a.price = 7.5
        var c = CircleDraft(); c.name = "Trail Runners"; c.rules = ["Be kind"]; c.isPrivate = true
        try await repo.save(.activity(a)); try await repo.save(.circle(c))
        let all = try await repo.drafts()
        #expect(all.count == 2)
        let loadedA = try #require(all.compactMap { if case .activity(let x) = $0 { x } else { nil } }.first)
        #expect(loadedA.title == a.title); #expect(loadedA.coverImage == Data([1, 2, 3])); #expect(loadedA.capacity == 12)
        #expect(loadedA.price == 7.5); #expect(loadedA.place?.id == a.place?.id)
        let loadedC = try #require(all.compactMap { if case .circle(let x) = $0 { x } else { nil } }.first)
        #expect(loadedC.rules == ["Be kind"]); #expect(loadedC.isPrivate)
    }

    @Test func saveReplacesSameIDAndDeleteRemoves() async throws {
        let repo = FileDraftRepository(directory: tempDir())
        var a = validActivity(); try await repo.save(.activity(a))
        a.title = "Changed title"; try await repo.save(.activity(a))
        #expect(try await repo.drafts().count == 1)
        try await repo.delete(id: a.id)
        #expect(try await repo.drafts().isEmpty)
    }

    @Test func clearWipesEverythingAndSurvivesRelaunch() async throws {
        let dir = tempDir()
        let repo = FileDraftRepository(directory: dir)
        try await repo.save(.activity(validActivity()))
        #expect(try await FileDraftRepository(directory: dir).drafts().count == 1)     // persisted to disk
        await repo.clear()
        #expect(try await FileDraftRepository(directory: dir).drafts().isEmpty)
        #expect(!FileManager.default.fileExists(atPath: dir.path))
    }

    @Test func corruptIndexRecoversInsteadOfBreakingCreate() async throws {
        let dir = tempDir()
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try Data("{ not json".utf8).write(to: dir.appendingPathComponent("index.json"))
        let repo = FileDraftRepository(directory: dir)
        #expect(try await repo.drafts().isEmpty)
        try await repo.save(.activity(validActivity()))
        #expect(try await repo.drafts().count == 1)
    }
}

@MainActor
struct CreateFlowTests {
    @MainActor struct Env {
        let acts = MockActivityRepository(latency: .zero)
        let details: MockActivityDetailRepository
        let creation: MockActivityCreationRepository
        let circles = MockCircleRepository(latency: .zero)
        let draftRepo = FileDraftRepository(directory: tempDir())
        let media = MockMediaUploadRepository()
        init() {
            details = MockActivityDetailRepository(activities: acts, latency: .zero)
            creation = MockActivityCreationRepository(activities: acts, details: details, latency: .zero)
        }
        var activityUC: ActivityCreationUseCases { .init(repository: creation, media: media, drafts: draftRepo) }
        var circleUC: CircleCreationUseCases { .init(repository: circles, media: media, drafts: draftRepo) }
        func wizard(_ d: ActivityDraft = validActivity(), mode: ActivityWizardViewModel.Mode = .create) -> ActivityWizardViewModel {
            ActivityWizardViewModel(mode: mode, draft: d, useCases: activityUC, drafts: .init(repository: draftRepo), places: .init(repository: MockPlaceRepository()))
        }
    }

    @Test func publishedActivityIsHostedDiscoverableAndLocationIsApproximate() async throws {
        let env = Env(); let w = env.wizard()
        let id = try #require(await w.publish())
        let detail = try await env.details.detail(id: id)
        #expect(detail.myStatus == .hosting); #expect(detail.exactAddress == "Near the playground"); #expect(detail.checkInCode != nil)
        let exactPlace = MockPlaceRepository.places[0].coordinate
        #expect(detail.activity.coordinate.latitude == (exactPlace.latitude * 100).rounded() / 100)   // rounded to ~1 km
        let found = try await env.acts.search(ActivityFilter(query: "Picnic"), near: MockPlaceRepository.places[0], offset: 0, limit: 10)
        #expect(found.items.contains { $0.id == id })
    }

    @Test func publishingValidatesBeforeCallingTheBackend() async throws {
        let env = Env(); var d = validActivity(); d.place = nil
        let w = env.wizard(d)
        #expect(await w.publish() == nil)
        #expect(w.errors[.place] != nil)
        #expect(await env.creation.createCalls == 0)
    }

    @Test func retryAfterFailureNeverDuplicatesBecauseKeyIsStable() async throws {
        let env = Env()
        let flaky = FlakyCreation(base: env.creation)
        let uc = ActivityCreationUseCases(repository: flaky, media: env.media, drafts: env.draftRepo)
        let w = ActivityWizardViewModel(draft: validActivity(), useCases: uc, drafts: .init(repository: env.draftRepo), places: .init(repository: MockPlaceRepository()))
        #expect(await w.publish() == nil)                         // first attempt: network drops after server created it
        #expect(w.error == .network(.connectionLost))
        #expect(w.draft.title == "Picnic in the park")            // input preserved
        let id = try #require(await w.publish())                  // user taps retry
        let keys = await flaky.keysUsed
        #expect(Set(keys).count == 1)                             // same idempotency key both times
        let all = try await env.acts.search(ActivityFilter(query: "Picnic"), near: MockPlaceRepository.places[0], offset: 0, limit: 10)
        #expect(all.items.filter { $0.title == "Picnic in the park" }.count == 1)
        #expect(all.items.first?.id == id)
    }

    @Test func publishRemovesTheSavedDraft() async throws {
        let env = Env(); let w = env.wizard()
        await w.autosave()
        #expect(try await env.draftRepo.drafts().count == 1)
        _ = await w.publish()
        #expect(try await env.draftRepo.drafts().isEmpty)
    }

    @Test func autosaveSkipsBlankDraftsAndEditMode() async throws {
        let env = Env()
        let blank = env.wizard(ActivityDraft()); await blank.autosave()
        let edit = env.wizard(validActivity(), mode: .edit(id: "a3")); await edit.autosave()
        #expect(try await env.draftRepo.drafts().isEmpty)
    }

    @Test func onlyTheHostCanEditAndChangesPersist() async throws {
        let env = Env()
        let denied = env.wizard(mode: .edit(id: "a1")); await denied.loadForEdit()
        #expect(denied.loadState.error == .business(.permissionDenied))
        let w = env.wizard(mode: .edit(id: "a3")); await w.loadForEdit()
        #expect(w.draft.title == "Board Game Night")
        w.draft.title = "Board Game Night: Catan Edition"
        #expect(await w.saveChanges())
        #expect(try await env.details.detail(id: "a3").activity.title == "Board Game Night: Catan Edition")
    }

    @Test func editingAllowsAlreadyStartedActivities() async throws {
        let env = Env(); var d = validActivity(); d.startsAt = .now.addingTimeInterval(-3600)
        let w = env.wizard(d, mode: .edit(id: "a3"))
        #expect(w.validateBasics())                                // lead-time rule only applies to new activities
        let create = env.wizard(d); #expect(!create.validateBasics())
    }

    @Test func circleCreationEditAndDuplicates() async throws {
        let env = Env()
        var c = CircleDraft(); c.name = "Trail Runners"; c.summary = "Early morning trail runs for everyone."
        let w = CircleWizardViewModel(draft: c, useCases: env.circleUC, drafts: .init(repository: env.draftRepo))
        let id = try #require(await w.publish())
        let mine = try await env.circles.circles().filter(\.isMember)
        #expect(mine.contains { $0.id == id })
        let dup = CircleWizardViewModel(draft: c, useCases: env.circleUC, drafts: .init(repository: env.draftRepo))
        #expect(await dup.publish() == nil); #expect(dup.error == .data(.duplicate))
        let edit = CircleWizardViewModel(mode: .edit(id: id), useCases: env.circleUC, drafts: .init(repository: env.draftRepo))
        await edit.loadForEdit(); edit.draft.summary = "Updated summary for the club."
        #expect(await edit.saveChanges())
        let denied = CircleWizardViewModel(mode: .edit(id: "k3"), useCases: env.circleUC, drafts: .init(repository: env.draftRepo))
        await denied.loadForEdit(); #expect(denied.loadState.error == .business(.permissionDenied))
    }

    @Test func circleRuleEditingHonoursLimits() {
        let env = Env()
        let w = CircleWizardViewModel(useCases: env.circleUC, drafts: .init(repository: env.draftRepo))
        for i in 1...6 { w.newRule = "Rule \(i)"; w.addRule() }
        #expect(w.draft.rules.count == 5)
        w.newRule = "   "; #expect(!w.canAddRule)
    }

    @Test func announcementsOnlyForAdmins() async throws {
        let env = Env()
        let posts = PostUseCases(repository: MockPostRepository(circles: env.circles), media: env.media)
        let vm = CreatePostViewModel(circleID: "k1", getCircles: .init(repository: env.circles), posts: posts)
        await vm.load()
        #expect(vm.canAnnounce)                                   // k1: admin
        await vm.select("k2")
        #expect(!vm.canAnnounce)                                  // k2: member only
        vm.draft.kind = .announcement; vm.draft.body = "Big news"
        await #expect(throws: AppError.business(.permissionDenied)) { _ = try await posts.publish(vm.draft, idempotencyKey: "x") }
        vm.draft.kind = .post
        vm.draft.body = "Hello Circle"
        #expect(await vm.publish())
    }

    @Test func postViewModelValidatesPollsAndSkipsNonMemberCircles() async throws {
        let env = Env()
        let posts = PostUseCases(repository: MockPostRepository(circles: env.circles), media: env.media)
        let vm = CreatePostViewModel(circleID: "k1", getCircles: .init(repository: env.circles), posts: posts)
        await vm.load()
        if case .loaded(let list) = vm.circles { #expect(list.allSatisfy { $0.isMember }) } else { Issue.record("expected loaded circles") }
        vm.draft.kind = .poll; vm.draft.body = "Where next?"; vm.draft.pollOptions = ["Beach", "Beach"]
        #expect(!(await vm.publish())); #expect(vm.errors[.poll] != nil)
        vm.draft.pollOptions = ["Beach", "Hills"]
        #expect(await vm.publish())
    }

    @Test func coverFailureKeepsPreviousImage() {
        let env = Env(); let w = env.wizard()
        w.setCover(Data("junk".utf8))
        #expect(w.error == .upload(.unsupportedFormat)); #expect(w.draft.coverImage == nil)
    }
}

/// Simulates the connection dropping *after* the server processed the request — the case idempotency keys exist for.
actor FlakyCreation: ActivityCreationRepository {
    let base: MockActivityCreationRepository
    private(set) var keysUsed: [String] = []
    private var failedOnce = false
    init(base: MockActivityCreationRepository) { self.base = base }
    func create(_ draft: ActivityDraft, coverURL: URL?, idempotencyKey: String) async throws -> String {
        keysUsed.append(idempotencyKey)
        let id = try await base.create(draft, coverURL: coverURL, idempotencyKey: idempotencyKey)
        if !failedOnce { failedOnce = true; throw AppError.network(.connectionLost) }
        return id
    }
    func update(id: String, _ draft: ActivityDraft, coverURL: URL?) async throws { try await base.update(id: id, draft, coverURL: coverURL) }
    func editableDraft(id: String) async throws -> ActivityDraft { try await base.editableDraft(id: id) }
}
