# ScholarBird — Performance Optimization Report

Every optimization documented below was implemented in source code, verified with `flutter analyze`, `flutter test` (`151/151`), `node --test` (`11/11`), `pytest` (`111/111`), and re-verified with Web and Android debug builds.

---

## 1. Firestore & Data Layer Optimizations

1. **Ref-Counted Shared Broadcast Stream + Bounded Live Windows (`FirebaseScholarshipRepository`):**
   - `packages/data/lib/repositories/firebase_scholarship_and_application_repository.dart` now shares a replaying `_SharedScholarshipStream` keyed by `includeHidden`, eliminating redundant Firestore listeners when navigating between `StudentHomeView`, `ScholarshipDiscoveryView`, and `AiAdvisorView`.
   - Live scholarship snapshots are bounded via `.limit(liveQueryLimit)` (`200` visible, `250` including hidden) and filter `isHidden == false` server-side when `!includeHidden`.
2. **Cursor-Based Server Pagination (`PaginatedScholarshipRepository`):**
   - Defined `ScholarshipPage` (`packages/domain/lib/entities/scholarship.dart`) and `PaginatedScholarshipRepository` + `ScholarshipRepositoryPaginationExt` (`packages/domain/lib/repositories/repositories.dart`) so repositories paginate without breaking existing test doubles.
   - `FirebaseScholarshipRepository.fetchScholarshipsPage(...)` executes Firestore cursor pagination via `.orderBy('title').startAfterDocument(cursor).limit(fetchSize)` with optional `country` filtering and bounded Linux REST fallback.
3. **Collection Query Bounds & Composite Indexes:**
   - Added `.limit(...)` bounds (`60`–`250` records per view) across `firebase_auth_and_user_repository.dart`, `firebase_community_mentor_knowledge_repository.dart`, `firebase_monetization_repository.dart`, and `firebase_scholarship_and_application_repository.dart`.
   - Added matching composite indexes to `backend/firebase/firestore.indexes.json` for `scholarships` (`isHidden + title`, `isHidden + country + title`), `assistance_requests` (`userId + createdAt`), `mentor_bookings` (`userId + createdAt`), and `community_posts` (`status + channelId + createdAt`).
   - Bounded `adminListApplications` in `backend/firebase/functions/index.js` (`applications` capped at `.limit(500)`, `users` mirror scan capped at `.limit(200)`).
4. **REST & Callable Timeout Enforcement:**
   - `CrossPlatformFunctionsGateway` (`packages/data/lib/datasources/functions_transport.dart`) configures `HttpsCallableOptions(timeout: _timeout)` (`30s` default) on native SDK calls alongside the `30s` HTTP wire fallback timeout.
   - `LinuxFirebaseRestAdapter` adds `15s` `.timeout(...)` guards on REST `getDocument`/`listCollection` calls and cancellation-aware stream controller cleanup in `watchCollection`.

---

## 2. Caching & Offline Reliability

1. **Two-Tier Scholarship Cache (`ScholarshipLocalCache`):**
   - Created `packages/data/lib/cache/scholarship_local_cache.dart` backed by an in-memory `5`-minute TTL buffer and persistent `SharedPreferences` JSON storage (capped at `200` serialized scholarships via `Scholarship.toJson`/`fromJson`).
   - On startup or offline `fetchScholarshipsPage` failures (`cursor == null`), cached scholarships are served immediately (`fromCache: true`) while updating `NetworkStatusMonitor.shared` (`packages/core/lib/network/network_status_monitor.dart`).
2. **UI Offline Banner & Recovery Action:**
   - `ScholarshipDiscoveryView` listens to `NetworkStatusMonitor.shared` and renders an inline warning banner (`Offline mode: showing cached scholarships where available.`) with a `Retry` trigger when offline.

---

## 3. Flutter UI, Navigation & Startup Optimizations

1. **Lazy Tab Preservation (`ScholarBirdLazyIndexedStack`):**
   - Added `ScholarBirdLazyIndexedStack` in `packages/design_system/lib/widgets/scholarbird_widgets.dart` and integrated it into `MobileShellScreen`, `WebShellScreen`, and `DesktopShellScreen`. Unvisited tabs incur zero initial build/subscription cost, and visited tabs retain state & active streams across switches.
2. **Search Debouncing & Grid Repaint Isolation:**
   - `ScholarshipDiscoveryView` debounces search queries (`250ms` `Timer`) with cleanup in `dispose()`, avoiding per-keystroke full-list re-filtering, and isolates scholarship cards inside `RepaintBoundary`.
3. **Raster Memory Bounding & Concurrent Bootstrapping:**
   - `ScholarBirdLogo` sets `cacheWidth` and `cacheHeight` (`size * 2`) with `FilterQuality.medium`.
   - `MobileBootstrap`, `WebBootstrap`, and `DesktopBootstrap` initialize Firebase and Supabase concurrently (`Future.wait`) with a `6s` timeout guard on Supabase.
   - `apps/web/web/index.html` adds `<link rel="preconnect">` hints for `firestore.googleapis.com` and `identitytoolkit.googleapis.com`.
4. **Admin Revenue Subscription Flattening:**
   - Refactored `_AdminRevenueTab` (`packages/presentation/lib/admin/admin_console_view.dart`) from 4 nested `StreamBuilder` layers into a single `StatefulWidget` with independent, disposed `StreamSubscription`s.

---

## 4. AI Performance & Telemetry

1. **Client & Server Timeouts + Transient Retries:**
   - `RetryHelper.runWithTimeout` & `RetryHelper.isTransientError` (`packages/core/lib/network/retry_helper.dart`) wrap Gemini proxy calls in `CloudAiRepository` (`30s` client timeout, bounded 2-attempt retry on transient errors).
   - Server `aiGenerate` and `validateSslcommerzPayment` (`backend/firebase/functions/index.js`) enforce `AbortSignal.timeout(25000)` and `AbortSignal.timeout(15000)` respectively.
2. **Prompt Size Capping & Usage Telemetry:**
   - `AiAdvisorView` fetches at most `60` profile-aligned scholarships via `fetchPage(limit: 60)` instead of `watchScholarships().first`, and `CloudAiRepository.recommendScholarships` enforces `.take(60)` as a hard prompt ceiling.
   - `aiGenerate` returns `latencyMs` and records non-blocking usage counters in `users/{uid}/aiHub/usageStats` (`totalRequests`, `successfulRequests`, `failedRequests`, `lastLatencyMs`, `lastModel`, `lastUsedAt`, `modelsUsed`), mirrored client-side via `CloudAiRepository.usageMetrics`.
