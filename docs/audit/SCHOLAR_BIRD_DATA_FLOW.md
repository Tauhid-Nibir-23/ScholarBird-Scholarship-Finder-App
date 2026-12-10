# ScholarBird Data Flow & Collections Audit

> Audit Date: 2026-12-10  
> Focus: End-to-end execution trace (UI → Domain/State → Repository → Backend/Firestore/External API → Response → UI), Firestore collection contracts, and Spark Plan vs Blaze Cloud Functions impacts.

---

## 1. Critical Architectural Constraint: Firebase Spark Plan vs Blaze Functions

`ScholarBirdDependenciesFactory.create()` (`packages/data/lib/scholarbird_dependencies_factory.dart:34-79`) wires `CrossPlatformFunctionsGateway` into **6 repositories/services** with **18 client callable sites** calling **Firebase Cloud Functions** (`backend/firebase/functions/index.js`). Because Firebase Cloud Functions v2 require the **Blaze** billing plan, staying strictly on the **Spark plan** breaks every flow that relies exclusively on `.httpsCallable(...)` unless migrated to Cloudflare Workers or direct Firestore + hardened Security Rules.

---

## 2. End-to-End Critical Workflows

### Workflow 1: Registration → Login → Profile Creation → Dashboard
1. **Signup (`SignUpView._submit`)**: Calls `authRepository.signUpStudent(name, email, password, department, degree)` then `sendEmailVerification()`.
   - *Android/iOS/Web/macOS/Windows*: `FirebaseAuthRepository.signUpStudent` creates Auth user, writes `users/{uid}` (`role: 'user'`, `subscriptionStatus: 'free'`, `freeApplicationsLeft: 3`), updates display name (`firebase_auth_and_user_repository.dart:85-107`). Validated by `firestore.rules:197-213`.
   - **Breakage (Linux Desktop)**: `firebase_auth_and_user_repository.dart:82-84` returns immediately from `_linuxAdapter.signUp(...)` **without writing `users/{uid}`** in Firestore!
2. **Auth Gate (`RoleAuthGate`)**: Listens to `watchAuthState()`, caches per-UID `Future<UserProfile?>` in `StatefulWidget`, fails closed with visible error/retry UI if profile load errors (`auth_views.dart:671-693`), checks `suspended` / `isBanned`, and switches on `profile?.role ?? UserRole.student` to mount `AdminConsoleView`, `ModeratorWorkspaceView`, or student shell.
3. **Profile Editing**: Web routes `StudentProfileView.extraActions` → `WebEditProfileView` → `updateProfile` / `uploadProfilePhoto` (Supabase `profile-images`). **Mobile & Desktop** have **no Edit Profile route or action**, trapping users with incomplete profiles (`profile.hasEnoughInformation == false`).

### Workflow 2: Scholarship Discovery → Details → Application → Status Updates
1. **Discovery**: `ScholarshipDiscoveryView` subscribes to `ScholarshipRepository.watchScholarships()` (shared broadcast stream `_SharedScholarshipStream`, Firestore `.where('isHidden', isEqualTo: false).limit(200)`, backed by `ScholarshipLocalCache` 5-min TTL in `SharedPreferences`).
   - Free limit: `EntitlementPolicy.visibleScholarships` slices `.take(50)` **on the client only**; full 200 records are downloaded and readable under `firestore.rules:60-64`.
   - Truncation: Catalogues > 200 items (screenshots show 236) omit docs beyond index 200 in live mode.
2. **Track Application**: `ScholarshipDetailView._startTracking()` calls `ApplicationRepository.startTracking(scholarshipId)` → `CrossPlatformFunctionsGateway.call('startScholarshipTracking', ...)`!
   - **Breakage (Spark)**: Cloud Function unavailable.
   - **Contradiction**: `startScholarshipTracking` (`functions/index.js:87-97`) requires `subscriptionStatus == 'premium'` AND uploaded `cv`, `sop`, `transcript`, contradicting `freeApplicationsLeft: 3` created at signup!
3. **Checklist & Status**: `ApplicationDetailView` calls `updateChecklist` / `updateStatus` writing a Firestore `WriteBatch` to both `/users/{uid}/applications/{id}` and `/applications/{id}` (`firebase_scholarship_and_application_repository.dart:424-470`).
   - **Breakage (Linux)**: Uses `FirebaseFirestore.instance` directly (no REST fallback).

