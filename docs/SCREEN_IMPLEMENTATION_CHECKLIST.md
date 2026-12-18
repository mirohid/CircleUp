# Screen Implementation Checklist

IDs follow the module ranges in the product spec. The original per-screen spec file was not available, so names come from the product brief; rows marked *inferred* filled gaps where the brief listed fewer names than IDs and need your confirmation.

Status: `done` = built on final architecture with VM/use case/mock repo; `pending` = not started (never a placeholder counted as done).

**Progress: 135 / 135 screens implemented against mock repositories.** "Done" means UI + view model + use case + mock repo + tests; nothing is verified against a real backend. Some IDs share one view (see notes).


## AUTH

| ID | Screen | Status | Note |
|---|---|---|---|
| AUTH-001 | Splash | done |  |
| AUTH-002 | Onboarding | done |  |
| AUTH-003 | Welcome | done |  |
| AUTH-004 | Sign Up | done |  |
| AUTH-005 | Login | done |  |
| AUTH-006 | Forgot Password | done |  |
| AUTH-007 | OTP Verification | done |  |
| AUTH-008 | Reset Password | done | inferred |
| AUTH-009 | Profile Setup | done |  |
| AUTH-010 | Select Interests | done |  |
| AUTH-011 | Location Setup | done |  |
| AUTH-012 | Notification Permission | done |  |
| AUTH-013 | Onboarding Completion | done |  |
| AUTH-014 | Account Recovery | done |  |
| AUTH-015 | Password Reset Success | done | inferred |
| AUTH-016 | Session Expired | done | inferred |

## DISC

| ID | Screen | Status | Note |
|---|---|---|---|
| DISC-001 | Discover Home| done |  |
| DISC-002 | Global Search| done |  |
| DISC-003 | Search Results| done | ActivityResultsView, paginated, filter/sort/save-search |
| DISC-004 | Category Discovery| done | categories grid; each opens filtered results |
| DISC-005 | Activity Filters| done |  |
| DISC-006 | Trending Activities| done | reuses ActivityResultsView (sort: popular) plus a section on Home |
| DISC-007 | Location Selector| done | mock city list; 'current location' is mocked |
| DISC-008 | Nearby Map Discovery| done | MapKit, map/list switch |
| DISC-009 | Recommendations| done | Home section + See all list |
| DISC-010 | Upcoming Activities| done | Home section + See all list |
| DISC-011 | Recent Searches| done |  |
| DISC-012 | Search Suggestions| done | inline in Global Search |
| DISC-013 | Saved Searches| done |  |
| DISC-014 | Discovery Preferences| done |  |
| DISC-015 | All Categories  | done | inferred |
| DISC-016 | Weekend Activities  | done | Reuses results VM, grouped by day |
| DISC-017 | Sort Options  | done | Sheet over results screen |
| DISC-018 | Location Permission Denied  | done | inferred |

## ACT

| ID | Screen | Status | Note |
|---|---|---|---|
| ACT-001 | Activity Details| done | role/phase-aware CTA bar;  |
| ACT-002 | Activity Preview| done | Quick Look sheet from card context menu; reusable for CRT-006;  |
| ACT-003 | Join Confirmation| done | waitlist/approval variants;  |
| ACT-004 | Join Request Status| done | withdraw request / leave waitlist;  |
| ACT-005 | Participants| done |  |
| ACT-006 | Location and Directions| done | approximate area only until joined;  |
| ACT-007 | Activity Sharing| done | ShareLink uses circleup:// deep link (universal links pending);  |
| ACT-008 | Activity Reviews| done |  |
| ACT-009 | Write Review| done | attendance required, once per user;  |
| ACT-010 | Host Dashboard| done | stats, check-in code, links;  |
| ACT-011 | Waitlist| done |  |
| ACT-012 | Cancellation| done | host cancels / attendee leaves;  |
| ACT-013 | Check-In| done | 4-digit host code, time-window gated;  |
| ACT-014 | Attendance Confirmation| done |  |
| ACT-015 | Feedback| done | private feedback to host;  |
| ACT-016 | Report Activity| done |  |
| ACT-017 | Saved Confirmation| done | sheet after saving;  |
| ACT-018 | Attendee Profile| done |  |
| ACT-019 | Activity Completion| done |  |
| ACT-020 | Manage Join Requests| done | inferred; approve/decline; inferred |

## CIR

| ID | Screen | Status | Note |
|---|---|---|---|
| CIR-001 | Circle Details| done | join / request / accept invite; private gating |
| CIR-002 | Join Request| done | optional message ≤300 |
| CIR-003 | Community Feed| done | filter, paging, optimistic like |
| CIR-004 | Post Details| done |  |
| CIR-005 | Circle Members| done | role-aware remove; search |
| CIR-006 | Comments| done | threaded, idempotent send |
| CIR-007 | Circle Activities| done |  |
| CIR-008 | Announcements| done | pinned; admin-only to publish |
| CIR-009 | Invite Members| done | duplicates excluded; private = mods only |
| CIR-010 | Invitations| done | accept / decline |
| CIR-011 | Polls| done | vote, change, retract |
| CIR-012 | About and Rules| done |  |
| CIR-013 | Reports| done | post / comment / member; de-duplicated |
| CIR-014 | Moderation| done | reports + log; hide / dismiss |
| CIR-015 | Join Request Management| done | approve / decline |
| CIR-016 | Circle Settings| done | notifications; admin: privacy, approval, posting |
| CIR-017 | Member Profile| done | role change, remove, report |
| CIR-018 | Leave Circle| done | last admin blocked |

