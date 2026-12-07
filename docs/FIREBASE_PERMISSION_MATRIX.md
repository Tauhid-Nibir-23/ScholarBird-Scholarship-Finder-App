# ScholarBird — Firebase Permission Matrix

**Sources of Truth:** [firestore.rules](file:///d:/ScholarBird-Scholarship-Finder-App-main/ScholarBird-Scholarship-Finder-App-main/backend/firebase/firestore.rules), [storage.rules](file:///d:/ScholarBird-Scholarship-Finder-App-main/ScholarBird-Scholarship-Finder-App-main/backend/firebase/storage.rules), and [index.js](file:///d:/ScholarBird-Scholarship-Finder-App-main/ScholarBird-Scholarship-Finder-App-main/backend/firebase/functions/index.js)

**Role Gate Definitions:**
- **Admin (`isAdmin()`):** Signed in + `users/{uid}.role == 'admin'` + `suspended != true` + `isBanned != true`.
- **Moderator (`isModerator()`):** Signed in + `users/{uid}.role == 'moderator'` + `suspended != true` + `isBanned != true`.
- **Owner (`ownsUser(uid)`):** Signed in + `request.auth.uid == uid`.

---

## 1. Firestore Collection & Subcollection Matrix

| Path | Student / Owner | Other Signed-In Student | Moderator | Admin | Cloud Functions (Admin SDK) | Key Constraints |
| --- | --- | --- | --- | --- | --- | --- |
| `users/{uid}` | Read, Create, Update (non-privileged fields if not suspended/banned) | **Denied** | Read only | Full CRUD | Full RW | Signup locks `role == 'user'`, `premium == false`, `subscriptionStatus == 'free'`, `isBanned == false`, `freeApplicationsLeft <= 3`. Updates deny role, ban, suspension, subscription, quota keys. |
| `users/{uid}/applications/{appId}` | Read, Create (`IN_PROGRESS`), Update (`IN_PROGRESS`/`SUBMITTED` only, decision/audit locked) | **Denied** | Read (`collectionGroup` & direct) | Full CRUD | Full RW (`startScholarshipTracking`, `verifyApplication`) | Delete **admin-only**; `reviewedBy`/`adminNotes`/snapshots locked. |
| `users/{uid}/documents/{docId}` | Read, Create, Update, Delete (cannot touch verification fields) | **Denied** | Read | Full CRUD | Full RW (`verifyDocument`) | `verificationStatus`, `verifiedBy`, `verifiedAt`, `verificationNote` server/admin-only. |
| `users/{uid}/payments/{txId}` | Read only | **Denied** | **Denied** | Read only | Full RW (`grantPremiumDemo`, `verifySslCommerzPayment`) | Client `allow write: if false;`. |
| `users/{uid}/aiHub/{rateDoc}` | Read only | **Denied** | **Denied** | Read only | Full RW (`rateLimit`, `upgradeRateLimit`, `reportRateLimit`) | Client `allow write: if false;`. |
| `users/{uid}/aiHub/{hubDoc}/items/{itemId}` | Read, Write | **Denied** | **Denied** | Full CRUD | Full RW | Stores user SOP drafts, profile analyses, chat items. |
| `users/{uid}/{otherSub}/{docId}` | Read, Write (excludes `applications`, `documents`, `payments`, `aiHub`) | **Denied** | **Denied** | Full CRUD | Full RW | Saved scholarships, user notifications, personal references. |
| `applications/{appId}` | Read, Create (`IN_PROGRESS`), Update (`IN_PROGRESS`/`SUBMITTED` non-audit keys) | **Denied** | Read | Full CRUD | Full RW (`verifyApplication`, `moderatorApplyForApplicant`) | Delete **admin-only**; owner cannot modify decided records. |
| `scholarships/{id}` | Read (non-hidden), Increment `applicationCount` (+1) | Read (non-hidden), Increment `applicationCount` (+1) | Read all, Create, Update allowlisted content/moderation fields | Full CRUD | Full RW | Moderators cannot set `adminVerified`/`verifiedBy`/`verifiedAt` or delete. |
| `mentors_marketplace/{id}` | Read (non-hidden) | Read (non-hidden) | Read all, Update moderation flags | Full CRUD | Full RW (`applyContentSideEffects`) | Moderators cannot edit pricing or delete profiles. |
| `mentor_packages/{id}` | Read (non-hidden) | Read (non-hidden) | Read all, Update moderation flags | Full CRUD | Full RW | Same moderation allowlist as mentors. |
| `mentor_bookings/{id}` | Read, Create (`pending` paid or `freeCallStatus=='requested'`), Update (`status=='cancelled'` only) | **Denied** | Read | Full CRUD | Full RW | Student cannot tamper `price`, `commissionRate`, `platformFee`, `mentorPayout`, or set `completed`. |
| `mentor_reviews/{id}` | Read, Create (`1..5`), Update (`rating`/`review`/`date`), Delete | Read | Read | Full CRUD | Full RW | Rating validated `1..5`, review `<= 2000` chars. |
| `community_posts/{id}` | Read, Create (`pending`, Pro student), Update own `title`/`content`, Delete own | Read, `+1` `comments`, self-toggle `likes`/`likedBy` | Read, Create (`admin`/`moderator`), Update moderation flags | Full CRUD | Full RW | `likes` must equal `likedBy.size()` with single-UID membership delta. |
| `community_posts/{id}/comments/{cId}` | Read, Create (`authorRole == 'student'`), Update own `content`, Delete own | Read | Read, Create, Delete own | Full CRUD | Full RW | Non-staff cannot spoof `authorRole: 'admin'` or `'moderator'`; content `1..2000` chars. |
| `community_channels/{id}` | Read | Read | Read, Create, Update allowlisted fields | Full CRUD | Full RW | Non-staff cannot create or edit channels. |
| `community_channels/{id}/members/{uid}` | Read, Create, Update (immutable `uid`/`channelId`), Delete | **Denied** | Read, Delete | Read, Delete | Full RW | Membership scoped to own `uid`. |
| `reference_points/{id}` | Read | Read | Read, Update moderation flags | Full CRUD | Full RW | Faculty/university directory. |
| `reference_resources/{id}` | Read (published), Increment `downloadCount` (+1) | Read (published), Increment `downloadCount` (+1) | Read (published) | Full CRUD | Full RW | Drafts (`isPublished == false`) hidden from non-admins. |
| `journey_posts/{id}` | Read (`is_published == true`) | Read (`is_published == true`) | Read (`is_published == true`) | Full CRUD | Full RW | Story publishing restricted to admins. |
| `notifications/{id}` | Read | Read | Read | Full CRUD | Full RW | Broadcast announcements admin-owned. |
| `activity_logs/{id}` | **Denied** | **Denied** | Read own (`actorUid == uid`) | Read all | Append-only | Client `allow write: if false;`. |
| `content_reports/{id}` | Read own (`reporterId`), Create (`open`, `referredToAdmin == false`) | **Denied** | Read | Read | Full RW (`submitContentReport`, `moderation*`) | Client `allow update, delete: if false;`. |
| `support_tickets/{id}` | Read own, Create (`open`) | **Denied** | Read, Update allowlisted moderation fields | Full CRUD | Full RW | Moderators limited to status & notes. |
| `support_tickets/{id}/messages/{mId}` | Read own ticket, Create (`get(ticket).userId == uid`) | **Denied** | Read, Create | Full CRUD | Full RW | Cross-user ticket message injection blocked. |
| `contact_messages/{id}` | Create (`<= 15` keys, `status == 'open'` if set; public form) | Create | Read, Update allowlisted moderation fields | Full CRUD | Full RW | Public create allowed; moderator edits bounded. |

---

## 2. Cloud Functions Callable Access Control Matrix

| Function Name | Minimum Privilege Required | Key Input & Server Enforcements |
| --- | --- | --- |
| `startScholarshipTracking` | Authenticated + active Pro | `assertSafeDocId(scholarshipId)`, verifies live Pro status/expiry + required docs/profile, atomic dual write. |
| `updateScholarshipTracking` | Authenticated + Application Owner | `assertSafeDocId(applicationId)`, strict `['submitted', 'checklist']` action & 7 checklist key allowlist. |
| `submitContentReport` | Authenticated + Not Suspended/Banned | `REPORT_CONTENT_TYPES` + `REPORT_REASON_DEFAULT_PRIORITY` allowlists, `assertSafeDocId(contentId)`, `15/hour` rate limit. |
| `moderationApplyAction` | Live Moderator or Admin (`!suspended && !isBanned`) | Status/resolution/priority enums, `assertSafeDocId(reportId)`, atomic report update + activity log. |
| `moderationAssignReport` | Live Moderator or Admin | `assertSafeDocId(reportId, assigneeUid)`, verifies assignee holds moderator/admin role. |
| `moderationReferToAdmin` | Live Moderator or Admin | `assertSafeDocId(reportId)`, notes capped to `2000` chars. |
| `verifyApplication` | Live Moderator or Admin | `assertSafeDocId(applicationId)`, status enum check, dual atomic update + applicant notification. |
| `verifyDocument` | Live Moderator or Admin | `assertSafeDocId(userId, documentId)`, status enum `['pending', 'verified', 'rejected']`. |
| `moderatorApplyForApplicant` | Live Moderator or Admin | `assertSafeDocId(applicantUid, scholarshipId)`, creates canonical `SUBMITTED` application. |
| `adminListApplications` | Live Admin (`role == 'admin' && !suspended && !isBanned`) | Admin-SDK merge & legacy backfill of `/applications` + `/users/*/applications`. |
| `setUserRole` | Live Admin | Accepts `targetRole` / `role`, blocks admin self-demotion, syncs custom claims + revokes refresh tokens on demotion. |
| `suspendUser` / `reinstateUser` | Live Admin | `assertSafeDocId(userId)`, blocks self-suspension, syncs claims + revokes tokens on suspend. |
| `bootstrapAdminRole` | Authenticated + `email_verified == true` + `ADMIN_EMAILS` | Rejects unverified emails, moderators, and suspended/banned accounts; syncs claims. |
| `grantPremiumDemo` | Authenticated + Not Suspended/Banned | Obeys `ALLOW_DEMO_UPGRADES=false` kill-switch, server-side `priceBdt`, atomic user+payment tx, `10/hour` rate limit. |
| `verifySslCommerzPayment` | Authenticated + Not Suspended/Banned | Server-to-server SSLCommerz `val_id` validation (`SSLCOMMERZ_STORE_ID`/`PASSWORD`), atomic user+payment tx, replay protection. |
| `cancelSubscription` | Authenticated + Not Banned | Checks user existence inside `runTransaction`, clears Pro fields server-side, logs cancellation. |
| `aiGenerate` | Authenticated + Not Suspended/Banned (+ Pro or Staff for `'generate'`) | Header `x-goog-api-key` auth, `32,000`-char prompt cap, `responseMimeType` allowlist, `20/min` sliding window, sanitized errors. |

---

## 3. Storage Policy Matrix

| Storage System | Bucket / Scope | Current State | Target Hardened Policy ([storage.rules](file:///d:/ScholarBird-Scholarship-Finder-App-main/ScholarBird-Scholarship-Finder-App-main/backend/firebase/storage.rules), [storage_policies.sql](file:///d:/ScholarBird-Scholarship-Finder-App-main/ScholarBird-Scholarship-Finder-App-main/backend/supabase/storage_policies.sql)) |
| --- | --- | --- | --- |
| **Firebase Storage** | `{allPaths=**}` | Not configured in `firebase.json` | Default `allow read, write: if false;` baseline saved in `backend/firebase/storage.rules`. |
| **Supabase Storage** | `documents` (CV, SOP, Passport, Transcript) | Public bucket / `anon` JWT uploads (`getPublicUrl`) — **RISK-02** | Flip `public = false`, cap `10 MB` (`pdf/png/jpg`), enforce UID isolation via Cloud Function signed URLs or Firebase Third-Party Auth JWTs. |
| **Supabase Storage** | `profile-images`, `mentor-images`, `scholarship-banners`, `notification-images`, `admin-images`, `journey-covers`, `reference-resources` | Public read / `anon` JWT uploads | Public read for display media; cap `5 MB` images; drop open `anon` write/delete policies in favor of authenticated JWT or Cloud Function signed uploads. |
