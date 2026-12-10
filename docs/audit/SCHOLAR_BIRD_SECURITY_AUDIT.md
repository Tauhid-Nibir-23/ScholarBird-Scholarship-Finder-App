# ScholarBird Security & Business Logic Audit

> Audit Date: 2026-12-10  
> Scope: Firestore & Storage Security Rules, Supabase Policies, Firebase Auth & RBAC, Subscriptions & Payments, AI Proxy Worker, Secret Hygiene, and Spark-Plan Compliance.

---

## 1. Authentication & Role Boundaries

- **Canonical Role Storage**: `users/{uid}.role` (`'user'`, `'moderator'`, `'admin'`).
- **Signup Self-Escalation Protection (VERIFIED SECURE)**:
  - `backend/firebase/firestore.rules:48-50, 197-214`: `isSelfAssignableRole(role)` allows `'user'` only. Creating a user document cannot set `isAdmin`, `isModerator`, `suspended`, `isBanned`, `premium`, `subscriptionStatus != 'free'`, payment metadata, or `freeApplicationsLeft > 3`.
  - `SignUpView` (`packages/presentation/lib/auth/auth_views.dart`) creates `'user'` only via `FirebaseAuthRepository.signUpStudent`.
- **User Profile Update Guard (VERIFIED SECURE)**:
  - `firestore.rules:220-238`: Active non-suspended/non-banned owners can update profile fields, explicitly blocking role, suspension/ban, audit timestamps, premium/subscription, payment IDs, and `freeApplicationsLeft`.
- **Gate & Fail-Closed UI Checks (VERIFIED SECURE)**:
  - `RoleAuthGate` (`packages/presentation/lib/auth/auth_views.dart:645-715`) resolves `UserProfile` per UID and fails closed with retry/sign-out UI on read errors; `ModeratorWorkspaceView` (`packages/presentation/lib/moderator/moderator_workspace_view.dart`) independently verifies `authUser != null` and `profile.role == UserRole.moderator && !profile.suspended && !profile.isBanned`.

---

## 2. Security & Business Logic Findings

### [P0 / CRITICAL] SEC-001 — Client-Tamperable Pricing & 15%/85% Commission in `mentor_bookings`
- **Files**: `backend/firebase/firestore.rules:394-410`, `packages/data/lib/repositories/firebase_community_mentor_knowledge_repository.dart:276-299`, `backend/firebase/functions/index.js:1530-1572`
- **Issue**:
  - `firestore.rules:394-410` permits **any signed-in student** to create a `mentor_bookings` document directly with client-supplied `price >= 0`, `commissionRate` (`0..1`), `platformFee >= 0`, and `mentorPayout >= 0` **without cross-checking `mentor_packages/{packageId}`**.
  - A malicious client can write `packageId: "tampered_missing_id"`, `price: 0.01` (or `commissionRate: 0`, `platformFee: 0`), and `functions/index.js:1541-1558` (`resolvePurchaseOrderTx`) **falls back to `booking.price` when `pkgSnap` does not exist**!
- **Impact**: Revenue integrity & 15% commission bypass (`P0`).
- **Fix**: Either restrict `mentor_bookings` creation strictly to server/Worker endpoints that look up authoritative `mentor_packages/{packageId}` pricing, OR require `packageId` to exist in `firestore.rules` with `get(/databases/.../mentor_packages/$(request.resource.data.packageId)).data.price == request.resource.data.price` and enforce `commissionRate == 0.15` in rules.

### [P0 / HIGH] SEC-002 — Supabase Private Storage & Payments Depend on Blaze-Only Firebase Cloud Functions
- **Files**: `packages/data/lib/services/private_document_storage_service.dart`, `packages/data/lib/repositories/firebase_monetization_repository.dart`, `packages/data/lib/repositories/firebase_subscription_repository.dart`, `backend/supabase/storage_policies.sql`
- **Issue**: Under the infrastructure constraint keeping Firebase on the **Spark plan** (no Blaze / Cloud Functions), 16+ production flows across Private Documents (`createDocumentUploadUrl`, `getDocumentSignedDownloadUrl`, etc.), Subscriptions (`grantPremiumDemo`, `cancelSubscription`), Payments (`createPaymentSession`, `sslcommerzIpn`, `verifySslCommerzPayment`), Applications (`startScholarshipTracking`, `verifyApplication`), RBAC (`setUserRole`, `suspendUser`, `reinstateUser`), and Moderation (`moderationApplyAction`) cannot deploy or execute on Firebase.
- **Note on Existing Rules**: Supabase `storage_policies.sql:66-126` cleanly revokes direct `anon`/`authenticated` access to the private `documents` bucket; `backend/firebase/storage.rules` cleanly denies all Firebase Storage paths. Do **not** weaken `storage_policies.sql`; instead, migrate server-signed URL minting & payment webhooks to Cloudflare Workers / external server.

### [P0 / HIGH] SEC-003 — Git Commit History Contains Deleted Admin SDK Credential Metadata
- **Files / Verification**: Executed `python3 scripts/secret_scan.py --include-history --fail-on-worktree`
- **Observed Output**:
  `[CRITICAL][git_history][ADMIN_SDK_JSON] 69831a3b85e3:scholarbird-6b7f3-firebase-adminsdk-fbsvc-0a5297df90.json - Credential path present in commit history (69831a3b85e3967d627d06ac6adfa345b36c2481|2026-08-08 16:44:18 +0600|Cleanup Session).`
