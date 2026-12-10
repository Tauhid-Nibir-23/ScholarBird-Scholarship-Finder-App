# ScholarBird System Map

> Audit Date: 2026-12-10  
> Scope: Full read-only architecture and module inventory of `ScholarBird — Fly Towards Your Future` across Mobile, Web, Desktop, shared packages, legacy root tree, and backend services.

---

## 1. Architecture Overview

ScholarBird uses a clean Dart workspace (`pubspec.yaml` workspace resolution) enforcing the directional dependency rule:

```text
apps/{mobile,web,desktop} ──▶ packages/presentation ──▶ packages/domain ◀── packages/data
         │                             │                                        │
         └──────────────▶ packages/core ◀───────────────────────────────────────┘
         └──────────────▶ packages/design_system
```

- **`packages/domain` (20 `.dart` files)**: Pure Dart entities, enums, domain services, repository interfaces, and use cases. Verified **0 Flutter, Firebase, Supabase, or Gemini SDK imports** (enforced also by `test/architecture/layered_architecture_test.dart`).
- **`packages/core` (8 `.dart` files)**: `AppConfig`, `FirebaseClientConfig`, `SupabaseConfig`, `ScholarBirdRoutes`, canonical Firestore collection constants, `AppException` hierarchy, `NetworkStatusMonitor`, `RetryHelper`, `ScholarBirdScope` (`InheritedWidget`), `ScholarBirdAssets`, and responsive utilities.
- **`packages/design_system` (6 `.dart` files)**: Blue-and-white palette (`ScholarBirdColors`, `AppColors`), typography (`AppText`), spacing (`ScholarBirdBreakpoints`, `ScholarBirdSpacing`), Material theme (`ScholarBirdTheme`), and reusable adaptive widgets (`scholarbird_widgets.dart`).
- **`packages/data` (19 `.dart` files)**: Repository implementations (`Firebase*`, `CloudAiRepository`, `ServerSslCommerzPaymentGateway`), Firestore mappers (`FirestoreMappers`), `CrossPlatformFunctionsGateway`, `LinuxFirebaseRestAdapter`, `PrivateDocumentStorageService`, `PdfExportService`, `ScholarshipLocalCache`, `LocalChatHistoryStore`, bundled faculty references, and `ScholarBirdDependenciesFactory`.
- **`packages/presentation` (19 `.dart` files)**: Platform-neutral feature screens and role consoles (`auth`, `home`, `scholarship`, `applications`, `community`, `ai_hub`, `mentor`, `profile`, `subscription`, `admin`, `moderator`). Imports only `flutter`, `scholarbird_core`, `scholarbird_design_system`, `scholarbird_domain`, `printing`, and `url_launcher` — **0 direct Firebase/Supabase/Gemini imports**.
- **Thin App Shells (`apps/`)**:
  - `apps/mobile/lib/` (5 `.dart` files): Android / iOS target (`MobileBootstrap`, `ScholarBirdMobileApp`, `MobileRouter`, `MobileShellScreen`).
  - `apps/web/lib/` (16 `.dart` files): Web SPA target (`WebBootstrap`, `ScholarBirdWebApp`, `WebRouter`, `WebShellScreen`, `WebHomeView` + Sponsor strip & Bird Assistant, `WebEditProfileView`, `WebDocumentsView`, `WebNotificationsView`, Web file picker & Web camera/media capture).
  - `apps/desktop/lib/` (5 `.dart` files): Windows / Linux / macOS target (`DesktopBootstrap`, `ScholarBirdDesktopApp`, `DesktopRouter`, `DesktopShellScreen` with `CallbackShortcuts`).
