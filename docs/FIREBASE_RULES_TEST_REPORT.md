# ScholarBird — Firebase Security Rules Test Report

**Project ID:** `scholarbird-6b7f3`  
**Rules File:** [backend/firebase/firestore.rules](file:///d:/ScholarBird-Scholarship-Finder-App-main/ScholarBird-Scholarship-Finder-App-main/backend/firebase/firestore.rules)  
**Emulator Test Suite:** [backend/firebase/firestore.rules.test.js](file:///d:/ScholarBird-Scholarship-Finder-App-main/ScholarBird-Scholarship-Finder-App-main/backend/firebase/firestore.rules.test.js)  
**Test Package Manifest:** [backend/firebase/package.json](file:///d:/ScholarBird-Scholarship-Finder-App-main/ScholarBird-Scholarship-Finder-App-main/backend/firebase/package.json) (`@firebase/rules-unit-testing@^6.0.0`, `firebase@^13.4.0`)  
**Storage Rules File:** [backend/firebase/storage.rules](file:///d:/ScholarBird-Scholarship-Finder-App-main/ScholarBird-Scholarship-Finder-App-main/backend/firebase/storage.rules) (default deny-all baseline)

---

## 1. Execution Status Summary (`EMULATOR VERIFIED`)

| Suite / Check | Category | Executed Environment | Result |
| --- | --- | --- | --- |
| Live Firestore Rules Emulator Suite (`firestore.rules.test.js`) | **Emulator Test** | Local Firestore Emulator `cloud-firestore-emulator-v1.22.0.jar` (`127.0.0.1:8080`, Java `21.0.10`, Node `v26.3.0`) | **8 / 8 PASSED** (`0` failed, `0` skipped, exit `0`) |
| Cloud Functions Security Suite (`security.test.js`) | **Mocked Unit Test** | Node `node:test` in-memory Firestore & Auth mock (`index.js`) | **14 / 14 PASSED** (`0` failed, `0` skipped, exit `0`) |
| Static Rules & Index Contract Tests (`backend_security_audit_test.dart`, `admin_applications_rules_test.dart`) | **Flutter Test Suite** | `flutter test --no-pub` | **166 / 166 PASSED** |
| Python Scraper & Config Tests (`backend/tests`) | **Python Test Suite** | `python -m pytest backend/tests -q` | **115 PASSED** |
| Production Deployment (`firebase deploy` to `scholarbird-6b7f3`) | **Production Rollout** | N/A | **NOT PERFORMED** (intentionally withheld per safety constraints) |

---

## 2. Emulator Environment Setup Used

- Isolated test dependencies installed inside `backend/firebase/` via [backend/firebase/package.json](file:///d:/ScholarBird-Scholarship-Finder-App-main/ScholarBird-Scholarship-Finder-App-main/backend/firebase/package.json) (`npm --prefix backend/firebase install`) so `backend/firebase/functions/package.json` (`engines.node: "20"`) and `package-lock.json` remain untouched.
- Scoped Java `21.0.10` (`C:\Program Files\Android\Android Studio\jbr`) exclusively to the emulator shell session without altering global Windows system Java configuration (system default PATH remains Temurin OpenJDK `1.8.0_492`).
- Downloaded and cached `cloud-firestore-emulator-v1.22.0.jar` locally via Firebase CLI (`15.25.0`), running against isolated local emulator (`127.0.0.1:8080`, never production Firestore).

### Exact Command Executed
```powershell
$env:JAVA_HOME = "C:\Program Files\Android\Android Studio\jbr"
$env:PATH = "$env:JAVA_HOME\bin;$env:PATH"
firebase emulators:exec --project scholarbird-6b7f3 --only firestore "node --test backend/firebase/firestore.rules.test.js"
```

---

## 3. Verified Live Rules Emulator Test Cases (`8 / 8` Passed)

| # | Test Case Name | Allowed Operations Verified | Denied Operations Verified (`7 PERMISSION_DENIED`) | Status |
| --- | --- | --- | --- | --- |
| 1 | `denies unauthenticated access across collections` | — | Unauthenticated reads on `scholarships/*`, `users/*`, `applications/*` | **PASS** |
| 2 | `prevents privilege, premium, ban, and quota escalation on users` | Owner reads own profile & updates `displayName`; new signup creates `role: 'user'`, `subscriptionStatus: 'free'`, `freeApplicationsLeft: 3` | Self-escalation (`role: 'admin'`, `isModerator: true`), client Pro tamper (`subscriptionStatus: 'premium'`, `premium: true`), quota tamper (`freeApplicationsLeft: 99`), `isBanned`/`suspended`/`lastPaymentId` edits, creating another user's doc, suspended student updating `suspended` or `displayName` | **PASS** |
| 3 | `blocks cross-user private reads and client payment writes` | Owner reads `users/{uid}/payments/*` & creates own document without verification fields | Cross-user reads of `users/*`, `documents/*`, `payments/*`, `applications/*`; cross-user document creation; client creation/update of `payments/*`; student self-verification (`verificationStatus: 'verified'`) | **PASS** |
| 4 | `enforces moderator boundaries and suspends inactive moderators immediately` | Active moderator reads `users/*` & updates allowlisted scholarship moderation fields (`isFlagged`, `moderationNote`) | Moderator changing user `role` or scholarship `adminVerified`; suspended moderator reading `users/*` or moderating `scholarships/*` | **PASS** |
| 5 | `allows admin governance while blocking client writes to server-only collections` | Admin changes user `role`, queries `collectionGroup('payments')`, deletes scholarship | Admin or student writing directly to server-only `activity_logs/*`; student deleting scholarship | **PASS** |
| 6 | `gates community posts for Pro users and isolates channel membership queries` | Pro student creates pending `community_posts/*` & valid `student` comment; owner queries `collectionGroup('members').where('uid', '==', auth.uid)` | Free student creating `community_posts/*`; student spoofing comment `authorRole: 'admin'`; cross-user `collectionGroup('members')` read of another user's `uid` | **PASS** |
| 7 | `protects monetization bookings and assistance request state transitions` | Student cancels own `pending_payment` assistance request; student creates `pending_payment` mentor booking with valid commission fields | Client creating `assistance_requests/*` directly or marking `status: 'paid'`; creating pre-`confirmed` mentor booking | **PASS** |
| 8 | `enforces student application ownership while locking reviewer/decision fields` | Owner creates `IN_PROGRESS` application & updates `status: 'SUBMITTED'` + `notes` | Owner setting `status: 'accepted'` or writing `reviewerNotes`; cross-user application overwrite | **PASS** |
