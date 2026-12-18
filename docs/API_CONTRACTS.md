# API Contracts

No backend is connected. Repository protocols are the contract; Supabase implementations come in Phase 2.

| Area | Protocol | Status |
|---|---|---|
| Auth (sign up/in, OTP, reset, restore, sign out, Apple) | `AuthRepository` | protocol + mock |
| Onboarding (interests, profile, complete) | `OnboardingRepository` | protocol + mock |
| Activities (detail, join/leave, participants, reviews, check-in, host tools, report) | `ActivityDetailRepository` | protocol + mock |
| Create (activity, Circle, post, media upload) | `ActivityCreationRepository`, `CircleCreationRepository`, `PostRepository`, `MediaUploadRepository`, `DraftRepository` (local, real) | protocol + mock (drafts real) |
| Circles (detail, feed, comments, polls, members, moderation, settings) | `CircleDetailRepository`, `CircleFeedRepository`, `CircleAdminRepository` | protocol + mock |
| People (profiles, discovery, connections, follows, block, report) | `PeopleRepository` | protocol + mock |
| Chats (conversations, messages, requests, groups, media, search, realtime) | `ChatRepository` | protocol + mock |
| Profile (edit, interests, my activities, saved, stats) | `ProfileRepository` | protocol + mock |
| Notifications (list, read state, preferences) | `NotificationRepository` | protocol + mock |
| Settings (privacy, FAQs, support request w/ idempotency key) | `SettingsRepository`; password/sign-out-everywhere/delete on `AuthRepository` | protocol + mock |

Mock behaviour: demo account `demo@circleup.app` / `Password1`; every OTP is `123456`.
Generic REST client (`APIClient`) is tested with URLProtocol stubs; no endpoints are defined yet, none are assumed.
