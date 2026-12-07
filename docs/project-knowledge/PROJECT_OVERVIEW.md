# ScholarBird — Project Overview

> **Document Classification Note:** Every section below explicitly distinguishes between **Verified Facts** (confirmed directly from the repository and test/analyzer runs), **Historical / Unstaged Context** (present in git history or unstaged working-tree changes), **Assumptions**, and **Proposed Future Vision**.

---

## 1. Project Identity & Purpose

### Verified Facts
- **Project Name:** `ScholarBird` (`pubspec.yaml` name: `ScholarBird`, version `1.0.0+1`)
- **Primary Tagline:** `Fly Towards Your Future` (`SplashScreen`, `ScholarBirdNavigationDrawer` About dialog)
- **Secondary Sub-taglines in UI:**
  - `Discover Your Path to Success` (`LoginScreen`, `web/index.html`)
  - `Find scholarships that fit you` (`HomeScreen` AppBar)
- **Purpose:** ScholarBird is an EdTech scholarship discovery, application tracking, AI academic advisory, reference/resource library, mentor marketplace, and student community platform built with Flutter, Firebase, Supabase Storage, and Google Gemini.
- **Target Roles:**
  1. **Student (`role: 'user'`)** — Discovers and filters scholarships, saves bookmarks, uploads academic documents, tracks scholarship applications, uses AI Advisor (recommendations, SOP generator, profile analysis, AI chat), downloads reference resources, reads Scholarship Journey stories, browses academic Reference Points and the paid Mentor Hub, and participates in communities.
  2. **Moderator (`role: 'moderator'`)** — Operates in a dedicated responsive shell (`/moderator`) to review scholarships, verify applications and uploaded documents, manage community channels/posts, triage content reports, answer support tickets, and review contact messages.
  3. **Administrator (`role: 'admin'`)** — Operates in a full responsive management console (`/admin`) governing scholarships, users, roles/moderators, applications, Reference Points, Mentor Marketplace, Reference Resources, Journey Posts, broadcast notifications, analytics, and audit activity logs.

---

## 2. Brand & Visual Design System

### Verified Facts
- **Design Direction:** Clean, modern blue-and-white educational UI using Material 3 (`useMaterial3: true`) and the `Roboto` font family.
- **Active Theme Tokens:** The codebase currently maintains two main theme files plus role-specific palettes:
  - `lib/theme/scholarbird_theme.dart` (`ScholarBirdTheme.light()`):
    - Primary: `#5B7AE8`, Primary Dark: `#3D5AC1`, Background: `#F5F7FB`, Surface: `#FFFFFF`, Ink: `#1A1A2E`, Body: `#6B7A95`, Border: `#E5E7EB`.
  - `lib/theme/app_theme.dart` (`AppColors`, `AppGradients`, `AppShadows`, `AppText`):
    - Primary: `#1E54FF`, Primary Dark: `#0B3FCC`, Deep Navy: `#0B1B3D`, Background: `#F4F6FB`, Surface: `#FFFFFF`.
  - Role Console Palettes: `AdminPalette` (`lib/admin/admin_ui.dart`) and `ModeratorPalette` (`lib/moderator/moderator_palette.dart`).
- **Assets Bundled (`assets/`):**
  - Branding & Onboarding: `Logo.png`, `Logo_ScholarBird.png`, `onboarding1.png`–`onboarding3.png`.
  - Country Fallback Banners: `assets/images/defaults/` (`America.jpg`, `Asia.jpg`, `Australia.jpg`, `Canada.jpg`, `Germany.jpg`, `Korea.jpg`, `Singapore.jpg`, `UK.jpg`, `default.jpg`).
  - Bundled PDFs: `assets/pdfs/ScholarBird-User-Guide.pdf` and 7 sample SOP PDFs in `assets/pdfs/SOP/`.
  - Seed Datasets: `assets/scholarbird_scholarships_batch1.json` (20 records) and `assets/scholarbird_scholarships_batch2.json` (20 records).

---

## 3. Repository & Git Working-Tree Status

### Verified Facts
- **Current Branch:** `main` (at commit `acb6059` — `"Add journey and reference resources features"`, in sync with `origin/main`).
- **SDK & Tooling Verified Locally:**
  - Flutter `3.44.2` (stable), Dart `3.12.2`
  - `flutter analyze`: **0 errors, 0 warnings**, 1,517 lint `info` hints (under strict 120-rule `analysis_options.yaml`).
  - `flutter test`: **91 tests across 11 test files — 100% passing**.
- **Platform Directories Present:** `android/`, `ios/`, `web/`, `windows/`, `linux/`, `macos/` are all scaffolded in the repository.

