# ScholarBird — Performance & Scalability Audit

**Scope:** Flutter multi-platform workspace (`apps/mobile`, `apps/web`, `apps/desktop`, `packages/core`, `packages/domain`, `packages/data`, `packages/design_system`, `packages/presentation`) and Firebase Cloud Backend (`backend/firebase/functions/index.js`, `backend/firebase/firestore.indexes.json`).

---

## 1. Executive Summary & Measured Baseline

Before applying optimizations, static inspection of `packages/data/lib/`, `packages/presentation/lib/`, and `backend/firebase/` identified six systemic bottlenecks affecting Firestore read amplification, UI rebuild/stream churn, startup sequencing, AI latency bounds, and offline degradation.

| Metric | Pre-Optimization Baseline | Post-Optimization Observed | Notes |
| --- | --- | --- | --- |
| Flutter Analyzer (`errors` / `warnings`) | 0 errors, 0 warnings | 0 errors, 0 warnings (`ANALYZE=0`) | Verified across `packages/`, `apps/`, and performance test suite |
| Flutter Test Suite | 144 / 144 passed | 151 / 151 passed (`12.47s` wall clock) | Added 7 performance & reliability regression tests |
| Node Cloud Function Security & Reliability Tests | 10 / 10 passed | 11 / 11 passed (`119.57ms`) | Added `aiGenerate` `AbortSignal.timeout` & usage-telemetry test |
| Python Backend Scraper Tests | 111 / 111 passed (`11.63s`) | 111 / 111 passed (`10.94s`) | Unchanged scraper logic verified clean |
| Web Build (`apps/web/build/web`) | `43,316,065` bytes (`main.dart.js`: `3,301,997` B; `canvaskit`: `38,475,613` B; `43.9s`) | `43,339,235` bytes (`main.dart.js`: `3,324,474` B; `canvaskit`: `38,475,613` B; `50.5s`) | `+22,477` B (`+0.68%` JS bundle) for cache, pagination, and network monitor; icon font tree-shaken 98.8% |
| Android Debug APK (`app-debug.apk`) | `196,445,476` bytes (`28.2s`) | `196,477,322` bytes (`31.7s` Gradle) | `+31,846` B (`+0.016%`) |
| Windows Desktop Native Build | Blocked (missing Visual Studio C++ workload) | Blocked (same host toolchain constraint) | Desktop shell/routing verified via headless Flutter widget tests & static analysis |

---

## 2. Bottlenecks Identified During Audit

### 2.1 Firestore Read Amplification & Missing Bounds
1. **Unbounded Scholarship Collection Downloads:** `FirebaseScholarshipRepository.watchScholarships` opened `.collection('scholarships').snapshots()` without `.limit(...)`, downloading every document in the database on mount.
2. **Duplicate Collection Listeners:** `StudentHomeView`, `ScholarshipDiscoveryView`, and `AiAdvisorView` each opened separate subscriptions to `watchScholarships()`. Tab switches in `MobileShellScreen`, `WebShellScreen`, and `DesktopShellScreen` destroyed active pages and forced full Firestore re-subscriptions on return.
3. **Unbounded Supporting Collection Streams:** Active repositories in `packages/data/lib/repositories/` (`watchAllUsers`, `watchUserApplications`, `watchAllApplications`, `watchApprovedPosts`, `watchPendingPosts`, `watchComments`, `watchMentors`, `watchUserBookings`, `watchReviews`, `watchReports`, `watchJourneyPosts`, `watchReferenceResources`, `watchAcademicReferences`, `watchUserAssistanceRequests`, `watchAllAssistanceRequests`, `watchAllMentorBookings`, `watchAllPaymentRecords`) opened `.snapshots()` queries without `.limit(...)`.
4. **Missing Server Pagination & Indexes:** `ScholarshipDiscoveryView` sliced the first 20 items *in memory* after downloading the entire stream. `backend/firebase/firestore.indexes.json` lacked composite indexes for `scholarships` (`isHidden + title`, `isHidden + country + title`), `assistance_requests` (`userId + createdAt`), `mentor_bookings` (`userId + createdAt`), and `community_posts` (`status + channelId + createdAt`).
5. **Unbounded Cloud Function Scans:** `adminListApplications` (`backend/firebase/functions/index.js`) queried `.collection('applications').get()` and every `/users/*/applications` subcollection sequentially without document caps.

### 2.2 Flutter Rendering, Memory & Event Handling
1. **Synchronous Keystroke Filtering:** `ScholarshipDiscoveryView` ran `_filterUseCase` and called `setState` on every `onChanged` keystroke without debouncing.
2. **Tab Destruction on Navigation:** All three shells (`MobileShellScreen`, `WebShellScreen`, `DesktopShellScreen`) rendered `pages[_index]` directly rather than keeping visited tabs alive lazily.
3. **Full-Resolution Logo Bitmap Decoding:** `ScholarBirdLogo` rendered `Image.asset(...)` without `cacheWidth`/`cacheHeight`, decoding full source dimensions even for `28px`–`36px` toolbar icons.
4. **Cascading Multi-Stream Rebuilds:** `_AdminRevenueTab` in `admin_console_view.dart` nested 4 `StreamBuilder` widgets vertically, causing every outer `users` stream event to dispose and re-subscribe all 3 inner revenue streams.
5. **Sequential Startup I/O:** `MobileBootstrap`, `WebBootstrap`, and `DesktopBootstrap` awaited `Firebase.initializeApp(...)` before starting `Supabase.initialize(...)`, with no timeout guard if Supabase initialization stalled on a degraded network.

### 2.3 AI Proxy Latency & Network Resilience
1. **Missing Upstream `fetch` Timeouts:** `aiGenerate` (`backend/firebase/functions/index.js`) and `validateSslcommerzPayment` called `fetch(...)` with no `AbortSignal.timeout(...)`.
2. **Unbounded AI Candidate Prompt Payloads:** `AiAdvisorView` passed the entire `watchScholarships().first` result into `recommendScholarships(...)`, inflating Gemini token usage and latency as the scholarship catalog grows.
3. **Missing AI Usage Telemetry & Transient Recovery:** `CloudAiRepository` lacked per-call timeout wrappers, transient backoff retries, and session telemetry metrics (`totalRequests`, `successfulRequests`, `failedRequests`, `lastLatencyMs`, `lastModel`).
4. **REST Polling Lifecycle & Timeout Gaps:** `LinuxFirebaseRestAdapter` (`packages/data/lib/datasources/linux_rest_backend.dart`) performed REST `get` requests without explicit `.timeout(...)` and used `async* while(true)` without cancellation state guards.
