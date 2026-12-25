import Foundation
import Testing
@testable import CircleUp

struct AppErrorTests {
    @Test func normalisesThrownErrors() {
        #expect(AppError.from(AppError.auth(.invalidOTP)) == .auth(.invalidOTP))
        #expect(AppError.from(CancellationError()) == .cancelled)
        #expect(AppError.from(URLError(.cancelled)) == .cancelled)
        #expect(AppError.from(URLError(.notConnectedToInternet)) == .network(.offline))
        #expect(AppError.from(URLError(.dataNotAllowed)) == .network(.offline))
        #expect(AppError.from(URLError(.timedOut)) == .network(.timeout))
        #expect(AppError.from(URLError(.cannotFindHost)) == .network(.dns))
        #expect(AppError.from(URLError(.networkConnectionLost)) == .network(.connectionLost))
        #expect(AppError.from(URLError(.cannotConnectToHost)) == .network(.serverUnavailable))
        #expect(AppError.from(URLError(.badServerResponse)) == .network(.invalidResponse))
        #expect(AppError.from(DecodingError.dataCorrupted(.init(codingPath: [], debugDescription: ""))) == .data(.decoding))
        struct Other: Error {}
        #expect(AppError.from(Other()) == .unknown)
    }

    @Test func onlyTransientFailuresOfferRetry() {
        #expect(AppError.network(.offline).isRetryable)
        #expect(AppError.http(status: 500).isRetryable && AppError.http(status: 429).isRetryable)
        #expect(!AppError.http(status: 404).isRetryable && !AppError.http(status: 401).isRetryable)
        #expect(AppError.upload(.interrupted).isRetryable && AppError.upload(.timeout).isRetryable && AppError.upload(.storageFailure).isRetryable)
        #expect(!AppError.upload(.tooLarge).isRetryable)
        #expect(!AppError.auth(.invalidCredentials).isRetryable && !AppError.validation("x").isRetryable && !AppError.business(.activityFull).isRetryable)
    }

    @Test func onlyDeadSessionsForceSignIn() {
        #expect(AppError.auth(.sessionExpired).requiresReauthentication)
        #expect(AppError.auth(.refreshFailed).requiresReauthentication)
        #expect(AppError.http(status: 401).requiresReauthentication)
        #expect(!AppError.http(status: 403).requiresReauthentication)
        #expect(!AppError.auth(.invalidCredentials).requiresReauthentication)
        #expect(!AppError.network(.offline).requiresReauthentication)
    }

    @Test func everyErrorHasAMessagePeopleCanRead() {
        let all: [AppError] = [
            .network(.offline), .network(.timeout), .network(.dns), .network(.connectionLost), .network(.serverUnavailable), .network(.rateLimited(retryAfter: 3)), .network(.invalidResponse),
            .http(status: 400), .http(status: 401), .http(status: 403), .http(status: 404), .http(status: 409), .http(status: 422), .http(status: 429), .http(status: 500),
            .auth(.invalidCredentials), .auth(.sessionExpired), .auth(.refreshFailed), .auth(.emailNotVerified), .auth(.accountDisabled), .auth(.oauthFailed), .auth(.invalidOTP), .auth(.emailTaken),
            .data(.decoding), .data(.missingField("secret_column")), .data(.invalidIdentifier), .data(.duplicate), .data(.conflict), .data(.notFound),
            .upload(.tooLarge), .upload(.unsupportedFormat), .upload(.permissionDenied), .upload(.interrupted), .upload(.storageFailure), .upload(.timeout),
            .business(.activityFull), .business(.activityCancelled), .business(.alreadyJoined), .business(.alreadyRequested), .business(.circlePrivate),
            .business(.alreadyMember), .business(.connectionExists), .business(.userBlocked), .business(.permissionDenied), .business(.messageUnavailable),
            .unknown,
        ]
        for e in all { #expect(!e.userMessage.isEmpty, "\(e)") }
        #expect(AppError.validation("Pick a date.").userMessage == "Pick a date.")
        #expect(AppError.cancelled.userMessage.isEmpty)                                    // cancellations are never shown
        #expect(!AppError.data(.missingField("secret_column")).userMessage.contains("secret_column"))   // no server internals
        #expect(AppError.auth(.sessionExpired).userMessage == AppError.http(status: 401).userMessage)
    }
}

struct RetryPolicyTests {
    @Test func stopsAtTheAttemptLimitAndSkipsPermanentErrors() {
        let p = RetryPolicy(maxAttempts: 3)
        #expect(p.shouldRetry(.network(.timeout), attempt: 1) && p.shouldRetry(.network(.timeout), attempt: 2))
        #expect(!p.shouldRetry(.network(.timeout), attempt: 3))
        #expect(!p.shouldRetry(.http(status: 404), attempt: 1))
        #expect(!RetryPolicy.none.shouldRetry(.network(.offline), attempt: 1))
    }