### Workflow 3: Free User → Pro Subscription → Entitlement Update → Pro Feature Access
1. **Upgrade Trigger**: `PremiumGuard` or `StudentProfileView` pushes `SubscriptionUpgradeView`.
2. **Demo Path**: `_activate()` checks `config.enableDemoFeatures` (`true` in dev/test, `false` in production) and calls `grantPremiumDemo` Cloud Function → writes `users/{uid}.subscriptionStatus = 'premium'`, `subscriptionPlan`, `subscriptionExpiry`, `users/{uid}/payments/{txId}`.
3. **Paid Path (SSLCommerz)**: `_payWithSslCommerz()` calls `createPaymentSession` → SSLCommerz Gateway → `sslcommerzIpn` / `verifySslCommerzPayment` → `applyVerifiedSettlementTx` updates `users/{uid}` atomically.
4. **Live Reflection**: `SubscriptionController` listens to `users/{uid}` snapshot stream (`watchSubscription(uid)`) and updates `SubscriptionScope`.
5. **Breakage (Spark)**: Zero client or Cloudflare Worker path exists for payments/upgrades; all Pro activation flows live exclusively in Firebase Cloud Functions! *(Admins can still manually toggle Pro in Firestore via `WebUsersManagementTab`, though non-payment grant lacks payment receipt).*

### Workflow 4: Mentor Discovery → Booking → Payment → Commission / Accounting
1. **Discovery**: `MentorMarketplaceView` watches `mentors_marketplace` (`limit(100)`); `MentorDetailView` fetches `mentor_packages` & `mentor_reviews`. **Breaks on Linux Desktop** (no REST fallback).
2. **Booking Creation**: `MentorDetailView._bookPackage` computes 15% fee / 85% payout locally via `MentorCommissionCalculator.calculate(grossAmount: p.price)` and writes `mentor_bookings` directly via `FirebaseMentorRepository.createBooking()`.
   - **Security Hole**: `firestore.rules:394-410` lets clients write arbitrary `price`, `commissionRate` (0..1), `platformFee`, `mentorPayout`!
3. **Payment Checkout**: Calls `runSslCommerzCheckoutFlow(expectedAmountBdt: p.price)` → `createPaymentSession`.
   - **Currency Bug**: If `MentorPackage.currency` is `'USD'`, UI passes `p.price` into `expectedAmountBdt`, while server `resolvePurchaseOrderTx` looks up `pkgSnap` (or falls back to client `booking.price` if package doc missing/unreferenced) and `RevenueAnalyticsCalculator.compute()` (`monetization.dart:335`) sums USD and BDT fees 1:1 into BDT totals!
   - **Breakage (Spark)**: Checkout & confirmation (`confirmMentorBookingPayment`) require Blaze Cloud Functions.

### Workflow 5: Admin Scholarship Creation → Publishing → User Discovery
1. **Creation/Editing**: Admin uses `WebScholarshipsManagementTab` + `WebScholarshipEditorDialog` (or mobile `_ScholarshipFormDialog`). Supports manual entry, Supabase banner upload (`scholarship-banners` bucket), AI Camera Scan & Notice Text Auto-Fill (`CloudAiRepository.generateFromImage` / `generateRaw` + `ScholarshipFlyerParser`).
2. **Persistence**: Writes directly to `scholarships` via Firestore SDK with `'isHidden': false` (or `true` when hidden). Validated by `firestore.rules:68-119`.
3. **Discovery**: Students immediately see published entries via `watchScholarships()`. *(Note: if catalogue > 200 items, newest/extra docs may be hidden past `limit(200)` because query does not specify `orderBy('createdAt', descending: true)`).*

### Workflow 6: Moderator Review → Permitted Moderation Action → Audit / History
1. **Access**: `RoleAuthGate` checks `users/{uid}.role == 'moderator'`, verifies `suspended != true && isBanned != true`, opens `ModeratorWorkspaceView` (6 tabs on Web, 2 tabs on Mobile/Desktop).
2. **Permitted Direct Firestore Actions**:
   - Scholarships (`create` with required fields, `update` allowlisted content/moderation fields — `firestore.rules:68-119`). **Works on Spark.**
   - Community (`update` post `status`, `rejectionReason`, `isHidden`; `update` channels — `firestore.rules:596-599`). **Works on Spark.**