### Historical / Unstaged Working-Tree Context (Critical)
Inspecting `git status` revealed **unstaged modifications and deletions** in the working directory:
1. **Unstaged Deletions (`D`) of `backend/` (71 Python files):** Commit `acb6059` (`HEAD`) contains the complete Python Generic Scraper Engine (`backend/scrapers/daad.py`, `backend/scrapers/chevening.py`, `backend/orchestrator.py`, `backend/parser/`, `backend/firebase/`, `backend/recommendation/`, `backend/tests/`). These files are deleted in the local working tree but **intact in git `HEAD`** and can be restored cleanly without data loss.
2. **Unstaged Deletions (`D`) of Supabase SQL/Docs & Legacy Dart Files:**
   - `db/reference_resources_schema.sql`, `db/reference_resources_storage_policies.sql`, `db/reference_resources_table_policies.sql`, `docs/SUPABASE_REFERENCE_RESOURCES.md` (reflecting the move of Reference Resources metadata from Supabase Postgres to Cloud Firestore while keeping file blobs in Supabase Storage).
   - `lib/admin/admin_profile_page.dart`, `lib/screens/premium/payment_gateway_screen.dart`, `lib/services/banner_image_service.dart`, `lib/services/reference_resources_supabase_service.dart`.
3. **Unstaged Modifications (`M`) for Cloud-Function Demo Subscription:**
   - `functions/index.js`, `lib/models/subscription_model.dart`, `lib/screens/premium/premium_upgrade_screen.dart`, `lib/services/subscription_provider.dart`, `lib/services/subscription_service.dart`, `test/premium_upgrade_screen_test.dart` migrate Pro activation from an unhosted Python `/api/payment/direct-activate` endpoint to the `grantPremiumDemo` Firebase Cloud Function.

---

## 4. High-Level Implementation Summary

| Domain | Status | Summary of Verified Implementation |
|---|---|---|
| Authentication & Role Routing | **Implemented** | Firebase Email/Password auth, password reset, email verification with 60s resend cooldown, role chooser, and `RoleNavigation` routing to `/home`, `/moderator`, or `/admin`. |
| Scholarship Discovery & Search | **Implemented** | Live Firestore `scholarships` stream, debounced multi-token search, chip filters, advanced filter sheet (IELTS, English medium, research, CGPA, backlogs, deadline month), 7 sort modes, and detail view with related scholarships. |
| Saved Scholarships | **Implemented** | Real-time Firestore bookmarking under `users/{uid}/savedScholarships/{id}` with batch remove/clear and parent-image fallback resolution. |
| Application Tracking | **Implemented** | Profile + document completeness gate + Pro subscription gate, atomic dual-write to `/applications/{id}` and `/users/{uid}/applications/{id}`, 7-item checklist, status timeline, and official website redirect. |
| User Profile & Documents | **Implemented** | Personal, Academic, and Scholarship Preferences editors, weighted completion bar (40%/40%/20%), avatar upload, 9-slot document uploader (Supabase Storage + Firestore metadata), and academic referee list. |
| AI Hub (Gemini) | **Implemented** | AI Scholarship Recommendations, 2-stage SOP Generator (with PDF export & save-to-documents), qualitative Profile Analysis report, and streaming contextual AI Chat (`gemini-3.5-flash` / `lite`). |
| Admin Console | **Implemented** | 13-section responsive dashboard (`>= 900px` sidebar / `< 900px` drawer) covering Scholarships, Users, Moderators, Applications, Reference Points, Mentor Marketplace, Reference Resources, Journey Posts, Notifications, Analytics, Activity Logs, and Settings. |
| Moderator Panel | **Implemented** | 5-tab responsive shell (`>= 900px` sidebar / `< 900px` bottom bar) + 6 profile tools (Reports queue, Support tickets, Reference points, Activity trail, Mentors, Contact messages) backed by Cloud Functions + audit logs. |
| Reference Resources & Journey | **Implemented** | Admin PDF/DOCX/image upload to Supabase Storage + Firestore metadata (`reference_resources`), student search/category library, and admin-curated `journey_posts` stories. |
| Reference Point & Mentor Hub | **Partial / Implemented** | `reference_points` faculty directory (Firestore + offline sample fallback) is complete; `mentors_marketplace` browse/filter/reviews/free-call/booking request creation works, while mentor payment settlement is intentionally a placeholder ("Awaiting payment"). |
| Community System | **Partially Implemented (Split)** | Moderator/Firestore channel & post system (`community_channels`, `community_posts`, `comments`) exists, **but** the student `CommunityScreen` uses static in-memory mock data, student post creation & moderator post-approval workflow are not implemented, and community access is not Pro-gated. |
| Subscription & Monetization | **Demo Implemented (Has Plan-ID Bug)** | `SubscriptionProvider` + `PremiumGuard` + `grantPremiumDemo` Cloud Function work for Monthly and Yearly demo plans, **but** `pro_six_months` fails Cloud Function allowlist validation, and no live payment gateway (SSLCommerz/Stripe) is wired. |
| Python Scraping Engine (DAAD) | **Implemented in Git `HEAD` (Deleted in Working Tree)** | `DaadScraper`, `CheveningScraper`, `ScraperOrchestrator`, normalization, validation, deduplication, and Firestore uploader exist in `HEAD` (`acb6059`) and must be restored in the working tree. |

---

## 5. Strategic Objective (Proposed Future Vision)

Transform ScholarBird into a unified **Three-Platform Ecosystem** (**Mobile**: Android & iOS; **Web**: responsive modern browsers; **Desktop**: Windows, Linux, and macOS where practical) sharing a single codebase, unified business logic, data models, authentication, and real-time backend synchronization while adapting UI ergonomics (navigation, multi-pane layouts, URL routing, keyboard/mouse interactions, and platform plugin adapters) per target form factor.