    @Test func backoffGrowsStaysBoundedAndHonoursRetryAfter() {
        let p = RetryPolicy(maxAttempts: 5, baseDelay: 1, maxDelay: 4)
        for _ in 0..<50 {
            #expect((0.5...1.0).contains(p.delay(attempt: 1, error: .network(.timeout))))
            #expect((1.0...2.0).contains(p.delay(attempt: 2, error: .network(.timeout))))
            #expect((2.0...4.0).contains(p.delay(attempt: 9, error: .network(.timeout))))       // capped at maxDelay
        }
        #expect(p.delay(attempt: 1, error: .network(.rateLimited(retryAfter: 3))) == 3)
        #expect(p.delay(attempt: 1, error: .network(.rateLimited(retryAfter: 9999))) == 16)        // a hostile header can't stall the app
        #expect(p.delay(attempt: 1, error: .network(.rateLimited(retryAfter: nil))) <= 1)
    }
}

struct LoadStateTests {
    @Test func accessorsMatchTheCase() {
        let loaded = LoadState<[Int]>.loaded([1]), failed = LoadState<[Int]>.failed(.unknown)
        #expect(loaded.value == [1] && !loaded.isLoading && loaded.error == nil && !loaded.isEmpty)
        #expect(failed.value == nil && failed.error == .unknown)
        #expect(LoadState<[Int]>.loading.isLoading && LoadState<[Int]>.loading.value == nil)
        #expect(LoadState<[Int]>.empty.isEmpty && LoadState<[Int]>.empty.value == nil)
        #expect(!LoadState<[Int]>.idle.isLoading && !LoadState<[Int]>.idle.isEmpty)
    }
}

@MainActor struct FormViewModelTests {
    @Test func returnsTheValueAndClearsOldErrors() async {
        let vm = FormViewModel()
        vm.error = .unknown
        #expect(await vm.submit { 7 } == 7)
        #expect(vm.error == nil && !vm.isSubmitting)
    }

    @Test func failuresAreTypedAndLeaveTheFormUsable() async {
        let vm = FormViewModel()
        let r: Int? = await vm.submit { throw URLError(.notConnectedToInternet) }
        #expect(r == nil && vm.error == .network(.offline) && !vm.isSubmitting)
        #expect(await vm.submit { 1 } == 1)                         // can try again straight away
    }

    @Test func cancellationIsSilent() async {
        let vm = FormViewModel()
        let r: Int? = await vm.submit { throw CancellationError() }
        #expect(r == nil && vm.error == nil)
    }

    @Test func aSecondTapWhileBusyDoesNothing() async {
        let vm = FormViewModel()
        var ranSecond = false
        var second: Int? = 99
        let first = await vm.submit {
            #expect(vm.isSubmitting)
            second = await vm.submit { ranSecond = true; return 2 }
            return 1
        }
        #expect(first == 1 && second == nil && !ranSecond && !vm.isSubmitting)
    }
}

struct FoundationTests {
    @Test func distanceIsSymmetricAndRoughlyRight() {
        let sf = Coordinate(latitude: 37.7749, longitude: -122.4194), nyc = Coordinate(latitude: 40.7128, longitude: -74.0060)
        #expect(GeoMath.distanceKm(sf, sf) == 0)
        #expect(abs(GeoMath.distanceKm(sf, nyc) - 4129) < 25)
        #expect(abs(GeoMath.distanceKm(sf, nyc) - GeoMath.distanceKm(nyc, sf)) < 0.001)
        let north = Coordinate(latitude: 90, longitude: 0), south = Coordinate(latitude: -90, longitude: 0)
        #expect(abs(GeoMath.distanceKm(north, south) - 20015) < 5)          // half the globe, no NaN at the extremes
    }

    @Test func secureStoreKeepsOverwritesAndForgets() throws {
        let s = InMemorySecureStore()
        #expect(s.get("k") == nil)
        try s.set("a", for: "k"); try s.set("b", for: "k"); try s.set("z", for: "other")
        #expect(s.get("k") == "b")
        s.remove("k"); s.remove("never-set")
        #expect(s.get("k") == nil && s.get("other") == "z")
    }

