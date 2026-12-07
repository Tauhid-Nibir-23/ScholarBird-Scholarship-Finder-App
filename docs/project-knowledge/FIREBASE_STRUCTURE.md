# ScholarBird — Firebase, Cloud Functions & Storage Structure

> **Document Classification Note:** Everything in this document is a **Verified Fact** extracted directly from `.firebaserc`, `firebase.json`, `lib/firebase_options.dart`, `firestore.rules`, `firestore.indexes.json`, `functions/index.js`, `lib/services/firestore_collections.dart`, and `lib/services/supabase_config.dart`.

---

## 1. Firebase & Supabase Project Identity

### Firebase Configuration
- **Project ID:** `scholarbird-6b7f3` (`.firebaserc`, `lib/firebase_options.dart`)
- **Auth Domain:** `scholarbird-6b7f3.firebaseapp.com`
- **Firestore Database:** `(default)` in region `nam5` (`firebase.json`)
- **Cloud Functions Runtime:** Firebase Functions v2 (`onCall` HTTPS endpoints in `functions/index.js`)
- **Platform Config Status (`lib/firebase_options.dart`):** Currently returns a single Web `FirebaseOptions` (`appId: 1:792116114321:web:2254ad018525f4e4f9e030`) for all platforms; `android/app/google-services.json` is present on Android.

### Object Storage Architecture (Important Clarification)
- **Historical Context:** Early project plans and docstrings in `document_model.dart` referenced Firebase Storage.
- **Verified Actual Implementation:** `firebase_storage` is **not** used. All binary file and image uploads use **Supabase Storage** (`supabase_flutter: 2.5.6`, project `https://unhqqupfesjhjzjioweg.supabase.co`), while all file metadata and public download URLs are stored in **Cloud Firestore**.

---

## 2. Authentication & Role Management

### Canonical Role Model (`users/{uid}`)
Roles are stored on the user's Firestore document and optionally mirrored in Firebase Auth custom claims:
- `role`: `'user'` (default student) | `'moderator'` | `'admin'`
- `isAdmin`: `bool` (mirrored by `setUserRole` / `bootstrapAdminRole` / `UsersPage` for fast queries)
- `isModerator`: `bool` (mirrored for fast queries; `ModeratorManagementService` queries `isModerator == true`)
- `suspended`: `bool` (`true` immediately revokes moderator rules access in `isModerator()`, blocks `AdminAccessGate`, and redirects `RoleNavigation` to `/home`)
- Audit fields: `roleUpdatedAt`, `roleUpdatedBy`, `moderatorSince`, `suspendedAt`, `suspendedBy`, `suspendedReason`, `reinstatedAt`, `reinstatedBy`.

### Protected User Fields (`firestore.rules`)
Regular users can update their own `users/{uid}` profile fields **except** the protected security/billing surface:
- Role & Mirrors: `role`, `isAdmin`, `isModerator`
- Suspension: `suspended`, `suspendedAt`, `suspendedBy`, `suspendedReason`, `reinstatedAt`, `reinstatedBy`
- Audit: `roleUpdatedAt`, `roleUpdatedBy`, `moderatorSince`
- Subscription/Billing: `premium`, `premiumUpdatedAt`, `subscriptionStatus`, `subscriptionPlan`, `subscriptionStart`, `subscriptionExpiry`, `paymentGateway`, `lastPaymentId`, `lastTransactionId`

> **Security Warning (Verified):** `isSelfAssignableRole(role)` in `firestore.rules` (line 45) currently allows `'user' || 'moderator'` on document `create`. See `KNOWN_ISSUES.md` #3.

---

## 3. Cloud Firestore Collections & Document Schemas

### 3.1 Top-Level Collections

