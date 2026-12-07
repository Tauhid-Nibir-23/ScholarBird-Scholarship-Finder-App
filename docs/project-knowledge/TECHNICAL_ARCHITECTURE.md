# ScholarBird — Technical Architecture

> **Document Classification Note:** Describes the **Verified Architecture** present in the repository today, alongside **Historical / Unstaged Context** (`HEAD` Python scraper backend) and **Cross-Platform Technical Constraints**.

---

## 1. System Topology

```mermaid
flowchart TD
    subgraph Client["Flutter Application (lib/)"]
        Entry["main.dart (ScholarBirdApp)"]
        AuthUI["Auth Screens (/splash, /onboarding, /login, /signup, /verify-email)"]
        StudentShell["Student Shell (/home - BottomNav + Drawer)"]
        ModShell["Moderator Shell (/moderator - Responsive 900px)"]
        AdminShell["Admin Console (/admin - AdminAccessGate + Responsive 900px)"]
        AIHub["AI Hub (/ai-hub/sop, /ai-hub/chat, /ai-hub/profile-analysis)"]
        Services["Service Layer (lib/services/, lib/moderator/services/, lib/ai_hub/)"]
    end

    subgraph Firebase["Firebase Backend (scholarbird-6b7f3)"]
        FBAuth["Firebase Authentication (Email/Password)"]
        Firestore["Cloud Firestore (nam5, firestore.rules)"]
        CF["Cloud Functions v2 (functions/index.js - 14 onCall endpoints)"]
    end

    subgraph External["External Cloud Services"]
        Supabase["Supabase Storage (8 Public Buckets)"]
        Gemini["Google Gemini API (gemini-3.5-flash / flash-lite)"]
    end

    subgraph Scraper["Python Scraper Pipeline (In Git HEAD: backend/)"]
        Orch["ScraperOrchestrator"]
        DAAD["DaadScraper (TAFFY JS Bundles)"]
        Chev["CheveningScraper"]
        Parser["Parser / Normalizer / Deduplicator"]
    end

    Entry --> AuthUI
    Entry --> StudentShell
    Entry --> ModShell
    Entry --> AdminShell
    Entry --> AIHub

    AuthUI --> Services
    StudentShell --> Services
    ModShell --> Services
    AdminShell --> Services
    AIHub --> Services

    Services --> FBAuth
    Services --> Firestore
    Services --> CF
    Services --> Supabase
    Services --> Gemini

    CF --> Firestore
    Orch --> DAAD
    Orch --> Chev
    DAAD --> Parser
    Chev --> Parser
    Parser --> Firestore
```

---

## 2. Technology Stack (Verified Facts)

### Frontend / Client (`pubspec.yaml`)
- **Framework & SDK:** Flutter `>=3.10.0` (verified on `3.44.2`), Dart `>=3.0.0 <4.0.0` (verified on `3.12.2`).
- **Firebase SDKs:**
  - `firebase_core: ^3.15.2`
  - `firebase_auth: ^5.7.0`
  - `cloud_firestore: ^5.0.0`
  - `cloud_functions: ^5.6.2`
  - *(Note: `firebase_storage` is **not** installed; Supabase Storage is used instead.)*
- **Object Storage:** `supabase_flutter: 2.5.6` (used strictly for `Supabase.instance.client.storage` binary uploads and public URL generation).
- **AI Integration:** `google_generative_ai: ^0.4.7` + `flutter_dotenv: ^6.0.1`.
- **Documents, Media & Printing:** `file_picker: 8.1.2`, `image_picker: ^1.1.2`, `pdf: ^3.11.3`, `printing: ^5.14.2`, `cached_network_image: ^3.4.1`.
- **Utilities:** `shared_preferences: ^2.2.2`, `url_launcher: ^6.3.0`, `intl: ^0.20.2`, `http: ^1.2.2`, `cupertino_icons: ^1.0.2`.
- **Linting & Dev:** `flutter_test`, `flutter_lints: ^3.0.0` (with ~120 strict lint rules in `analysis_options.yaml`), `flutter_launcher_icons: ^0.13.1`.

### Serverless Backend (`functions/`)
- **Runtime:** Firebase Cloud Functions v2 (`firebase-functions/v2/https` `onCall`) + `firebase-admin` (CommonJS Node.js in `functions/index.js`, 1,231 lines).
- **Purpose:** Enforces server-side authorization (`assertModerator`, `assertAdmin`), executes atomic multi-document Firestore transactions, backfills legacy application mirrors, grants demo Pro subscriptions (`grantPremiumDemo`), bootstraps owner admin accounts (`bootstrapAdminRole`), and writes immutable audit records to `activity_logs`.

