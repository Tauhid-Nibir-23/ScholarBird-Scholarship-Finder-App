# ScholarBird — Feature Inventory

> **Document Classification Note:** Categorizes every feature into **Implemented & Verified**, **Partially Implemented**, **Planned / Historical**, or **Missing** based strictly on source-code inspection of `lib/`, `functions/`, `test/`, and `HEAD:backend/`.

---

## 1. Implemented & Verified Features

### 1.1 Authentication, Onboarding & Role Access
- **Splash & Session Recovery** (`lib/screens/auth/splash_screen.dart`): Animated ScholarBird splash screen waiting on `FirebaseAuth.instance.authStateChanges().first` (8s timeout) and routing via `RoleNavigation.routeForUser(uid)`.
- **First-Run Onboarding** (`lib/screens/auth/onboarding_screen.dart`): 3-page feature carousel storing `firstTime = false` in `SharedPreferences`.
- **Role-Aware Login** (`lib/screens/auth/login_screen.dart`): 2-step login (Student / Moderator / Admin chooser -> Email/Password + Forgot Password dialog); verifies stored `users/{uid}.role` after sign-in and signs out on mismatch.
- **Sign-Up & Profile Initialization** (`lib/screens/auth/signup_screen.dart`): Creates Firebase Auth account + `users/{uid}` Firestore document (with department/degree for students) and triggers verification email. *(See Known Issues regarding self-assignable Moderator signup.)*
- **Email Verification Gate** (`lib/screens/auth/email_verification_screen.dart`, `lib/services/email_verification_service.dart`): Blocks unverified logins, provides 60-second cooldown timer on resend, and checks `user.reload()` verification status.
- **Live Admin Access Gate** (`lib/services/admin_access_gate.dart`): Real-time stream on Auth + `users/{uid}` blocking non-admins and suspended accounts immediately.

### 1.2 Scholarship Discovery, Search & Details
- **Student Home Dashboard** (`lib/screens/home/home_screen.dart`, `home_content.dart`): Greeting hero, Pro/User-Guide promo carousel (mouse/touch/trackpad scrollable), AI Opportunities hero, live Applied & Saved counters, Quick Services grid, Reference Resources & Journey cards, Trending Scholarships carousel (top 3 soonest deadlines), and Community preview.
- **Full Scholarship Catalog & Filtering** (`lib/screens/scholarship/scholarship_list.dart`):
  - 250ms debounced multi-token search across `title`, `university`, `country`, `field`, `provider`, `description`, `keywords`, `tags`, and `search_tokens`.
  - Quick filter chips: Country, Degree (normalizing `Master's` / `Postgraduate`), Funding, Deadline order, Field, Sort (7 modes), plus Pro-gated filters chip.
  - Advanced filter modal bottom sheet: IELTS Required, English Medium Accepted, Research Required, Deadline Month, Max Minimum CGPA, Maximum Backlogs.
  - Snapshot deserialization cache + `_filterSignature()` memoization for smooth scrolling on large datasets.
- **Scholarship Details** (`lib/screens/scholarship/scholarship_details.dart`): Banner image with source/funding/country/degree badges, responsive info cards, eligibility criteria, HTML/URL-cleaned description, horizontal Related Scholarships stream, official website launcher, and Pro/profile-gated Apply action.
- **Saved Scholarships** (`lib/screens/profile/saved_scholarships_screen.dart`, `lib/services/saved_scholarships_service.dart`): Live bookmark toggle, saved list ordered by `savedAt`, multi-select/batch remove, clear-all, and live parent scholarship image fallback.

### 1.3 Application Tracking
- **Eligibility & Completeness Pre-Check** (`lib/services/application_service.dart` & `functions/index.js:startScholarshipTracking`): Validates active Pro subscription, 11 required profile fields, and 3 mandatory uploaded documents (`cv`, `sop`, `transcript`).
- **Dual-Mirror Application Lifecycle** (`lib/screens/applications/my_applications.dart`, `application_details.dart`): Writes `${uid}_${scholarshipId}` to `/applications/{id}` and `/users/{uid}/applications/{id}`, increments `scholarships/{id}.applicationCount`, tracks a 7-item document checklist, 7-stage visual timeline, and `"Mark as Submitted"` action.

