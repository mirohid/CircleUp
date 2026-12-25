# Development Progress

## 2026-12-17 — Foundation + Authentication/Onboarding
- Project set to iOS 17 / Swift 6; builds warning-free.
- Design system, DI container, session manager, tab routers, deep links, AppError, logger, Keychain store, API client with retry.
- AUTH-001…016 implemented against mock repositories; 22 unit tests passing (validators, use cases, view models, router, deep links, networking).
- Verified in simulator: intro screen renders. Remaining auth screens not yet visually reviewed.

## Next
Five tab roots (DISC-001, CIR-003/CIR feed, CRT-001, CHAT-001, PROF-001) → Activities → Circles … see checklist.

## 2026-12-17 (2) — Discover module + tab roots
- Domain: Activity, ActivityFilter, DiscoveryPlace, repositories + use cases for feed/search/save/history/places/chats/circles.
- DISC-001…014, CRT-001, CHAT-001, PROF-001 implemented (pagination, optimistic save with rollback, stale-request guard, skeleton/empty/error states, MapKit map).
- Circles tab root built (not an inventory ID).
- Registered `circleup://` URL scheme (Config/Info.plist); DEBUG launch flags `-CUDemoSession`, `-CUTab <0-4>`.
- 34 unit tests pass. Visually verified: Discover, Chats, Circles roots in simulator. Not yet visually verified: Search, Results, Filters, Map, Location sheet, Preferences, Create, Profile, dark mode.

## 2026-12-17 (3) — Activities module (ACT-001…020)
- Domain: `ActivityDetail`, `MembershipStatus` state machine, participants/requests/reviews, `ActivityDetailUseCases` (join/leave/cancel/approve/review/check-in/report rules).
- Mock backend `MockActivityDetailRepository` with preset scenarios (joined, hosting, approval-required, full→waitlist, check-in window, ended).
- All 20 ACT screens built. Detail/host screens refresh on return (`onAppear`).
- Added DEBUG flag `-CUOpen <circleup:// URL>`.
- 50 unit tests pass. Visually verified: ACT-001 for a non-member and for the host. Other ACT screens, dark mode: not yet viewed.

## 2026-12-17 (4) — Create module (CRT-001…012)
- Domain: drafts, `DraftValidator` (activity/circle/post/poll), creation repositories + use cases with idempotency keys.
- Real (non-mock) pieces: `FileDraftRepository` (Application Support, file protection, backup-excluded, cleared on sign out, corrupt-index recovery) and `ImageProcessor` (validate, downscale to 1600px, JPEG re-encode, strips EXIF).
- Mock backends for create/update activity, Circle and post; created items appear in Discover, host tools, and My Circles.
- Multi-step flows share one view model through `FlowRef`; edit screens reuse the same form sections.
- 72 unit tests pass. Visually verified: Create menu, New Activity step 1, New Circle, New Post. Not yet viewed: steps 2–3, review, published, drafts, edit screens, validation error states, dark mode.

## 2026-12-17 (5) — Circles module (CIR-001…018)
- Domain: roles/membership status, posts, polls, comments, reports, moderation log, requests, invitations; three repository protocols (detail, feed, admin) and `CircleUseCases` with client-side rule checks.
- One stateful mock "server" (`MockCircleCommunityRepository`) enforces the permission rules the real backend must enforce: private-Circle gating, member-only interaction, moderator/admin-only tools, admin-only roles/settings, last-admin protection, comment idempotency, report de-duplication.
- Circles created in Create start empty with the creator as sole admin; posts published from Create appear in the Circle feed.
- 101 unit tests pass. Visually checked: Circle home (admin), feed, moderation, comments, poll, private Circle gate. Not yet viewed: join request, members, member profile, invite, requests, settings, leave, report, invitations, dark mode.
- Fixed a layout bug found in review: content above a scroll view overlapped the custom nav bar (now a top safe-area inset).