### Data Ingestion Pipeline (Historical / Git `HEAD:backend/`)
- **Language:** Python 3.11+ (`backend/` in commit `acb6059`, currently unstaged-deleted in local working tree).
- **Architecture:** Plugin-discovered scrapers (`BaseScraper` -> `DaadScraper`, `CheveningScraper`) orchestrated by `ScraperOrchestrator` through `normalize` -> `validate` -> `DuplicateDetector` (SHA-256 content hash + `official_id`/`apply_url` keys) -> `ScholarshipEnricher` -> `FirestoreUploader`.

---

## 3. Folder Structure & Module Organization (`lib/`)

```text
lib/
├── main.dart                       # App bootstrap (.env, Firebase, Supabase) & MaterialApp routes
├── firebase_options.dart           # Firebase config (currently hardcoded to Web app options)
├── admin/                          # Admin Console (13 pages + ModeratorManagementService + table/dialog widgets)
├── ai_hub/                         # Modular AI subsystem
│   ├── chat/                       # Context builder, SharedPreferences history store, streaming ChatService
│   ├── models/                     # AI recommendation models
│   ├── profile_analysis/           # Qualitative readiness report screen, service, JSON parser
│   ├── services/                   # Canonical GeminiService (gemini-3.5-flash -> flash-lite fallback)
│   └── sop/                        # 2-stage SOP Generator, Firestore AiHistoryService, PDF builder
├── data/                           # Offline fallback datasets (sample_mentors.dart, sample_mentor_profiles.dart)
├── models/                         # Domain models (Scholarship, UserProfile, DocumentModel, SubscriptionModel,
│   └── moderation/                 #   Mentor*, Reference*, JourneyPost, and ContentReport enums/models)
├── moderator/                      # Moderator Shell, 10 moderation pages, widgets, and domain services
├── screens/                        # Student-facing feature screens
│   ├── ai_advisor/                 # AI Advisor hub & ChatScreen
│   ├── applications/               # MyApplicationsScreen & ApplicationDetailsScreen
│   ├── auth/                       # Splash, Onboarding, Login, SignUp, EmailVerification
│   ├── community/                  # Country-based CommunityScreen & CommunityDetailScreen (currently mock/local)
│   ├── home/                       # HomeScreen shell, HomeContent dashboard, HomeCommunityFeed
│   ├── journey/                    # JourneyListScreen & JourneyPostDetailScreen
│   ├── mentor/                     # Reference Point (faculty directory) screen
│   ├── mentor_hub/                 # Paid Mentor Marketplace (browse, detail, booking, free call, reviews)
│   ├── moderator/                  # Legacy/entry moderator panel screen
│   ├── premium/                    # PremiumUpgradeScreen & ManageSubscriptionScreen
│   ├── profile/                    # Profile hub, Edit Profile, Academic Profile, Preferences, Saved, Notifications
│   ├── resources/                  # ReferenceResourcesScreen & ReferenceResourceDetailScreen
│   └── scholarship/                # ScholarshipsScreen (search/filter/sort) & ScholarshipDetailsScreen
├── services/                       # Cross-cutting services (Auth/Role, Applications, Documents, Supabase, PDF,
│   └── moderator/                  #   SavedScholarships, SubscriptionProvider/Service, Cloud Functions wrappers)
├── shared/scholarship/             # Shared ScholarshipFormPage used across admin/moderator flows
├── theme/                          # scholarbird_theme.dart & app_theme.dart
└── widgets/                        # Shared UI components (NavigationDrawer, PremiumGuard, Cards, Dialogs)
```

---

## 4. State Management, Routing & Data Flow

### State Management
- **No external state management framework** (no Provider/Riverpod/Bloc dependency).
- **Global Reactive State:** `SubscriptionProvider` (`ChangeNotifier`) is instantiated at the root (`_ScholarBirdAppState`) and exposed down the widget tree via `SubscriptionProviderScope` (`InheritedNotifier<SubscriptionProvider>`). It merges live Firestore snapshots (`users/{uid}`) with an offline `SharedPreferences` cache (`scholarbird.local_subscription.v1`).
- **Screen & Feature State:** Managed via `StreamBuilder` over Firestore snapshots for real-time reactivity, `ValueNotifier` (e.g. email resend cooldown timer), and local `StatefulWidget` state with memoization/debouncing (e.g., 250ms search debounce and `_filterSignature` cache in `ScholarshipsScreen`).

