# ScholarBird - Scholarship Finder App

A modern Flutter application for discovering and applying to scholarships tailored to your academic journey.

## Features

- 🔍 **Discover Scholarships** - Find scholarships tailored for your academic journey
- 📊 **Track Applications** - Keep track of your application progress in one place
- 🎯 **Smart Filtering** - Easily filter scholarships by field, country, and degree
- 💾 **Save Favorites** - Bookmark scholarships for later review
- 👤 **User Profile** - Manage your profile and preferences
- 🛡️ **Moderator Panel** — Triage reports, hide reference points, suspend bad actors, and route escalations to admins
- 🛠️ **Admin Console** — Promote moderators, manage roles, and review audit trails

## Getting Started

### Prerequisites

- Flutter SDK (`>=3.24.0`, verified on `3.44.2`)
- Dart SDK (`^3.6.0`, verified on `3.12.2` with native Pub Workspaces)
- Node.js 20+ (for `backend/firebase/functions`)
- Python 3.12+ (for `backend/` scrapers)

### Installation

1. Clone the repository
```bash
git clone https://github.com/Tauhid-Nibir-23/ScholarBird-Scholarship-Finder-App.git
cd ScholarBird
```

2. Install workspace dependencies
```bash
flutter pub get
```

3. Run any of the three platform targets
```bash
# Mobile (Android / iOS)
cd apps/mobile && flutter run

# Web (Chrome / Edge / Safari / Firefox)
cd apps/web && flutter run -d chrome

# Desktop (Windows / Linux / macOS)
cd apps/desktop && flutter run -d windows
```

4. Run verification suites
```bash
flutter analyze packages apps
flutter test
node --check backend/firebase/functions/index.js
python -m pytest backend/tests -v
```

## Project Structure

ScholarBird uses a native Dart **Pub Workspace** enforcing strict `Presentation -> Domain <- Data` layering across three platform applications:

```
apps/
├── mobile/                         # Android & iOS target (bottom nav + drawer)
├── web/                            # Web target (URL routing + Firebase Hosting)
└── desktop/                        # Windows / Linux / macOS target (sidebar + shortcuts)

packages/
├── domain/                         # Pure Dart entities, repository contracts, use cases
├── core/                           # Config, routes, errors, breakpoints, ScholarBirdAssets & Scope
├── design_system/                  # Blue & White Material 3 theme tokens & adaptive shell
├── data/                           # Firebase/Supabase/Cloud Function/Linux REST repositories
└── presentation/                   # Shared feature UIs decoupled from backend SDKs

backend/
├── firebase/
│   ├── firestore.rules             # Server-side security rules
│   ├── firestore.indexes.json      # Composite indexes
│   └── functions/                  # Firebase Cloud Functions (v2 onCall, incl. aiGenerate proxy)
└── ...                             # Preserved DAAD/Chevening Python scrapers & pytest suite
```

## Moderator System

ScholarBird has a dedicated **moderator** role sitting between "user" and "admin". Moderators handle day-to-day content safety work; admins stay focused on role management and platform-level policy.

### Role states

The `ModeratorRole` enum in `lib/services/moderator/moderator_role.dart` has three values:

| State           | Meaning                                          |
|-----------------|--------------------------------------------------|
| `signedOut`     | No Firebase user is signed in.                   |
| `denied`        | Signed in, but the user doc lacks the moderator bit. |
| `moderator`     | Signed in **and** the user doc has `role == 'moderator'` (with `isModerator: true` mirrored for fast Firestore filters). |

`AdminAccessGate` (`lib/services/admin_access_gate.dart`) is the wrapper widget that decides whether to render the requested screen or a "denied" / "loading" surface. Both admin and moderator surfaces route through it.

### Moderator shell

`lib/moderator/moderator_shell.dart` implements the moderator shell:

- Five destinations: **Home**, **Scholarships**, **Applications**, **Community**, **Profile**.
- Adapts its layout at **`kModeratorBreakpoint = 900`**:
  - **Narrow** (phone-sized) renders a Material 3 `NavigationBar` at the bottom.
  - **Wide** (tablet / desktop) renders a 248-px sidebar with a `_SidebarTile` per destination.
- Each destination's page is a stand-alone widget — easier to test and to deep-link to.

### Moderator tools

The profile page exposes a tools menu (`kModeratorTools` in `lib/moderator/pages/moderator_profile_page.dart`) that opens dedicated full-screen workspaces:

| Route                        | Title             | Purpose                                              |
|------------------------------|-------------------|------------------------------------------------------|
| `/moderator/reports`         | Reports queue     | All content reports across the platform.            |
| `/moderator/tickets`         | Support tickets   | Triage user-submitted help requests.                |
| `/moderator/reference-points`| Reference points  | Flag or hide reference data (universities, embassies). |
| `/moderator/activity`        | My activity       | Live audit trail of actions taken by this moderator. |
| `/moderator/mentors`         | Mentors           | Hide or restore mentor marketplace entries.          |
| `/moderator/contact`         | Contact messages  | Inbox of user-submitted contact-form messages.       |

### Privileged writes