| Collection | Access Summary (`firestore.rules`) | Key Document Fields |
|---|---|---|
| `users/{uid}` | Read: owner, admin, mod.<br>Create: owner (`user`/`moderator`).<br>Update: admin, or owner (excluding protected fields).<br>Delete: admin. | `name`, `displayName`, `email`, `phone`, `country`, `nationality`, `dateOfBirth`, `gender`, `department`, `degree`, `education`, `university`, `cgpa`, `graduationYear`, `ielts`, `toefl`, `skills`, `preferredCountries`, `interestedFields`, `fundingTypes`, `intakes`, `profileImage`, `role`, `isAdmin`, `isModerator`, `suspended`, `verified`, `subscriptionStatus` (`'free'`/`'premium'`), `subscriptionPlan`, `subscriptionStart`, `subscriptionExpiry`, `paymentGateway`, `createdAt`, `lastLogin` |
| `scholarships/{scholarshipId}` | Read: signed-in (non-hidden, or admin/mod).<br>Create: admin, or mod (with required strings).<br>Update: admin, mod (content + moderation fields), or signed-in (`applicationCount + 1` only).<br>Delete: admin. | `title`, `country`, `degree`, `field`, `deadline`, `funding`, `fundingType`, `amount`, `description`, `eligibility`, `link`, `applyUrl` / `apply_url`, `sourceUrl`, `image`, `university`, `source`, `officialId` / `official_id`, `minCgpa` / `minCGPA`, `cgpaScale`, `maxBacklogs`, `englishMediumAccepted`, `ieltsRequired`, `researchRequired`, `fullyFunded`, `tags`, `search_tokens`, `applicationCount`, `isFeatured`, `isHidden`, `isFlagged`, `moderationNote`, `adminVerificationRequestedAt`, `adminVerified`, `createdAt`, `updatedAt` |
| `applications/{applicationId}` | Canonical review queue (`id = ${uid}_${scholarshipId}`).<br>Read: applicant, admin, mod.<br>Create: applicant (`status == 'IN_PROGRESS'`).<br>Update: admin, or applicant (`IN_PROGRESS`/`SUBMITTED`).<br>Delete: admin. | `applicationId`, `userId`, `scholarshipId`, `scholarshipTitle`, `title`, `university`, `country`, `degree`, `image`, `deadline`, `status` (`IN_PROGRESS`, `SUBMITTED`, `applied`, `pending`, `reviewing`, `accepted`, `rejected`, `awarded`), `currentStep`, `progress`, `checklist` (7 booleans), `appliedDate`, `submittedAt`, `lastUpdated`, `notes`, `adminNotes`, `reviewerNotes`, `reviewedBy`, `reviewedAt`, `moderatorDocs`, `moderationNote`, `escalatedToAdmin`, `profileSnapshot`, `documentsSnapshot` |
| `reference_points/{id}` | Read: signed-in.<br>Create/Delete: admin.<br>Update: admin, or mod (moderation flags only). | `name`, `designation`, `department`, `university`, `country`, `email`, `researchInterests`, `profileImage`, `isHidden`, `isFlagged`, `moderationNote`, `updatedAt` |
| `mentors_marketplace/{mentorId}` | Read: signed-in (non-hidden, or admin/mod).<br>Create/Delete: admin.<br>Update: admin, or mod (moderation flags). | `name`, `designation`, `university`, `country`, `bio`, `expertise` (`List<String>`), `languages` (`List<String>`), `hourlyPrice`, `currency`, `rating`, `reviewCount`, `profilePhoto`, `whatsapp`, `email`, `verified`, `disabled`, `premiumOnly`, `isHidden`, `isFlagged` |
| `mentor_packages/{packageId}` | Read: signed-in (non-hidden, or admin/mod).<br>Create/Delete: admin.<br>Update: admin, or mod (moderation flags). | `mentorId`, `name`, `description`, `price`, `currency`, `durationMinutes`, `highlight`, `isHidden`, `isFlagged` |
| `mentor_bookings/{bookingId}` | Read: booking student, mentor, admin, mod.<br>Create/Update: student or admin.<br>Delete: admin. | `mentorId`, `mentorName`, `userId`, `userName`, `packageId`, `packageName`, `price`, `currency`, `status` (`pendingPayment`, etc.), `durationMinutes`, `notes`, `createdAt` |
| `mentor_reviews/{reviewId}` | Read: signed-in.<br>Create/Update/Delete: review author or admin. | `mentorId`, `userId` / `studentId`, `userName`, `rating`, `comment`, `createdAt`, `isHidden` |
| `reference_resources/{resourceId}` | Read: signed-in (`isPublished == true`) or admin.<br>Write: admin; signed-in can increment `downloadCount` by `+1`. | `id`, `title`, `description`, `category` (`template`, `guide`, `checklist`, `sample`, `other`), `fileUrl`, `fileType`, `thumbnailUrl`, `authorName`, `tags`, `isPublished`, `downloadCount`, `publishedAt`, `updatedAt` |
| `journey_posts/{postId}` | Read: admin, or signed-in (`is_published == true`).<br>Create/Update/Delete: admin. | `title`, `body`, `cover_image_url` / `coverImageUrl`, `is_published`, `publishedAt`, `updatedAt` |
| `community_channels/{channelId}` | Read: signed-in.<br>Create: admin or mod.<br>Update: admin or mod.<br>Delete: admin. | `name`, `description`, `createdBy`, `createdAt`, `updatedAt`, `updatedBy`, `isHidden`, `memberCount` |
| `community_posts/{postId}` | Read: signed-in.<br>Create: admin or mod.<br>Update/Delete: author or admin. | `title`, `content`, `authorName`, `authorRole` (`admin`/`moderator`), `createdBy`, `channelId`, `likes`, `comments`, `accent`, `isHidden`, `isPinned`, `createdAt`, `updatedAt` |
| `notifications/{notificationId}` | Broadcast notifications.<br>Read: signed-in.<br>Write: admin. | `title`, `body` / `message`, `imageUrl`, `target`, `createdAt` |
| `content_reports/{reportId}` | Read: reporter, admin, mod.<br>Create: signed-in (`status == 'open'`).<br>Update/Delete: **Cloud Functions only**. | `reporterId`, `contentType`, `contentId`, `reason`, `description`, `priority` (`low`, `medium`, `high`, `urgent`), `status` (`open`, `inReview`, `awaitingAdmin`, `resolved`, `dismissed`), `assignedTo`, `resolution`, `moderatorNotes`, `referredToAdmin`, `resolvedBy`, `resolvedAt`, `createdAt`, `updatedAt` |
| `support_tickets/{ticketId}` | Read: owner, admin, mod.<br>Create: owner (`status == 'open'`).<br>Update: admin/mod.<br>Delete: admin. | `userId`, `subject`, `description`, `status`, `priority`, `assignedTo`, `createdAt`, `updatedAt` (plus `messages/{messageId}` subcollection) |
| `contact_messages/{messageId}` | Read/Update: admin, mod.<br>Create: public (`true`).<br>Delete: admin. | `name`, `email`, `subject`, `message`, `status`, `createdAt` |
| `activity_logs/{logId}` | Read: admin (all), mod (`actorUid == auth.uid`).<br>Write: **Cloud Functions only (`false`)**. | `id`, `source` (`admin`/`moderator`/`system`/`cloud_function`), `actorUid`, `actorRole`, `action`, `targetType`, `targetId`, `notes`, `createdAt`, plus action-specific before/after metadata |