### Routing & Navigation
- **Named Routes (`main.dart`):**
  - `/splash`, `/onboarding`, `/login`, `/signup`, `/verify-email`
  - `/home` (Student shell), `/moderator` (`ModeratorShell`), `/admin` (`AdminAccessGate(child: AdminDashboard())`)
  - `/ai-hub/sop`, `/ai-hub/chat`, `/ai-hub/profile-analysis`
- **Imperative Sub-navigation:** Secondary student screens (`ScholarshipDetailsScreen`, `MyApplicationsScreen`, `MentorHubScreen`, `ReferenceResourcesScreen`, `JourneyListScreen`, `PremiumUpgradeScreen`, etc.) and moderator tool screens are pushed via `Navigator.push(MaterialPageRoute(...))` or `_fastPageRoute` (200ms fade).
- **Implication for Web:** Imperative `MaterialPageRoute` pushes do not update browser URLs or support deep-linking to individual scholarships (`/scholarships/:id`) without introducing `onGenerateRoute` or `go_router`.

### Privileged Write Pattern (Dual-Path Cloud Function + Fallback)
- Privileged mutations (application verification, document verification, moderation actions, role changes, user suspension, demo Pro activation) invoke v2 `onCall` Cloud Functions via `AdminCloudFunctions` / `SubscriptionService` so server-side authorization and `activity_logs` auditing run atomically.
- Several admin/moderator services include a client-side Firestore fallback **only** when the Cloud Function throws `not-found`, `unavailable`, or `internal` (designed for local development without the Functions emulator), which still remains subject to `firestore.rules`.

### Cross-Platform Conditional Imports Already Present
- `lib/services/pdf_download.dart` uses conditional export:
  ```dart
  export 'pdf_download_stub.dart' if (dart.library.html) 'pdf_download_web.dart';
  ```
  - Native (`pdf_download_stub.dart`): `Printing.sharePdf`
  - Web (`pdf_download_web.dart`): `dart:html` Blob anchor download *(Note: `dart:html` is legacy and should eventually migrate to `package:web` for Flutter Web Wasm compatibility).*

---

## 5. Platform Support & Plugin Compatibility Matrix (Verified)

Inspection of `lib/firebase_options.dart`, `windows/flutter/generated_plugins.cmake`, and `linux/flutter/generated_plugins.cmake` reveals important platform facts:

| Capability / Package | Android | iOS | Web | Windows | macOS | Linux | Technical Note |
|---|---|---|---|---|---|---|---|
| `firebase_core` | Yes | Yes | Yes | Yes | Yes | **No native plugin** | `firebase_options.dart` currently hardcodes Web `appId` for all platforms. |
| `firebase_auth` | Yes | Yes | Yes | Yes | Yes | **No native plugin** | Official FlutterFire has C++ desktop beta on Windows, not Linux. |
| `cloud_firestore` | Yes | Yes | Yes | Yes | Yes | **No native plugin** | Registered in `windows/flutter/generated_plugins.cmake`; absent on Linux. |
| `cloud_functions` | Yes | Yes | Yes | **No native plugin** | Yes | **No native plugin** | **Critical:** `cloud_functions` is NOT in `windows/` or `linux/` generated plugins! Calling `FirebaseFunctions.instance.httpsCallable` on Windows/Linux requires an HTTPS REST callable adapter (`POST https://us-central1-scholarbird-6b7f3.cloudfunctions.net/<fn>` with Firebase ID token). |
| `supabase_flutter` | Yes | Yes | Yes | Yes | Yes | Yes | Pure Dart HTTP storage uploads (`withData: true` bytes) work across all 6 platforms. |
| `file_picker` | Yes | Yes | Yes | Yes | Yes | Yes | Uses `withData: true` (`Uint8List`), which is already web & desktop safe! |
| `image_picker` | Yes | Yes | Yes | Gallery only | Gallery only | Gallery only | Camera capture (`ImageSource.camera`) on desktop/web needs guard/fallback to file picker. |
| `printing` / `pdf` | Yes | Yes | Yes | Yes | Yes | Yes | Registered in both Windows and Linux CMake plugin lists. |
| `google_generative_ai` | Yes | Yes | Yes | Yes | Yes | Yes | Pure Dart HTTP; however, API key must move behind a Cloud Function proxy before public Web/client release. |