3. **Cloud-Function-Gated Actions (Broken on Spark)**:
   - Application reviews (`WebApplicationsManagementTab(isModeratorMode: true)` → `submitModeratorReview` → `verifyApplication` CF). **Fails on Spark**, because `firestore.rules:139-151` denies direct moderator updates on `/applications/{id}`!
   - Content reports (`ModerationRepository.applyReportAction` → `moderationApplyAction` CF). **Fails on Spark**, because `firestore.rules:522` sets `allow update, delete: if false;` on `content_reports`!
   - `activity_logs` are Cloud-Function-only (`allow write: if false;`), so no audit logs record direct moderation edits.

### Workflow 7: Scraper → Parsing → Validation → Database → Scholarship Catalogue
1. **Execution**: `ScraperOrchestrator.run()` discovers `CheveningScraper` (`chevening.org` sitemap) & `DaadScraper` (`daad.de` `TAFFY([...])` JSON bundles) via `ScraperRegistry.discover()`.
2. **Pipeline**: `scrape()` → `Scholarship` / `normalize_scholarship()` (cleaning, country/degree/funding/deadline normalization) → `validate_scholarship()` → `DuplicateDetector` (`official_id`, `apply_url`, SHA-256 content hash, and 90%-threshold `rapidfuzz` fuzzy check capped at 5,000 candidates) → `FirestoreUploader.upsert_many()` (400-doc batches, populates `search_tokens`, `ranking_score`, `filter_index`, lifecycle fields, and `"isHidden": False`).
3. **Health / Gap**: Client discovery ignores Python's `search_tokens` / `recommendation` engine / `ranking_score`. Python pipeline works locally via Admin SDK **if** missing pip packages (`rapidfuzz`, `beautifulsoup4`, `httpx`, `python-dateutil`, `firebase-admin`) are installed; currently **broken out-of-the-box** from `backend/requirements.txt`.

### Workflow 8: AI Request → Authentication → Proxy → Gemini → Response → History Persistence
1. **Trigger**: `AiAdvisorView` (Recommendations), `AiPromptWorkspaceView` (SOP / Profile Analysis), `AiAssistantChatView` (Chat), Web Bird Popup, or Admin/Moderator Flyer Scan.
2. **Client Resolution (`CloudAiRepository`)**:
   - Release mode requires `GEMINI_PROXY_URL` (HTTPS). **Currently empty in `config/env/production.json` and omitted in `release.yml`, causing fail-closed `AppException` in all release builds!**
   - Dev mode checks `GEMINI_PROXY_URL` → dev `GEMINI_API_KEY` → debug `aiGenerate` Cloud Function.
3. **Proxy (`backend/cloudflare/gemini-proxy-worker/src/index.js`)**:
   - Validates CORS (`isOriginAllowed`: allows empty `Origin` for native Mobile/Desktop + configured web origins; blocks unknown browser origins).
   - Verifies Firebase ID token RS256 signature against Google X.509 certs (`Cache-Control`/`Age` cached).
   - Verifies Pro / Staff entitlement via Firestore REST `users/{uid}` using caller's ID token (`suspended`/`isBanned` fail-closed, `subscriptionStatus == 'premium'`, `subscriptionExpiry > now`, or `admin`/`moderator`).
   - Enforces per-isolate rate limits (20/min/user, 40/min/IP) and payload limits (64 KB text, 4 MB multimodal flyer image).
   - Calls Gemini API (`gemini-3.8-flash`, fallback `gemini-3.8-flash-lite` on 404/compatibility errors only) with server secret `GEMINI_API_KEY`; streams SSE or returns JSON.
4. **History Persistence**:
   - **AI Chat**: Stored locally per UID in `SharedPreferences` (`LocalChatHistoryStore`, capped at 200 messages). Lost across devices/browsers.
   - **SOP & Profile Analysis**: **Not persisted anywhere** in the 3-platform app (neither local nor `users/{uid}/aiHub/{hubDoc}/items`), despite Firestore rules supporting `aiHub/{hubDoc}/items/{itemId}`.

