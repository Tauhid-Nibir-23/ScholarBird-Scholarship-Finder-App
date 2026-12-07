# ScholarBird — Revenue & Payment Verification Flow

## 1. Pro Membership Flow
1. Free user hits `50`-scholarship cap, AI Advisor Pro gate, Pro Community composer, or Pro Mentor gate (`EntitlementPolicy`).
2. User selects plan (`pro_monthly` `৳990`, `pro_six_months` `৳4,500`, `pro_yearly` `৳6,990`, `pro_lifetime` `৳14,990`) in `SubscriptionUpgradeView`.
3. Payment confirmation occurs strictly server-side (`verifySslCommerzPayment` validating against SSLCommerz's `validationserverAPI.php`, or `grantPremiumDemo` when `ALLOW_DEMO_UPGRADES != 'false'`).
4. Cloud Function atomically updates `users/{uid}` (`premium: true`, `subscriptionStatus: 'premium'`, server-computed `subscriptionExpiry`) AND writes immutable receipt `users/{uid}/payments/{txId}` + `activity_logs/{id}`.
5. Once `subscriptionExpiry` passes, `SubscriptionInfo.isPremium`, `EntitlementPolicy`, and backend `assertAiEntitlementAndRateLimit` / `startScholarshipTracking` automatically revoke Pro privileges.

## 2. Application Assistance Flow
1. Student selects service tier (`guidance`, `document_prep`, `sop_review`, `full_review`) in `AssistanceRequestsView`.
2. Client calls `createAssistanceRequest` Cloud Function; backend derives authoritative BDT price (`1500 | 2000 | 1200 | 2500`) and creates `assistance_requests/{id}` with `status: 'pending_payment'`.
3. Server verifies gateway payment via `confirmAssistancePayment` -> `validateSslCommerzGatewayTransaction()` -> atomically transitions request to `paid` and writes `users/{uid}/payments/{tranId}`.
4. Moderator/Admin transitions request `paid -> in_review -> completed` via `updateAssistanceRequestStatus`.
5. `RevenueAnalyticsCalculator` recognizes revenue only for `paid`, `in_review`, and `completed` orders; `pending_payment` counts under Pending Transactions.

## 3. Mentor Marketplace Commission Flow
1. Student books mentor package; client computes fee preview via `MentorCommissionCalculator` (`15%` platform fee / `85%` mentor payout) and creates `mentor_bookings/{id}` (`status: 'pending_payment'`).
2. Server verifies payment via `confirmMentorBookingPayment` -> `validateSslCommerzGatewayTransaction()` -> recomputes `15%` fee & `85%` payout on server -> sets `status: 'confirmed'` + writes `users/{uid}/payments/{tranId}`.
3. Realized booking commission revenue is aggregated from `confirmed` and `completed` bookings; `pending_payment` counts under Pending Transactions; cancellations leave commission unrealized.

## 4. Extensible Additional Educational Services
New paid offerings map onto `PaidServiceCategory.additionalService`, reusing `PaymentGatewayProvider`, `users/{uid}/payments/{tranId}` immutable receipts, `validateSslCommerzGatewayTransaction()`, and `RevenueAnalyticsCalculator`.
