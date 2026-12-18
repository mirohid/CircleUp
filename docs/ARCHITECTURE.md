# Architecture

Single app target (`CircleUp`) organised by layer; folders can be promoted to SPM modules later without code changes.

Flow: `SwiftUI View → @Observable ViewModel → UseCase → Repository protocol (Domain) → Repository impl (Data) → data source`.

- `App/` composition root (`AppContainer`), `SessionManager` (auth phase), `RootView` routing, `AppConfiguration` (Info.plist driven: `CU_ENVIRONMENT`, `CU_SUPABASE_URL`, `CU_SUPABASE_ANON_KEY`).
- `Core/` design system, navigation (`MainRouter` + one `TabRouter` per tab, `DeepLink`), networking (`APIClient`, `RetryPolicy`), `AppError`, logging, Keychain `SecureStore`, permission services.
- `Domain/` entities, repository protocols, use cases (no SwiftUI / SDK imports beyond Foundation).
- `Data/` repository implementations. Currently `Mock*` only; Supabase implementations are wired in `AppContainer.live` (Phase 2).
- `Features/<Feature>/Presentation` views and view models.

Decisions
- Swift 6 language mode, default isolation `nonisolated`; UI types are explicitly `@MainActor`.
- Liquid Glass via `appGlass` (`#available(iOS 26)` with material fallback). Deployment target iOS 17.
- Retry only for retry-safe requests (GET/PUT/DELETE, or POST/PATCH with idempotency key); 401/validation never retried.
- Tokens only in Keychain; session expiry routes through `SessionManager.sessionDidExpire`.
- Multi-step flows (Create) keep one `@Observable` view model for the whole flow and pass it via `FlowRef` in routes, so Core stays unaware of feature types.
- Local per-user data (drafts) is cleared through `SessionManager.onSignedOut`.
- Adaptive layout: `Core/DesignSystem/AdaptiveLayout.swift` provides `readableWidth()` (700pt cap), `AdaptiveRow`/`AdaptiveHStack` (stack at narrow widths or accessibility text sizes) and `AdaptiveGrid`. System TabView/NavigationStack handle the iPhone Duo side-rail chrome.
- Appearance override lives in `AppearanceStore` (persisted); Settings/Notifications/Profile follow the same VM → use case → repository chain.