## 2026-12-17 (6) — People module (PPL-001…012)
- Domain: `ConnectionState` (self / none / sent / received / connected), profiles, requests, `PeopleRepository`, `PeopleUseCases` (message ≤200, no self-actions, report validation).
- Mock social graph enforces: duplicate requests rejected, a request to someone who already asked you connects both, idempotent send, block severs connections/follows/requests both ways and makes the blocked user look nonexistent, unblock does not restore anything, counts always agree with lists.
- Entry points: Profile tab (My connections, Requests, Followers, Following, Find people, Suggested friends) and "View profile" from Circle member profiles.
- 126 unit tests pass. Visually checked: user profile, requests, suggested friends, block. Not yet viewed: discovery, send request, request sent, lists, report, dark mode.

## 2026-12-17 (7) — Chats module (CHAT-001…015)
- Replaced the read-only conversation stub with `ChatRepository` / `ChatUseCases`: messages with delivery state, idempotent sends (client id), message requests, groups with admins, notification settings, shared media, search, and a realtime `AsyncStream` of events.
- Mock server enforces: membership on every call (non-members get "not found"), accept-before-reply for incoming requests, one message to a stranger until accepted, no messaging across a block (and blocked chats vanish from the inbox/search), own-message-only deletion, admin-only rename/add/remove, groups only from connections, last admin hands off on leave.
- Conversation screen: optimistic send → confirm without duplicates, failed message with retry/discard (same client id, so a retry after a dropped response never duplicates), realtime echo merged once, paging of older messages, photo messages processed by `ImageProcessor`.
- Profiles now have a Message button. 159 unit tests pass. Visually checked: inbox, group conversation, requests, group details, new group. Not yet viewed: direct chat, media screens, search, message details, notifications, leave, dark mode.

## 2026-12-17 (8) — Profile, Notifications, Settings, Discover extras; responsive pass
- PROF-002…010, NOT-001…005, SET-001…009, DISC-015…018 built; `Route.pending` removed. Checklist: 135/135 implemented against mocks.
- 202 unit tests pass; build warning-free.
- Responsive: adaptive primitives added; paired Accept/Decline-style buttons now use `AdaptiveRow`; profile header stacks at accessibility text sizes; Discover toolbar bell/map moved to plain buttons so the Duo side rail places them.
- Visually checked: iPhone 18 Pro (profile, settings, delete account, notification prefs, weekend), SE 3rd gen incl. largest text size, iPhone Duo dark mode (discover, profile, inbox, edit profile). Remaining new screens are only compile/test verified.

## 2026-12-17 (9) — Multi-device verification of remaining screens
- 23 screens (All categories, Location denied, Notifications + Connections/Circles lists, Achievements, Appearance, Privacy, Help, Contact support, My activities, History, Saved, Blocked, Interests, Profile preview, Account, Security, Change password, Log out, About, My Circles, Categories) screenshotted on iPhone SE (3rd gen), iPhone 17, iPhone 18 Pro, iPhone 18 Pro Max and iPhone Duo (dark mode on the last three). No clipping or overlap found.
- Bug found and fixed: full-screen empty states (e.g. Blocked users) showed a tinted band because `readableWidth()` shrank the view's height and the background was applied before it. It now fills the height and backgrounds are applied after it.
- 202 tests still pass.
- Not covered: landscape, large Dynamic Type beyond the SE spot check, light vs dark for every screen on every device, error/loading states on the new screens, interactive flows (only static states captured).

## 2026-12-17 (10) — Landscape spot check
- Added DEBUG launch flag `-CULandscape`. Checked Discover, Profile, Edit Profile, Settings and Chats on iPhone SE in landscape: all render and scroll, nothing is cut off.
- Weak spot: on Edit Profile in landscape the pinned Save button plus the floating tab bar leave very little room for the form (it still scrolls). Not redesigned.
- Landscape not yet checked on other devices or other screens.

## 2026-12-18 — Real current location
- `CoreLocationProvider` (single kilometre-accuracy fix, 15 s timeout, rounded coordinate, reverse geocode) and `DevicePlaceRepository` (wraps the mock city list, remembers the chosen place in UserDefaults, cleared on sign out).
- `LocationSelection.detectIfNeeded()` runs when the signed-in app opens and when it returns to the foreground (at most every 10 minutes): asks permission the first time, shows "Locating…", then the area name. A city picked by hand is never replaced.
- 209 unit tests pass. Checked on the iPhone 18 Pro simulator with a simulated Bengaluru position: prompt appears on first open and the header shows "Block 6, Bengaluru". Not tested on a physical device.