All privileged writes (role changes, suspensions, moderation actions) go through Firebase Cloud Functions so the audit log captures every change with the actor's uid and reason. The client falls back to a direct Firestore write only when the function returns `not-found` / `unavailable` / `internal` — useful for local emulators without the functions emulator running.

### Admin → moderator workflow

1. Admin opens the **Moderator Management** page (`lib/admin/moderator_management_page.dart`).
2. Admin types an email and taps **Add moderator** — the call is routed to `setUserRole` Cloud Function, which flips `role`, `isModerator`, and writes `roleUpdatedAt` + `moderatorSince`.
3. To temporarily disable a moderator, the admin taps **Suspend** — routes through `suspendUser` (`suspended: true`, `suspendedAt`, optional reason). The user doc is preserved, so a later **Reinstate** restores the role without losing history.

## Firebase Cloud Functions

All functions live in `functions/index.js` and are exposed as v2 `onCall` HTTPS endpoints.

| Function                    | Purpose                                                                                                    |
|-----------------------------|------------------------------------------------------------------------------------------------------------|
| `startScholarshipTracking`  | Opens a tracking record for a student on a scholarship.                                                    |
| `updateScholarshipTracking` | Updates the status / notes of an existing tracking record.                                                 |
| `moderationApplyAction`     | Applies a moderator action (hide / restore / delete / warn) to a target, writes an audit-log entry.       |
| `moderationAssignReport`    | Assigns a report to a moderator (sets `assignedTo`, `assignedAt`, `status: in_progress`).                 |
| `moderationReferToAdmin`    | Escalates a report to the admin queue with a reason.                                                       |
| `verifyApplication`         | Admin-only verification of an application — writes the verified metadata + audit-log entry.               |
| `verifyDocument`            | Admin-only verification of a document — writes the verified metadata + audit-log entry.                   |
| `setUserRole`               | Sets a user's role (`user` / `moderator` / `admin`) and mirrors the boolean flags.                        |
| `suspendUser`               | Suspends a user account with an optional reason.                                                          |
| `reinstateUser`             | Lifts a suspension.                                                                                        |
| `adminListApplications`     | Admin-only paginated listing of applications for the management console.                                   |
| `moderatorApplyForApplicant`| Moderator-initiated application submitted on behalf of an applicant.                                       |
| `grantPremiumDemo`          | Server-authoritative demo premium activation (`pro_monthly`, `pro_six_months`, `pro_yearly`, `pro_lifetime`). |
| `aiGenerate`                | Server-side Gemini AI proxy using Firebase Secret `GEMINI_API_KEY` (zero client secret exposure). |

### Why route through Cloud Functions?

- **Audit log** — every privileged write records `actorUid`, `action`, `targetIds`, `reason`, and `at`.
- **Atomicity** — role + mirror flags + timestamp land in one transaction.
- **Consistency** — the same function backs the admin console, the moderator profile, and any future automation.

## Testing

| Test file                                                     | Coverage                                                                                              |
|---------------------------------------------------------------|------------------------------------------------------------------------------------------------------|
| `test/moderator/moderator_shell_test.dart`                    | Shell layout/breakpoint logic, `ModeratorDestinationSpec` ordering, `kModeratorBreakpoint` constant. |
| `test/moderator/moderator_profile_page_test.dart`             | `kModeratorTools` contract, `moderatorToolTitleForRoute` mapping, tile/icon rendering.              |
| `test/admin/moderator_management_service_test.dart`           | `ModeratorRow` derived getters (displayName, email, suspended, lastLogin, moderatorSince).            |
| `test/moderator/report_content_dialog_test.dart`              | Report form widget rendering & state changes.                                                        |
| `test/services/moderator/moderation_action_runner_test.dart`  | Validator behavior on the action runner.                                                             |
| `test/services/moderator/moderator_classification_test.dart`  | Priority / `canResolve` classification logic.                                                        |
| `test/premium_upgrade_screen_test.dart`                       | Premium upgrade screen flow.                                                                          |
| `test/widget_test.dart`                                       | Login screen role chooser smoke.                                                                      |

Run the full suite with:

```bash
flutter test
```

## Security

- **Firestore rules** (`backend/firebase/firestore.rules`) — moderator/admin privileges cannot be self-assigned at signup (`isSelfAssignableRole(role)` allows `'user'` only, with protected flags checked on `create`), and per-user AI Hub history (`users/{uid}/aiHub/{hubDoc}/items/{itemId}`) is explicitly authorized for owners and admins.
- **Gemini AI Server Proxy** (`aiGenerate` in `backend/firebase/functions/index.js`) — client builds do not bundle `.env` or embed Gemini API keys; authenticated users invoke `aiGenerate` backed by Firebase Functions secrets.
- **Cloud Functions** — every privileged function checks `request.auth.token.admin == true` (or `moderator == true` for `moderation*`) before writing.
- **Client never bypasses** — even the offline fallback only writes to fields the user already has rule permission for.

## Dependencies

- `flutter` - UI framework
- `shared_preferences` - Local storage
- `cupertino_icons` - iOS-style icons

## License

This project is licensed under the MIT License.

## Support

For support, email support@scholarbird.app or create an issue on GitHub.