    @Test func emailsAreComparedTrimmedAndLowercased() {
        #expect(Validators.normalizedEmail("  Sam@Example.COM \n") == "sam@example.com")
        #expect(Validators.email("  Sam@Example.COM \n") == nil)                     // what passes validation is what gets sent
        #expect(Validators.name(" a ") != nil && Validators.name("Al") == nil)
        #expect(Validators.password("") != nil && Validators.password("12345678") != nil)
    }

    @Test func backendCountsOnlyWhenBothValuesArePresent() {
        func cfg(_ url: String?, _ key: String?) -> AppConfiguration {
            AppConfiguration(environment: .development, supabaseURL: url.flatMap(URL.init(string:)), supabaseAnonKey: key, termsURL: nil, privacyURL: nil)
        }
        #expect(cfg("https://x.supabase.co", "anon").hasBackend)
        #expect(!cfg("https://x.supabase.co", "").hasBackend && !cfg("https://x.supabase.co", nil).hasBackend && !cfg(nil, "anon").hasBackend)
        let loaded = AppConfiguration.load(bundle: Bundle(for: StubURLProtocol.self))     // a bundle without CircleUp keys
        #expect(loaded.environment == .development && !loaded.hasBackend && loaded.termsURL == nil && loaded.privacyURL == nil)
    }

    @Test func preferencesSurviveARelaunch() {
        let defaults = UserDefaults(suiteName: "core.\(UUID())")!
        let p = AppPreferences(defaults: defaults)
        #expect(!p.hasSeenIntro && p.appearance == .system && p.discovery == DiscoveryPreferences())
        p.hasSeenIntro = true; p.appearance = .dark
        var d = p.discovery; d.radiusKm = 60; d.hidePastActivities = false; d.favoriteCategories = [.music, .fitness]; p.discovery = d
        let again = AppPreferences(defaults: defaults)
        #expect(again.hasSeenIntro && again.appearance == .dark && again.discovery == d)
        defaults.set("neon", forKey: "appearance")
        #expect(again.appearance == .system)                                             // unknown stored values fall back safely
    }

    @Test func mutedChatsUnmuteThemselves() {
        let now = Date()
        #expect(!ChatNotificationSetting.all.isMuted(at: now) && ChatNotificationSetting.mutedForever.isMuted(at: now))
        #expect(ChatNotificationSetting.mutedUntil(now.addingTimeInterval(60)).isMuted(at: now))
        #expect(!ChatNotificationSetting.mutedUntil(now.addingTimeInterval(-60)).isMuted(at: now))
        #expect(!ChatNotificationSetting.mutedUntil(now).isMuted(at: now))
    }
}

struct APIEndpointTests {
    @Test func onlyRepeatableRequestsRetry() {
        #expect(APIEndpoint(path: "x").isRetrySafe && APIEndpoint(path: "x", method: .put).isRetrySafe && APIEndpoint(path: "x", method: .delete).isRetrySafe)
        #expect(!APIEndpoint(path: "x", method: .post).isRetrySafe && !APIEndpoint(path: "x", method: .patch).isRetrySafe)
        #expect(APIEndpoint(path: "x", method: .post, idempotencyKey: "k").isRetrySafe && APIEndpoint(path: "x", method: .patch, idempotencyKey: "k").isRetrySafe)
    }

    @Test func jsonBodiesUseSnakeCaseAndISODates() throws {
        struct Body: Encodable { let displayName: String; let startsAt: Date }
        let e = try APIEndpoint.json("activities", method: .post, body: Body(displayName: "Sam", startsAt: Date(timeIntervalSince1970: 0)), idempotencyKey: "k1")
        let json = String(decoding: try #require(e.body), as: UTF8.self)
        #expect(json.contains(#""display_name":"Sam""#) && json.contains(#""starts_at":"1970-01-01T00:00:00Z""#))
        #expect(e.headers["Content-Type"] == "application/json" && e.idempotencyKey == "k1" && e.method == .post && e.requiresAuth)
    }

    @Test func datesDecodeWithAndWithoutFractionalSeconds() throws {
        struct Row: Decodable { let createdAt: Date }
        let a = try JSONDecoder.api.decode(Row.self, from: Data(#"{"created_at":"2026-01-02T03:04:05Z"}"#.utf8))
        let b = try JSONDecoder.api.decode(Row.self, from: Data(#"{"created_at":"2026-01-02T03:04:05.250Z"}"#.utf8))
        #expect(abs(b.createdAt.timeIntervalSince(a.createdAt) - 0.25) < 0.001)
        #expect(throws: DecodingError.self) { try JSONDecoder.api.decode(Row.self, from: Data(#"{"created_at":"yesterday"}"#.utf8)) }
    }
}