### 1.4 User Profile, Academic Portfolio & Document Vault
- **3-Part Profile System** (`lib/screens/profile/`):
  - `EditProfileScreen` (personal details — 40% weight)
  - `AcademicProfileScreen` (CGPA, IELTS/TOEFL, publications, research/work experience, graduation year, target degree — 40% weight)
  - `ScholarshipPreferencesScreen` (preferred countries, degree, fields, funding types, intakes — 20% weight)
- **Avatar Management** (`lib/services/profile_image_service.dart`): Gallery/camera upload to Supabase `profile-images` bucket and removal sync to `users/{uid}.profileImage`.
- **9-Slot Document Vault** (`lib/widgets/documents_section.dart`, `lib/services/documents_service.dart`): Upload/replace/delete PDF/PNG/JPG files for Passport, National ID, CV, SOP, Transcript, Degree Certificate, IELTS/TOEFL, Recommendation Letter, and Other into Supabase `documents` bucket + `users/{uid}/documents/{type}` metadata.
- **Academic Referees** (`lib/widgets/academic_references_section.dart`, `lib/services/references_service.dart`): CRUD list of professors/referees at `users/{uid}/references/{id}`.
- **Notifications Inbox & User Guide PDF** (`lib/screens/profile/notifications_screen.dart`, `lib/services/pdf_service.dart`): Unread badge bell + bundled `ScholarBird-User-Guide.pdf` download/share.

### 1.5 ScholarBird AI Hub (Google Gemini)
- **AI Scholarship Recommendations** (`lib/screens/ai_advisor/ai_advisor_screen.dart`): Matches `UserProfile` against Firestore scholarships via Gemini JSON mode, returning top 5 matches with match probability and reasoning.
- **SOP Generator** (`lib/ai_hub/sop/`): Collects programme/scholarship inputs + profile/documents/referees context, generates tailored SOP drafts via Gemini, persists history under `users/{uid}/aiHub/sops/items/{id}`, exports formatted PDFs (`SopPdfBuilder`), and saves directly into the user's SOP document slot.
- **Profile Analysis** (`lib/ai_hub/profile_analysis/`): Generates structured readiness reports (strengths, weaknesses, missing documents, recommended actions) persisted at `users/{uid}/aiHub/profileAnalyses/items/{id}`.
- **Streaming AI Chat Assistant** (`lib/screens/ai_advisor/chat_screen.dart`, `lib/ai_hub/chat/`): Personalised streaming Q&A with starter prompts and per-user local history in `SharedPreferences`.

### 1.6 Reference Resources & Scholarship Journey
- **Reference Resources Library** (`lib/screens/resources/`, `lib/admin/reference_resources_admin_page.dart`): Admin uploads PDF/DOCX/images to Supabase `reference-resources` bucket, manages draft/published metadata in `reference_resources`, and students browse/search/filter by category (`Template`, `Guide`, `Checklist`, `Sample`, `Other`) with download counters.
- **Scholarship Journey** (`lib/screens/journey/`, `lib/admin/journey_posts_admin_page.dart`): Admin publishes timeline stories with cover URLs to `journey_posts`; students read published stories (`is_published == true`).

### 1.7 Reference Point (Faculty Directory)
- **Reference Point** (`lib/screens/mentor/mentor_hub_screen.dart`, `lib/admin/mentor_admin_screen.dart`): Searchable, department-filtered directory of professors/labs merging Firestore `reference_points` with offline `sampleMentors` fallback, responsive 1/2/3-column grid.

### 1.8 Admin Console & Moderator Panel
- **Admin Console (`/admin`)**: 13 operational pages — Dashboard KPIs, Scholarships CRUD/duplicate/feature/hide, Users management (verify, suspend, role cycle, grant Pro), Reference Points CRUD, Mentor Marketplace CRUD, Applications review (with `adminListApplications` backfill), Moderator Management (promote by email, suspend, reinstate), Reference Resources, Journey Posts, Broadcast Notifications, Analytics, Activity Logs, and Settings.
- **Moderator Panel (`/moderator`)**: Responsive 5-destination shell (Home, Scholarships, Applications, Community, Profile) + 6 full-screen moderation tools (Reports queue, Support tickets, Reference points, My activity, Mentors, Contact messages) wired to Cloud Functions (`moderationApplyAction`, `moderationAssignReport`, `moderationReferToAdmin`, `verifyApplication`, `verifyDocument`, `moderatorApplyForApplicant`).

---

## 2. Partially Implemented Features