- **Legacy Root Application (`lib/`, 182 `.dart` files)**: Pre-migration monolithic app (`lib/main.dart`, `lib/screens/*`, `lib/services/*`, `lib/admin/*`, `lib/moderator/*`, `lib/ai_hub/*`, `lib/models/*`, `lib/widgets/*`, `lib/theme/*`) and root platform folders (`android/`, `ios/`, `web/`, `linux/`, `macos/`, `windows/`). Retained for compatibility and still imported by **12** unit/widget test files in `test/`, while active `apps/*` and `packages/*` do **not** import `package:ScholarBird/...`.
- **Backend (`backend/`)**:
  - **Firebase Rules & Indexes**: `backend/firebase/firestore.rules` (716 lines), `backend/firebase/firestore.indexes.json` (30 composite indexes, 1 field override), `backend/firebase/storage.rules` (deny-all baseline).
  - **Firebase Cloud Functions (Blaze-only)**: `backend/firebase/functions/index.js` (3,704 lines, **24 exported HTTPS/Callable functions**). *Blocked on Firebase Spark plan.*
  - **Cloudflare Gemini Proxy Worker**: `backend/cloudflare/gemini-proxy-worker/src/index.js` (1,046 lines), `local-proxy-server.js`, `wrangler.toml`, `security.test.js`.
  - **Supabase Storage Policies**: `backend/supabase/storage_policies.sql` (private `documents` bucket + public media buckets).
  - **Python Scrapers, Parser, Recommendation, Lifecycle & Search (`backend/`, 75 `.py` files)**: Registry-based Chevening & DAAD scrapers, extractors/normalizers/deduplicators (`rapidfuzz`), Firestore batch uploader, APScheduler runner, search indexer, lifecycle engine, and recommendation engine.

---

## 2. Module & File Counts (Directly Verified)

| Area | Path | File Count | Role |
|---|---|---:|---|
| Core package | `packages/core/lib` | 8 `.dart` | Config, routing constants, DI scope, errors, retry |
| Domain package | `packages/domain/lib` | 20 `.dart` | Pure Dart entities, policies, use cases, repository contracts |
| Design system | `packages/design_system/lib` | 6 `.dart` | Tokens, theme, adaptive navigation, tables, badges |
| Data package | `packages/data/lib` | 19 `.dart` | Firestore/REST adapters, AI proxy, SSLCommerz, caching |
| Presentation package | `packages/presentation/lib` | 19 `.dart` | Shared student, admin, and moderator UIs |
| Mobile shell | `apps/mobile/lib` | 5 `.dart` | Mobile bootstrap, router, bottom-nav + drawer shell |
| Web shell & extensions | `apps/web/lib` | 16 `.dart` | Web bootstrap, URL router, web shell, profile/docs/notif, camera |
| Desktop shell | `apps/desktop/lib` | 5 `.dart` | Desktop bootstrap, router, adaptive sidebar + shortcuts |
| **Active 3-platform total** | `packages/*` + `apps/*/lib` | **98 `.dart`** | **198 public Dart classes/enums/mixins** |
| Legacy root app | `lib/` | 182 `.dart` | Retained pre-migration monolithic app |
| Dart automated tests | `test/` | 24 `.dart` | 204 test cases (`flutter test --no-pub`) |
| Python backend | `backend/` | 75 `.py` | Scrapers, parser, orchestrator, recommender, 8 test files |
| Node/JS backend | `backend/` | 7 `.js` | Cloud Functions, Cloudflare Worker, rules & security tests |

---

## 3. Platform Entry Points & Bootstraps

| Platform | Entry Point | Bootstrapper | Root Widget | Env / Runtime Notes |
|---|---|---|---|---|
| **Mobile** | `apps/mobile/lib/main.dart` | `MobileBootstrap.initialize()` | `ScholarBirdMobileApp` | Initializes Firebase + Supabase (6s timeout fallback) + `ScholarBirdDependenciesFactory.create(AppPlatformTarget.mobile)` |
| **Web** | `apps/web/lib/main.dart` | `WebBootstrap.initialize()` | `ScholarBirdWebApp` | Wraps `ScholarshipMediaCaptureScope` (`pickWebScholarshipImage`, `captureWebScholarshipFromCamera`) + `WebRouter`; initial route `/home` |
| **Desktop** | `apps/desktop/lib/main.dart` | `DesktopBootstrap.initialize()` | `ScholarBirdDesktopApp` | Skips `Firebase.initializeApp()` on Linux (`isLinux`); creates `LinuxFirebaseRestAdapter` using `FirebaseClientConfig.webApiKey` + restores `SharedPreferences` session |
| **Legacy Monolith** | `lib/main.dart` | Inline `main()` | `ScholarBirdApp` | Uses legacy `SubscriptionProviderScope`, `/splash` initial route, and hardcoded `Map<String, WidgetBuilder>` |

---

## 4. Navigation & Route Map