---

## 3. Firestore Collections & Subcollections Relationship Map

| Collection Path | Primary Reader(s) | Primary Writer(s) | Key Indexes Needed |
|---|---|---|---|
| `/scholarships/{id}` | All signed-in (UI 50 cap for free), Scrapers | Admins, Moderators (restricted keys), Python `FirestoreUploader` | `isHidden` ASC + `updatedAt` DESC |
| `/users/{uid}` | Owner, Admin, **Moderator** *(over-broad!)* | Owner (profile fields), Admin (all), Cloud Functions (`subscription*`, `role`) | None |
| `/users/{uid}/applications/{id}` | Owner, Admin (via `collectionGroup`) | Owner (batch `IN_PROGRESS`/`SUBMITTED`), Admin, Cloud Functions | — |
| `/applications/{id}` | Owner, Admin, Moderator | Owner (batch), Admin, `startScholarshipTracking` / `verifyApplication` CFs | `escalatedToAdmin` + `lastUpdated` DESC |
| `/users/{uid}/documents/{slotId}` | Owner, Admin, Moderator | `finalizeDocumentUpload` CF (rules allow owner create/update minus verification keys) | — |
| `/users/{uid}/savedScholarships/{schId}` | Owner | Owner (`toggleSaved`) | — |
| `/users/{uid}/payments/{txId}` | Owner, Admin (`collectionGroup`) | **Cloud Functions only** (`allow write: if false`) | — |
| `/payment_transactions/{tranId}` | Owner, Admin | **Cloud Functions only** | — |
| `/users/{uid}/aiHub/{rateDoc}` | Owner, Admin | **Cloud Functions only** (`paymentRateLimit`, `aiRateLimit`, etc.) | — |
| `/users/{uid}/aiHub/{hubDoc}/items/{id}` | Owner, Admin | Owner, Admin *(currently unused by 3-platform UI)* | — |
| `/users/{uid}/notificationReads/{notifId}` | Owner | Owner (`markAsRead`) | — |
| `/users/{uid}/notifications/{id}` | Owner | Cloud Functions (`verifyApplication`) | — |
| `/users/{uid}/academicReferences/{id}` | Owner (`AiAssistantChatView`) | Owner *(no active 3-platform CRUD UI)* | — |
| `/community_posts/{id}` & `/comments/{id}` | All signed-in *(contradicts Pro rule)* | Staff + active-status Pro (`create`); Moderator (`status`/`isHidden`) | `isHidden`/`channelId` + `createdAt` DESC |
| `/community_channels/{id}` & `/members/{uid}` | Signed-in | Admin / Moderator | `isHidden` + `createdAt` DESC |
| `/mentors_marketplace/{id}` & `/mentor_packages/{id}` | Signed-in | Admin (CRUD), Moderator (hide/flag) | `isHidden` + `updatedAt` DESC |
| `/mentor_bookings/{id}` | Student, Mentor, Admin, Moderator | **Client create** *(price/commission tamper hole!)* + CF confirm | — |
| `/mentor_reviews/{id}` | Signed-in | Student owner, Admin | — |
| `/assistance_requests/{id}` | Student owner, Admin, Moderator | Cloud Functions (`createAssistanceRequest`, status updates), Admin | — |
| `/reference_points/{id}` | Signed-in | Admin, Moderator (hide/flag) | — |
| `/reference_resources/{id}` | Signed-in (published) | Admin CRUD, Student (`downloadCount` +1) | `isPublished` + `updatedAt` DESC |
| `/journey_posts/{id}` | Signed-in (`is_published == true`), Admin | Admin | — |
| `/notifications/{id}` | All signed-in | Admin (`broadcastNotification`) | — |
| `/content_reports/{id}` | Reporter, Admin, Moderator | Signed-in (`create`); updates **Cloud Functions only** | `status` + `priority` + `createdAt` DESC |
| `/support_tickets/{id}` & `/contact_messages/{id}` | Ticket owner / Staff | Owner / **Unauthenticated `contact_messages`!** | `status` + `createdAt` DESC |
| `/activity_logs/{id}` | Admin, Moderator (`actorUid`) | **Cloud Functions only** (`allow write: if false`) | `actorUid` / `source` + `createdAt` DESC |