### 3.2 User & Feature Subcollections

| Subcollection Path | Access (`firestore.rules`) | Purpose |
|---|---|---|
| `users/{uid}/applications/{applicationId}` | Read: owner, admin, mod. Write: owner, admin. | Per-user mirror of scholarship applications for `MyApplicationsScreen` and `collectionGroup('applications')`. |
| `users/{uid}/documents/{documentType}` | Read: owner, admin, mod. Write: owner, admin (mod verification via `verifyDocument` CF). | Metadata & Supabase URLs for the 9 academic document slots (`passport`, `cv`, `sop`, `transcript`, etc.) + `verificationStatus`. |
| `users/{uid}/savedScholarships/{scholarshipId}` | Owner or admin (via catch-all subcollection rule). | Bookmarked scholarship snapshots ordered by `savedAt`. |
| `users/{uid}/references/{referenceId}` | Owner or admin (catch-all rule). | Saved academic referees used in Profile & AI Hub context. |
| `users/{uid}/notifications/{notificationId}` | Owner or admin (catch-all rule; written by CFs/admin). | Per-user status notifications (e.g. application accepted/rejected/submitted). |
| `users/{uid}/payments/{transactionId}` | Owner or admin (written by `grantPremiumDemo` CF). | Subscription payment/demo activation receipts. |
| `users/{uid}/aiHub/sops/items/{draftId}` | Owner or admin. *(Note: deeper than 1-level catch-all — verify rule coverage!)* | Generated SOP drafts and regeneration counters (`AiHistoryService`). |
| `users/{uid}/aiHub/profileAnalyses/items/{id}` | Owner or admin. *(Note: deeper than 1-level catch-all — verify rule coverage!)* | Saved qualitative profile analysis reports (`AiHistoryService`). |
| `community_posts/{postId}/comments/{commentId}` | Read: signed-in. Create: signed-in (`admin`/`moderator`/`student`). Update/Delete: author or admin. | Threaded flat comments on community posts. |
| `community_channels/{channelId}/members/{uid}` | Read: member, admin, mod. Create/Update: member. Delete: member, admin, mod. | Channel membership records queried via `collectionGroup('members')`. |
| `support_tickets/{ticketId}/messages/{messageId}` | Read/Create: ticket owner, admin, mod. | Support ticket conversation thread. |