- **Impact**: Tracked worktree and build bundles are clean (exit code 0 on `--fail-on-worktree`), **however** Git commit history still retains a deleted Firebase Admin SDK private key file (`P0` if the key has not been revoked/rotated and repo history was ever pushed/cloned).
- **Recommended Action**: Verify the key ID in Google Cloud IAM (`scholarbird-6b7f3`) is revoked/deleted, and rewrite history (`git filter-repo`) + force-rotate if the repository was shared. CI (`secret-scan`) should enforce `--fail-on-history` once cleaned.

### [P1 / MEDIUM-HIGH] SEC-004 — Free 50-Scholarship Cap Not Enforced Server-Side
- **Files**: `backend/firebase/firestore.rules:60-64`, `packages/domain/lib/services/entitlement_policy.dart:29-40`, `packages/data/lib/repositories/firebase_scholarship_and_application_repository.dart:76-87`
- **Issue**: `firestore.rules:60-64` grants read access to all non-hidden scholarships to any `signedIn()` user (`limit(200)` in client query). The 50-scholarship cap is enforced strictly in UI (`EntitlementPolicy.visibleScholarships`). Any user inspecting network/REST responses or Firestore SDK receives up to 200+ scholarships.
- **Mitigation Options (Spark-safe)**: Serve the capped free tier via a Worker endpoint or mark `tier: 'free'` (first 50) vs `tier: 'pro'` on `/scholarships/{id}` enforced in `firestore.rules` (using user `subscriptionStatus == 'premium' && subscriptionExpiry > request.time`).

### [P1 / MEDIUM-HIGH] SEC-005 — Community Read & Comment Not Enforced as Pro-Only; Expired Pro Can Post
- **Files**: `backend/firebase/firestore.rules:580, 591, 628-640`, `packages/presentation/lib/community/community_views.dart:26-39`
- **Issue**:
  1. `firestore.rules:580` (`community_posts` `allow read: if signedIn();`) and `lines 628-640` (`comments` `allow read, create: if signedIn()...`) permit **Free users** to read every post (including `pending`/`rejected`/hidden posts!) and post comments.
  2. `CommunityFeedView` (`community_views.dart`) allows any signed-in Free user to view the entire feed and **comment** (only gating "New Post").
  3. `firestore.rules:591` checks `get(...users/$(uid)).data.subscriptionStatus == 'premium'` **without checking `subscriptionExpiry > request.time`** (unlike Cloudflare Worker `src/index.js:491`), so expired Pro users whose status wasn't reset can still create posts.
  4. `firestore.rules:604-607` permits any signed-in user to increment `comments` counter by 1 on any post without creating a comment.

### [P1 / MEDIUM] SEC-006 — Moderators Can Read Full `/users/{userId}` PII Directly in Firestore
- **Files**: `backend/firebase/firestore.rules:190-194, 275`
- **Issue**: `allow read: if ownsUser(userId) || isAdmin() || isModerator();` grants any Moderator account read/list access to **all** `/users/{userId}` documents (containing student/admin emails, phone numbers, dates of birth, `lastPaymentId`, `lastTransactionId`, payment status). Although the restored Web Moderator UI avoids calling `watchAllUsers()`, Firestore Rules still permit unrestricted reads.
- **Note**: Mutations remain safely blocked (`update`/`delete` require `isAdmin()`, and `WebModeratorProfileTab` shows only the moderator's own profile). Consider splitting public/moderation-safe user summary fields from private PII/billing fields.

### [P1 / MEDIUM] SEC-007 — Unauthenticated `contact_messages` Spam Vector
- **Files**: `backend/firebase/firestore.rules:562-565`
- **Issue**: `allow create: if request.resource.data.keys().size() <= 15 && ...` has **no `signedIn()` check (`request.auth != null`)**, permitting unauthenticated anonymous writes directly to Firestore (`contact_messages`).

### [P2 / LOW-MEDIUM] SEC-008 — Production Config Ships Empty `GEMINI_PROXY_URL` + Debug Cloud Function Fallback Exists
- **Files**: `config/env/production.json:6`, `.github/workflows/release.yml:72-76, 120-125, 153-155`, `packages/data/lib/repositories/cloud_ai_repository.dart:304-308, 374-378`
- **Verification**: Release builds **fail closed** (good — never embed `GEMINI_API_KEY` or fall back to client key in release!), **HOWEVER** because `config/env/production.json` sets `"GEMINI_PROXY_URL": ""` and `release.yml` omits `--dart-define=GEMINI_PROXY_URL=...`, deployed production releases fail all AI requests cleanly until configured.
- **Cloudflare Worker Assessment (`backend/cloudflare/gemini-proxy-worker/src/index.js`)**: Verified strong! Holds `GEMINI_API_KEY` strictly server-side, verifies RS256 Firebase ID tokens using Google's cached X.509 certs (`Cache-Control`/`Age` aware), validates Pro/Staff status via Firestore REST (`subscriptionExpiry > nowMs`), enforces model allowlist (`gemini-3.8-flash`, `gemini-3.8-flash-lite`), 64 KB text / 4 MB image payload caps, CORS allowlist (allowing native clients without `Origin`), and SSE streaming timeouts (`AbortController`). Known inherent limit: per-isolate rate limiting (`20/min/user`, `40/min/IP`) is non-global across Cloudflare edge PoPs.

---

## 3. Public Keys vs Private Secrets Check

- `packages/core/lib/config/app_config.dart:103-158`: Contains Firebase Web API key & Supabase `anon` key. Both are standard public client identifiers designed to ship in client bundles (protected by Firebase Security Rules and Supabase RLS policies — verified `.env` is **not** bundled in any `pubspec.yaml`).
- `scripts/secret_scan.py`: Verified active worktree contains **0** private credentials or leaked keys (`--fail-on-worktree` exited `0`).