| Feature | What Works | What Is Incomplete / Missing |
|---|---|---|
| **Community System** | Moderator channel/post CRUD (`community_channels`, `community_posts`, `comments` subcollection) works in `/moderator`; `HomeCommunityFeed` streams latest 2 `community_posts`. | 1) Student `CommunityScreen` & `CommunityDetailScreen` (`lib/screens/community/`) use **hardcoded static country groups** and **in-memory state** (joins/posts vanish on leave and never touch Firestore).<br>2) Students cannot submit posts for moderation.<br>3) Moderator post-approval/rejection workflow before publishing does not exist.<br>4) Community access is not gated by Pro subscription.<br>5) `HomeCommunityFeed` "View all" / composer shows a `"Coming in next update"` snackbar. |
| **Subscription & Monetization** | `SubscriptionProvider`, `PremiumGuard`, `UpgradeDialog`, `ManageSubscriptionScreen`, and `grantPremiumDemo` Cloud Function work for `Monthly` (`pro_monthly`) and `Yearly` (`pro_yearly`) demo upgrades. | 1) **Bug:** `6 Months` (`pro_six_months`) is rejected by `functions/index.js` (`PREMIUM_PLANS` only allows `pro_monthly`, `pro_yearly`, `pro_lifetime`).<br>2) Activation is a 1-tap demo (`paymentGateway: 'demo'`); real payment gateway checkout/webhook verification (SSLCommerz/Stripe) is not wired.<br>3) `ManageSubscriptionScreen` hardcodes `"No payment history available"` instead of reading `users/{uid}/payments`.<br>4) AI Hub routes (`/ai-hub/sop`, `/ai-hub/chat`, `/ai-hub/profile-analysis`) and `AIAdvisorScreen` import `PremiumGuard` but do **not** enforce it around generation actions! |
| **Mentor Marketplace (Paid Mentor Hub)** | Browse, multi-criteria Daraz-style filter sheet (country, expertise, budget slider, language), mentor detail, reviews (`mentor_reviews`), free call request, admin/moderator management, and booking creation (`mentor_bookings` with `pendingPayment`) all work. | Payment settlement is intentionally un-wired (shows `"Awaiting payment"` sheet instructing mentor follow-up); no mentor-facing dashboard for mentors to accept/schedule bookings or track commissions. |
| **DAAD & Multi-Source Python Scraper** | Complete Python `DaadScraper` (TAFFY JS bundle parser), `CheveningScraper`, `ScraperOrchestrator`, normalizer, validator, deduplicator, and Firestore uploader exist in git `HEAD` (`acb6059`). | Currently **deleted (unstaged)** in the local working tree; needs `git checkout HEAD -- backend/` restoration and scheduled execution (GitHub Actions / Cloud Scheduler) to sync automatically. |
| **Cross-Platform Support (Web & Desktop)** | Admin & Moderator shells have `>= 900px` desktop sidebar layouts; PDF download has web/native conditional imports; `file_picker` uses cross-platform byte streams. | Student `HomeScreen` lacks desktop/web sidebar/rail layout; named routing lacks deep-link URLs; `firebase_options.dart` only has Web credentials; `cloud_functions` lacks native Windows/Linux plugins; Linux lacks native FlutterFire plugins. |

---

## 3. Planned / Proposed Features (Not Yet Implemented)

1. **Student Post Creation with Moderator Pre-Publish Approval Queue** — Planned in master brief (`status: 'pending_approval'` -> moderator approve/reject -> published to feed).
2. **Pro-Gated Community Access** — Planned business rule in master brief; currently open to any signed-in user.
3. **Live Payment Gateway & Commission Engine** — Real BDT/international checkout (e.g., SSLCommerz / Stripe), application-fee processing, and automated mentor marketplace commission splits.
4. **CV Generator** — Declared in `PremiumFeature.cvGenerator` enum (`lib/widgets/premium_feature.dart`), **not yet implemented** as a screen or service in `lib/ai_hub/`.
5. **Push Notifications (FCM)** — In-app Firestore `notifications` and `users/{uid}/notifications` exist, but `firebase_messaging` (device push notifications) is not integrated.
6. **Student Support Ticket & Contact Submission UI** — Moderator inbox pages exist for `support_tickets` and `contact_messages`, and `firestore.rules` defines creation rules, but dedicated student-facing ticket creation / public landing contact forms are minimal or not exposed in the main navigation drawer.