## 2026-12-18 (2) — Real city search
- `MapKitPlaceSearch`: `MKLocalSearchCompleter` suggestions (address results, city/area filter on iOS 18+), top 6 resolved with `MKLocalSearch`, mapped to de-duplicated "City, Region" / "Area, City" places with rounded coordinates. Wired through `DevicePlaceRepository`.
- 211 unit tests pass. Checked against the live service from the simulator ("Pune", "Koramangala", "Lond", "Mum", gibberish → empty). The selector UI itself was not driven by hand with live results.

## 2026-12-18 (3) — Location sheet: search first
- The location sheet now has an always-visible, auto-focused search field ("Search for your city or area") above the list, with a clear button, "Searching…", no-results help and a retry on failure. "Use current location" shows the detected area with a tick.
- DEBUG flag `-CULocationSheet [query]` opens the sheet (optionally prefilled). Checked on iPhone 18 Pro with live results ("Mum", gibberish, empty). 211 tests pass. Tapping a result was not driven by hand.

## 2026-12-25 — Shared UI components, hardening pass, test expansion
- **Shared components** now live in `Core/DesignSystem/Components` and feature views use them instead of repeating style chains:
  `Surfaces` (`appGroupedCard`, `appInputBox`, `appTintedBanner`, text roles such as `appScreenTitle`/`appCaption`, `BrandGradient`, `AppList`),
  `Badges` (`TagPill`, `CountBadge`, `IconTile`, `HeroIcon`, `DisclosureChevron`, `AvatarCircle`, `ProfileAvatar`, `StarRatingView`, `StarPicker`, `StatTile`, `StatTileRow`),
  `FormControls` (`FormTextArea`, `CodeField`, `ToggleRow`, `SelectableChip`, `OptionList`, `StepIndicator`, `FieldErrorText`, `CharacterCount`),
  `Containers` (`StatusScreen`, `LoadStateContent`, `SkeletonList`, `LoadFailureView`, `LoadMoreFooter`, `SectionHeader`, `SectionLink`, `NavigationCard`, `DetailRow`, `FlowLayout`, `InterestChips`, `LegalNotice`, `appToast`),
  `ReportForm` (`ReportForm`, `ReportSentView`: one form for reporting activities, people and Circle content).
- **Fixes**: safe `TabRouter.pop()`/`replaceTop(with:)` replace every direct `path.removeLast()`; share links are built by `DeepLink.url` (no force unwrap); member role change/removal only closes the screen on success; one username rule and one email normaliser for sign-up and editing; names and free text are no longer forced to lowercase/no-autocorrect; Discover reloads when the preferred radius changes, keeps results when a refresh fails and drops answers to older search text; "Clear filters" and the filter badge use the preferred radius; weekend list shows the load-more retry; "Draft saved" hides itself; photo-picker failures during onboarding are shown; Sign Up links Terms/Privacy when configured; `SessionManager.sessionDidExpire` signs out once even if several requests fail together; `APIClient.onAuthFailure` reports rejected sessions; plain lists and short screens no longer show the system background in dark mode; cancel buttons use the destructive style.
- **Tests**: 312 pass (was 211), run three times in a row with no failures; build is warning-free. New suites cover `AppError`, `RetryPolicy`, `LoadState`, `FormViewModel`, request building and auth-failure reporting, routers and deep-link URLs, sign-up/login/recovery/OTP view models, onboarding, `SessionManager`, Discover refresh/paging/filter/stale-result behaviour, member admin, check-in, drafts, and layout smoke tests that size every shared component at 320/390pt and at the largest text size.
- **Looked at in the simulator (iPhone 18 Pro)**: dark mode: Discover home, Log out, Report user, Block user, User profile, New Activity step 1, Circle members, Chat details, Chats inbox, My connections, Drafts (empty), This weekend, Activity detail, Contact support, Appearance. Light mode: Discover home, Report user, Profile, Activity notifications.
- **Not looked at after this pass**: the signed-out flow (intro, sign up, OTP, permission prompts), join/check-in/attendance result screens, Circle and activity "published" screens, landscape, other devices, large text on a device. These compile and their logic is tested, but nobody has viewed them since they moved to `StatusScreen`/`CodeField`.