## CRT

| ID | Screen | Status | Note |
|---|---|---|---|
| CRT-001 | Create Menu| done |  |
| CRT-002 | Create Activity| done | wizard step 1; autosaves draft |
| CRT-003 | Activity Location and Settings| done | approximate public area + private exact address |
| CRT-004 | Create Post| done | post / poll / announcement (admins only) |
| CRT-005 | Create Circle| done |  |
| CRT-006 | Activity Review| done | final review; idempotent publish |
| CRT-007 | Circle Preview| done |  |
| CRT-008 | Activity Published| done | share link, view, dashboard |
| CRT-009 | Circle Published| done | invite link |
| CRT-010 | Drafts| done | file-backed; cleared on sign out; activities + Circles only |
| CRT-011 | Edit Activity| done | host only; shares form with create |
| CRT-012 | Edit Circle| done | admin only |

## PPL

| ID | Screen | Status | Note |
|---|---|---|---|
| PPL-001 | User Profile| done | actions follow relationship; follow toggle (optimistic) |
| PPL-002 | People Discovery| done | debounced search; paged |
| PPL-003 | Send Connection Request| done | optional note ≤200; idempotent |
| PPL-004 | Connection Request Sent| done |  |
| PPL-005 | Connection Requests| done | received / sent; accept, decline, cancel |
| PPL-006 | My Connections| done | search; swipe to remove |
| PPL-007 | Mutual Connections| done |  |
| PPL-008 | Followers| done |  |
| PPL-009 | Following| done |  |
| PPL-010 | Suggested Friends| done | one-tap connect; dismiss is local only |
| PPL-011 | Block User| done | severs all ties; hides both ways |
| PPL-012 | Report User| done | optional 'also block' |

## CHAT

| ID | Screen | Status | Note |
|---|---|---|---|
| CHAT-001 | Chat Inbox| done |  |
| CHAT-002 | Direct Conversation| done | optimistic send, retry, realtime merge, paging, photos; shared with CHAT-003 |
| CHAT-003 | Group Conversation| done | same screen as CHAT-002 with sender names + members entry |
| CHAT-004 | Message Requests| done | accept / decline / block |
| CHAT-005 | Conversation Details| done | admin rename; media, mute, block/report peer |
| CHAT-006 | Group Members| done | admin remove |
| CHAT-007 | New Conversation| done | connections only; new people go via message request |
| CHAT-008 | Chat Search| done | ≥2 chars; excludes requests and blocked |
| CHAT-009 | Shared Media| done |  |
| CHAT-010 | Media Viewer| done | paged viewer |
| CHAT-011 | Message Details| done | delivery, read-by (groups) |
| CHAT-012 | Group Creation| done | ≥2 connections; idempotent |
| CHAT-013 | Add Members| done | admin only |
| CHAT-014 | Group Notification Settings| done | all / 8h / until turned off |
| CHAT-015 | Leave Group| done | last admin hands off admin |

## NOT

| ID | Screen | Status | Note |
|---|---|---|---|
| NOT-001 | Notifications Center  | done |  |
| NOT-002 | Activity Notifications  | done | Shares NotificationListView (by category) |
| NOT-003 | Connection Notifications  | done | Shares NotificationListView (by category) |
| NOT-004 | Circle Notifications  | done | Shares NotificationListView (by category) |
| NOT-005 | Notification Preferences  | done |  |

## PROF

| ID | Screen | Status | Note |
|---|---|---|---|
| PROF-001 | My Profile| done |  |
| PROF-002 | Edit Profile  | done |  |
| PROF-003 | Profile Preview  | done |  |
| PROF-004 | My Activities  | done |  |
| PROF-005 | Activity History  | done | Shares MyActivitiesView with PROF-004 (history mode) |
| PROF-006 | My Circles  | done |  |
| PROF-007 | Saved Activities  | done |  |
| PROF-008 | My Interests  | done |  |
| PROF-009 | Achievements  | done |  |
| PROF-010 | Account Information  | done |  |

## SET

| ID | Screen | Status | Note |
|---|---|---|---|
| SET-001 | Settings  | done |  |
| SET-002 | Privacy  | done |  |
| SET-003 | Appearance  | done |  |
| SET-004 | Blocked Users  | done |  |
| SET-005 | Help and Support  | done |  |
| SET-006 | About CircleUp  | done |  |
| SET-007 | Security  | done |  |
| SET-008 | Logout  | done |  |
| SET-009 | Delete Account  | done |  |

Non-inventory tab root: Circles tab (My Circles / Explore) is built as the entry to CIR-* screens; it is not counted above.