Canonical route constants in `packages/core/lib/constants/firestore_collections.dart:19-42` (`ScholarBirdRoutes`, 22 constants) vs actual router coverage:

| Route Constant | Path | Web (`WebRouter`) | Mobile (`MobileRouter`) | Desktop (`DesktopRouter`) | Notes |
|---|---|---|---|---|---|
| `splash` | `/` | `_WebAuthGate('/home')` | `_MobileEntryGate` | `_DesktopEntryGate` | `RoleAuthGate` checks auth & role |
| `onboarding` | `/onboarding` | `OnboardingView` | *Falls through to default gate* | *Falls through to default gate* | No named `/onboarding` route on Mobile/Desktop |
| `login` | `/login` | `_WebAuthGate('/home')` | `_MobileEntryGate` | `_DesktopEntryGate` | Renders `LoginView` when signed out |
| `signup` | `/signup` | `SignUpView` | `SignUpView` | `SignUpView` | Student-only (`role: 'user'`) |
| `verifyEmail` | `/verify-email` | *Unmapped (defaults to tab 0)* | *Unmapped* | *Unmapped* | Handled via `EmailVerificationBanner` in Web/Shared Profile |
| `home` | `/home` | `WebShellScreen(tab 0)` | `MobileShellScreen` | `DesktopShellScreen` | Via `RoleAuthGate` |
| `scholarships` | `/scholarships` | `WebShellScreen(tab 1)` | *Tab 1 via Shell only* | *Tab 1 / Ctrl+2 only* | Named push on Mobile/Desktop drops to Tab 0 |
| `scholarshipDetails` | `/scholarship-details` | *Pushed via `MaterialPageRoute`* | *Pushed via `MaterialPageRoute`* | *Pushed via `MaterialPageRoute`* | Not registered in any `onGenerateRoute` |
| `applications` | `/applications` | `WebShellScreen(tab 2)` | *Tab 2 via Shell only* | *Tab 2 / Ctrl+3 only* | Named push on Mobile/Desktop drops to Tab 0 |
| `saved` | `/saved` | `ScholarshipDiscoveryView(initialSavedOnly: true)` | *Filter chip inside Tab 1* | *Filter chip inside Tab 1* | Web supports `#/saved`; Mobile/Desktop ignore `/saved` |
| `profile` | `/profile` | `WebShellScreen(tab 6)` | *Tab 6 via Shell only* | *Tab 6 / Ctrl+7 only* | Named push on Mobile/Desktop drops to Tab 0 |
| `community` | `/community` | `WebShellScreen(tab 3)` | *Tab 3 via Shell only* | *Tab 3 / Ctrl+4 only* | Named push on Mobile/Desktop drops to Tab 0 |
| `aiAdvisor` | `/ai-advisor` | `WebShellScreen(tab 4)` | *Tab 4 via Shell only* | *Tab 4 / Ctrl+5 only* | Named push on Mobile/Desktop drops to Tab 0 |
| `sopGenerator` | `/sop-generator` | *Pushed via `MaterialPageRoute`* | *Pushed via `MaterialPageRoute`* | *Pushed via `MaterialPageRoute`* | Opens `AiPromptWorkspaceView` |
| `profileAnalysis` | `/profile-analysis` | *Pushed via `MaterialPageRoute`* | *Pushed via `MaterialPageRoute`* | *Pushed via `MaterialPageRoute`* | Opens `AiPromptWorkspaceView` |
| `aiChat` | `/ai-chat` | *Pushed / Web Bird popup* | *Pushed from `AiAdvisorView`* | *Pushed from `AiAdvisorView`* | Opens `AiAssistantChatView` |
| `mentors` | `/mentors` | `WebShellScreen(tab 5)` | *Tab 5 via Shell only* | *Tab 5 / Ctrl+6 only* | Named push on Mobile/Desktop drops to Tab 0 |
| `resources` | `/resources` | `ReferenceResourcesView` | *Pushed from Profile* | *Pushed from Profile* | Web supports `#/resources` |
| `journey` | `/journey` | `JourneyListView` | *Pushed from Profile* | *Pushed from Profile* | Web supports `#/journey` |
| `subscription` | `/subscription` | `ManageSubscriptionView` | *Pushed from Profile* | *Pushed from Profile* | Web supports `#/subscription` |
| `admin` | `/admin` | `RoleAuthGate -> AdminConsoleView` | `RoleAuthGate -> AdminConsoleView` | `RoleAuthGate -> AdminConsoleView` | `MobileRouter.buildHomeForRole` is unused dead code |
| `moderator` | `/moderator` | `RoleAuthGate -> ModeratorWorkspaceView` | `RoleAuthGate -> ModeratorWorkspaceView` | `RoleAuthGate -> ModeratorWorkspaceView` | Role-gated in `RoleAuthGate` (Web: 6 tabs; Mobile/Desktop: 2 tabs) |

