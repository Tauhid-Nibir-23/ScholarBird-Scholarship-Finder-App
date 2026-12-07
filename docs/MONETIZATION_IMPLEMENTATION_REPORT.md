# ScholarBird — Monetization Implementation Report

**Date:** 2026-12-02  
**Architecture Layers Touched:** Domain (`packages/domain`), Core (`packages/core`), Data (`packages/data`), Presentation (`packages/presentation`), Firebase Backend (`backend/firebase`)

---

## 1. Centralized Entitlements ([entitlement_policy.dart](file:///d:/ScholarBird-Scholarship-Finder-App-main/ScholarBird-Scholarship-Finder-App-main/packages/domain/lib/services/entitlement_policy.dart))

`EntitlementPolicy` defines Free vs Pro access cleanly in pure Dart:
- **`freeCatalogueLimit = 50`:** `visibleScholarships()` caps Free students (including expired Pro memberships) at the first `50` scholarships while giving active Pro members (`subscriptionExpiry` null or `> now`) and staff (`admin`/`moderator`) full access.
- **Discovery UI Integration ([scholarship_views.dart](file:///d:/ScholarBird-Scholarship-Finder-App-main/ScholarBird-Scholarship-Finder-App-main/packages/presentation/lib/scholarship/scholarship_views.dart)):** When `EntitlementPolicy.isCatalogueTruncated(...)` is true, renders a clear upgrade banner (`"Free plan displays the first 50 of N scholarships. Upgrade to Pro for full catalogue access."`) linking directly to `SubscriptionUpgradeView`.
- **Feature & Community Gates:** `canAccessFeature()`, `canPublishCommunityPost()`, `canStartApplicationTracking()`, and `canBookMentor()` enforce expiry-aware checks uniformly.

---

## 2. Application Assistance & Extensible Paid Services

- **Domain Models ([monetization.dart](file:///d:/ScholarBird-Scholarship-Finder-App-main/ScholarBird-Scholarship-Finder-App-main/packages/domain/lib/entities/monetization.dart)):**
  - `AssistanceServiceType`:
    - `guidance` — *Application Guidance* (`৳1,500 BDT`)
    - `documentPrep` — *Document Preparation* (`৳2,000 BDT`)
    - `sopReview` — *SOP Review* (`৳1,200 BDT`)
    - `fullReview` — *Application Review* (`৳2,500 BDT`)
  - `PaidServiceCategory`: Extensible taxonomy (`proMembership`, `applicationAssistance`, `mentorMarketplace`, `additionalService`) designed for future paid educational services.
  - `AssistanceRequestStatus`: `pending_payment -> paid -> in_review -> completed` (+ `cancelled`, `refunded`).
- **Gateway Abstraction:** `PaymentGatewayProvider`, `PaymentCheckoutSession`, `PaymentVerificationResult`, and [ServerSslCommerzPaymentGateway](file:///d:/ScholarBird-Scholarship-Finder-App-main/ScholarBird-Scholarship-Finder-App-main/packages/data/lib/repositories/firebase_monetization_repository.dart).
- **Student UI ([assistance_views.dart](file:///d:/ScholarBird-Scholarship-Finder-App-main/ScholarBird-Scholarship-Finder-App-main/packages/presentation/lib/subscription/assistance_views.dart)) & Profile Link ([profile_views.dart](file:///d:/ScholarBird-Scholarship-Finder-App-main/ScholarBird-Scholarship-Finder-App-main/packages/presentation/lib/profile/profile_views.dart)):** Lets students select assistance packages, submit requests (`pending_payment`), and track live advisor progress.

---

## 3. Server-Side Payment & Booking Verification ([index.js](file:///d:/ScholarBird-Scholarship-Finder-App-main/ScholarBird-Scholarship-Finder-App-main/backend/firebase/functions/index.js) & [firestore.rules](file:///d:/ScholarBird-Scholarship-Finder-App-main/ScholarBird-Scholarship-Finder-App-main/backend/firebase/firestore.rules))

- **`createAssistanceRequest`:** Server-authoritative pricing (`ASSISTANCE_SERVICES`) and initial `pending_payment` state; denies suspended/banned accounts.
- **`confirmAssistancePayment`:** Shared `validateSslCommerzGatewayTransaction()` confirms SSLCommerz `val_id` & amount before atomically marking `status: 'paid'` and writing `users/{uid}/payments/{tranId}`.
- **`updateAssistanceRequestStatus`:** Moderator/Admin workflow enforcing no fulfillment transition before verified payment (`pending_payment` cannot jump to `in_review`/`completed`).
- **`confirmMentorBookingPayment`:** Server-verified SSLCommerz confirmation that recomputes `15%` platform fee / `85%` mentor payout atomically on `mentor_bookings/{bookingId}` (`status: 'confirmed'`) and records `payments/{tranId}`.
- **`firestore.rules` Updates:** Added `assistance_requests/{requestId}` isolation, allowed `pending_payment` alongside `pending` on `mentor_bookings` creation & owner cancellation, and granted `isAdmin()` top-level `collectionGroup('payments')` read access.

---

## 4. Real Live Admin Financial Analytics ([admin_console_view.dart](file:///d:/ScholarBird-Scholarship-Finder-App-main/ScholarBird-Scholarship-Finder-App-main/packages/presentation/lib/admin/admin_console_view.dart))

Implemented **`RevenueAnalyticsCalculator`** and the Admin **Revenue & Finance** tab displaying real figures only (zero synthetic numbers):
- Total Students, Free Users, Pro Users, Active Subscriptions, Expired Subscriptions
- Subscription Revenue (separating verified cash transactions from demo grants)
- Application Assistance Revenue, Mentor Commission Revenue (`15%` platform fee), and Pending Transactions count & BDT total
- Live Revenue Stream Bar Chart + Interactive Assistance Request Management Table