> **Important Firestore Rule Discovery (`aiHub` nested path):** In `firestore.rules` line 219, the catch-all inside `match /users/{userId}` is `match /{subcollection}/{documentId}` (single segment, non-recursive!), whereas `AiHistoryService` writes to `users/{uid}/aiHub/sops/items/{draftId}` (3 segments below `users/{uid}`). Without recursive wildcard `{document=**}`, Firestore rules reject client reads/writes to `items/{draftId}`! Logged in `KNOWN_ISSUES.md` #4.

---

## 4. Composite Indexes (`firestore.indexes.json`)

19 composite indexes are declared across:
- `content_reports` (4 indexes: status+priority+createdAt, contentType+createdAt, assignedTo+updatedAt, reporterId+createdAt)
- `support_tickets` (2 indexes), `contact_messages` (1 index), `activity_logs` (2 indexes)
- `scholarships` (`isHidden` + `updatedAt`), `reference_resources` (2 indexes)
- `community_posts` (3 indexes), `community_channels` (1 index)
- `applications` (`escalatedToAdmin` + `lastUpdated`)
- `mentors_marketplace` (1 index), `mentor_packages` (1 index)

---

## 5. Cloud Functions Inventory (`functions/index.js`)

All 14 functions use Firebase Functions v2 `onCall`:

| Function | Auth Guard | Responsibility |
|---|---|---|
| `startScholarshipTracking` | Signed-in + Pro + Complete Profile | Creates `${uid}_${scholarshipId}` in `/applications` + `/users/{uid}/applications` and increments `applicationCount`. |
| `updateScholarshipTracking` | Signed-in owner | Updates `checklist` progress or marks application `SUBMITTED`. |
| `moderationApplyAction` | `assertModerator` | Updates `content_reports/{id}`, applies hide/remove side effects on target content, logs to `activity_logs`. |
| `moderationAssignReport` | `assertModerator` | Assigns/unassigns a report to a moderator/admin and logs action. |
| `moderationReferToAdmin` | `assertModerator` | Escalates a report (`awaitingAdmin`, `referredToAdmin: true`) and logs action. |
| `verifyApplication` | `assertModerator` | Updates application status/notes/document reviews in both top-level and user mirror, notifies student, logs action. |
| `verifyDocument` | `assertModerator` | Marks `users/{uid}/documents/{docId}.verificationStatus` (`pending`/`verified`/`rejected`) and logs action. |
| `setUserRole` | `assertAdmin` | Atomically updates `role`, `isAdmin`, `isModerator`, `moderatorSince`, and writes `activity_logs`. |
| `suspendUser` | `assertAdmin` | Sets `suspended: true` + reason/metadata on `users/{uid}` and logs action. |
| `reinstateUser` | `assertAdmin` | Clears suspension flags on `users/{uid}` and logs action. |
| `adminListApplications` | `assertAdmin` | Merges `/applications` and `/users/*/applications`, backfills missing top-level records, returns unified list. |
| `moderatorApplyForApplicant` | `assertModerator` | Submits an application on behalf of a student, notifies student, and logs action. |
| `bootstrapAdminRole` | Signed-in + `ADMIN_EMAILS` env allowlist | One-time self-promotion to `admin` for project owners listed in `ADMIN_EMAILS`. |
| `grantPremiumDemo` | Signed-in | Validates plan ID against `PREMIUM_PLANS`, sets Pro fields on `users/{uid}`, writes `users/{uid}/payments/{txId}` + `activity_logs`. |

---

## 6. Supabase Storage Buckets (`lib/services/supabase_config.dart`)

| Bucket Name | Object Path Convention | Consumer Service |
|---|---|---|
| `documents` | `{uid}/{documentType}/{timestamp}-{safeFileName}` | `DocumentsService` |
| `profile-images` | `{uid}.jpg` (or timestamped per user) | `ProfileImageService` |
| `mentor-images` | `{mentorId}.jpg` | `MentorImageService` |
| `scholarship-banners` | `{scholarshipId}.jpg` | `AdminImageUpload` / scholarship forms |
| `notification-images` | broadcast notification banners | `NotificationImageService` |
| `admin-images` | `{uid}.jpg` | `AdminImageService` |
| `reference-resources` | `{resourceId}/{timestamp}-{safeFileName}` | `ReferenceResourceFileService` |
| `journey-covers` | `{postId}-{timestamp}.jpg` | Journey post cover images |