---

## 5. External Integrations & Services

| Integration | Purpose | Active Client Adapter | Server / Rules Backing |
|---|---|---|---|
| **Firebase Auth** | Email/password sign-in, student signup, reset, email verification, ID tokens | `FirebaseAuthRepository` + `LinuxFirebaseRestAdapter` (IdentityToolkit REST) | Firestore `/users/{uid}` role/status profile |
| **Cloud Firestore** | Primary DB (`scholarships`, `users`, `applications`, `community_posts`, `mentors_marketplace`, `mentor_bookings`, `assistance_requests`, `notifications`, `content_reports`, `activity_logs`, etc.) | Native `cloud_firestore` (Android/iOS/Web/macOS/Windows) + partial REST (`LinuxFirebaseRestAdapter` on 3 repos only) | `backend/firebase/firestore.rules` + `firestore.indexes.json` |
| **Firebase Cloud Functions** *(Blaze)* | 24 callables/HTTP endpoints (SSLCommerz payments, private doc URLs, app tracking/review, RBAC mutations, AI fallback) | `CrossPlatformFunctionsGateway` (native SDK + HTTPS wire protocol on Windows/Linux) | `backend/firebase/functions/index.js` — **Cannot deploy under Spark constraint** |
| **Cloudflare Workers AI Proxy** *(Spark-safe)* | Gemini Developer API gateway holding `GEMINI_API_KEY` secret server-side, verifying Firebase ID token & Pro/staff entitlement | `CloudAiRepository` (`GEMINI_PROXY_URL`, supports text + SSE + multimodal flyer bytes up to 4 MB) | `backend/cloudflare/gemini-proxy-worker/src/index.js` (note `config/env/production.json` currently has `GEMINI_PROXY_URL: ""`) |
| **Supabase Storage** | Public media buckets (`profile-images`, `scholarship-banners`, `mentor-images`, etc.) & private `documents` bucket | Direct `Supabase.instance.client.storage` for public avatars/banners; Cloud Functions signed URLs for private `documents` | `backend/supabase/storage_policies.sql` |
| **SSLCommerz** | BDT payment gateway for Pro Membership, Application Assistance, Mentor Bookings | `ServerSslCommerzPaymentGateway` -> Cloud Functions | `createPaymentSession`, `sslcommerzIpn`, `verifySslCommerzPayment`, `confirmAssistancePayment`, `confirmMentorBookingPayment` |

---

## 6. Package Boundaries, Duplicates & Orphaned Code

1. **Duplicate Legacy Tree (`lib/`, 182 files) vs Layered Packages (`packages/*`, 72 files)**:
   - Nearly every screen, model, and service exists twice: legacy `lib/` (`AdminDashboard`, `ModeratorShell`, `SopGeneratorScreen`, `EditProfile`, `HomeScreen`, etc.) and `packages/{domain,data,presentation}`.
   - **12 test files** under `test/` still test `package:ScholarBird/...` (`lib/`) instead of the active `apps/` + `packages/` implementations.
2. **Dead / Unwired Active Components**:
   - `MobileRouter.buildHomeForRole` (`apps/mobile/lib/app/router/mobile_router.dart:11-33`) is never called.
   - `PdfExportService` (`packages/data/lib/services/pdf_export_service.dart:11-21`) has **0 callers** anywhere in `packages/` or `apps/`.
   - `KnowledgeRepository.addAcademicReference` / `deleteAcademicReference` have **0 UI callers** in active `packages/presentation/` or `apps/`.
   - `ScholarBirdScope.assistanceRepository` / `monetizationRepository` vs Web-only views (`WebEditProfileView`, `WebDocumentsView`, `WebNotificationsView` exist only under `apps/web/lib/presentation/screens/`, not in shared `packages/presentation/`).
