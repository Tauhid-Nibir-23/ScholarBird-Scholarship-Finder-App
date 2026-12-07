# ScholarBird — SSLCommerz Payment Integration Architecture

**Firebase Project:** `scholarbird-6b7f3`  
**Gateway Provider:** SSLCommerz (`sandbox.sslcommerz.com` / `securepay.sslcommerz.com`)  
**Status:** Server-side session init, IPN validator, refund callable, state machine, Firestore rules, and Mobile/Web/Desktop UI flow implemented; live merchant credentials & gateway transactions pending operator configuration.

---

## 1. Security Model & Non-Negotiable Principles

1. **Zero Client Secrets:** `SSLCOMMERZ_STORE_ID` and `SSLCOMMERZ_STORE_PASSWORD` live strictly in GCP Secret Manager via `defineSecret` in [backend/firebase/functions/index.js](file:///d:/ScholarBird-Scholarship-Finder-App-main/ScholarBird-Scholarship-Finder-App-main/backend/firebase/functions/index.js) and are never included in `config/env/*.json` or Flutter apps.
2. **Server-Authoritative Pricing:** Clients send only `{ category, referenceId, idempotencyKey? }` to `createPaymentSession`. Any client-supplied `amount` differing from server catalog totals or non-`BDT` `currency` is rejected (`invalid-argument`).
3. **Never Trust Browser Redirects:** `sslcommerzCallback` (`success_url`, `fail_url`, `cancel_url`) renders informational HTML only and never mutates subscriptions, assistance orders, or mentor bookings.
4. **Official Validation API Before Activation:** `sslcommerzIpn` (and legacy callable verifiers) validate `val_id`, `tran_id`, `store_id`, `currency`, and exact `amount` against SSLCommerz `validationserverAPI.php` before calling `applyVerifiedSettlementTx`.

---

## 2. Supported Monetization Streams

| Category (`category`) | Source Reference (`referenceId`) | Authoritative Server Price | Activation Outcome |
| --- | --- | --- | --- |
| `pro_membership` | `pro_monthly` (990 BDT / 30d), `pro_six_months` (4500 BDT / 180d), `pro_yearly` (6990 BDT / 365d), `pro_lifetime` (14990 BDT / 36500d) | `PREMIUM_PLANS[referenceId].priceBdt` | Activates `users/{uid}.subscriptionStatus = 'premium'`, `premium = true`. Active Pro renewals extend from existing `subscriptionExpiry`; free/expired starts from `now`. |
| `application_assistance` | `assistance_requests/{requestId}` owned by caller in `pending_payment` | `ASSISTANCE_SERVICES[req.serviceType].priceBdt` (`1200`–`2500` BDT) | Transitions `assistance_requests/{requestId}` -> `status: 'paid'`, `paymentProvider: 'sslcommerz'`. |
| `mentor_marketplace` | `mentor_bookings/{bookingId}` owned by caller in `pending` / `pending_payment` | Canonical `mentor_packages/{packageId}.price` and `.currency` (`BDT` or `USD`) when present, else `booking.price` (`> 0`) | Confirms booking (`status: 'confirmed'`) with **15% platform fee** (`platformFee`) and **85% mentor payout** (`mentorPayout`). |

---

## 3. Cloud Functions Endpoints ([backend/firebase/functions/index.js](file:///d:/ScholarBird-Scholarship-Finder-App-main/ScholarBird-Scholarship-Finder-App-main/backend/firebase/functions/index.js))

| Function | Trigger | Responsibility |
| --- | --- | --- |
| `createPaymentSession` | `onCall` | Auth + suspended/banned check, 20/hr rate limit (`aiHub/paymentRateLimit`), idempotency key dedup (`paymentIdempotency/{key}`, blocking in-flight `pending` concurrency with `aborted` and rejecting settled `paid` replays), creates `pending` ledger records before gateway call, posts to SSLCommerz `/gwprocess/v4/api.php`, safely transitions `pending -> processing` inside a transaction (never overwriting an early IPN `paid` status), returns `{ transactionId, checkoutUrl, sessionKey, amount, currency, isSandbox }`. |
| `sslcommerzIpn` | `onRequest` (`POST`) | Verifies `store_id`, `tran_id`, and IPN `currency`, deduplicates settled `paid` IPNs (`200 alreadyProcessed: true`), handles `FAILED`/`EXPIRED`/`CANCELLED` safely without granting access, validates `VALID`/`VALIDATED` via `validationserverAPI.php` with strict `gatewayTranId === tranId`, atomically settles ledger & product entitlement via `applyVerifiedSettlementTx`. |
| `sslcommerzCallback` | `onRequest` (`GET`/`POST`) | Safe informational HTML page for browser `success_url` / `fail_url` / `cancel_url`. Escapes `tran_id` and performs zero database mutations. |
| `getPaymentTransactionStatus` | `onCall` | Allows transaction owner (or non-suspended, non-banned admin/mod) to inspect canonical backend status (`pending`, `processing`, `paid`, `failed`, `cancelled`, `refunded`). |
| `processPaymentRefund` | `onCall` (Admin only) | Validates `paid -> refunded` transition, calls SSLCommerz merchant refund API (`merchantTransIDvalidationAPI.php`) when `bankTranId` exists, hoists all transaction reads before writes, downgrades Pro subscription (when matching `lastTransactionId`) or marks `assistance_requests` / `mentor_bookings` as `refunded`, and logs audit trail. |
| `verifySslCommerzPayment`, `confirmAssistancePayment`, `confirmMentorBookingPayment` | `onCall` | Direct `val_id` + `tran_id` validation callables now unified onto `applyVerifiedSettlementTx` ledger settlement. |

---

## 4. Payment State Machine

Allowed states (`PAYMENT_STATES`) on `payment_transactions/{tranId}`:
- `pending` -> `processing` | `paid` | `failed` | `cancelled`
- `processing` -> `paid` | `failed` | `cancelled`
- `paid` -> `refunded` (duplicate `paid` IPNs return `alreadyProcessed: true` idempotently)
- `failed`, `cancelled`, `refunded` -> **terminal states** (all further transitions rejected with `failed-precondition` / HTTP `409`)

Firestore Security Rules ([backend/firebase/firestore.rules](file:///d:/ScholarBird-Scholarship-Finder-App-main/ScholarBird-Scholarship-Finder-App-main/backend/firebase/firestore.rules)) lock `payment_transactions/{tranId}` (`allow read` owner/admin, `allow write: if false`), `users/{uid}/payments/{id}` (`allow read` owner/admin, `allow write: if false`), and `users/{uid}/paymentIdempotency/{key}` (`allow write: if false`).

---

## 5. Cross-Platform Client & Config Flow

- `ServerSslCommerzPaymentGateway` ([firebase_monetization_repository.dart](file:///d:/ScholarBird-Scholarship-Finder-App-main/ScholarBird-Scholarship-Finder-App-main/packages/data/lib/repositories/firebase_monetization_repository.dart)) is wired into `ScholarBirdDependencies.paymentGateway` via `ScholarBirdDependenciesFactory` for Mobile, Web, and Desktop.
- Shared dialog [runSslCommerzCheckoutFlow](file:///d:/ScholarBird-Scholarship-Finder-App-main/ScholarBird-Scholarship-Finder-App-main/packages/presentation/lib/subscription/payment_checkout_dialog.dart) sends a default per-order `idempotencyKey`, validates `https` URIs before launching via `url_launcher`, handles Web popup / OS launch exceptions with an **"Open Checkout"** + clipboard fallback, and polls `getPaymentTransactionStatus` without trusting redirect URLs:
  - [SubscriptionUpgradeView](file:///d:/ScholarBird-Scholarship-Finder-App-main/ScholarBird-Scholarship-Finder-App-main/packages/presentation/lib/subscription/subscription_views.dart) (keeps demo upgrade disabled in production)
  - [AssistanceRequestsView](file:///d:/ScholarBird-Scholarship-Finder-App-main/ScholarBird-Scholarship-Finder-App-main/packages/presentation/lib/subscription/assistance_views.dart) (`_payingRequestId` double-tap guard)
  - [MentorMarketplaceView / MentorDetailView](file:///d:/ScholarBird-Scholarship-Finder-App-main/ScholarBird-Scholarship-Finder-App-main/packages/presentation/lib/mentor/mentor_views.dart) (`_bookingPackageId` double-tap guard & cached `_packagesFuture`)
- [AndroidManifest.xml](file:///d:/ScholarBird-Scholarship-Finder-App-main/ScholarBird-Scholarship-Finder-App-main/apps/mobile/android/app/src/main/AndroidManifest.xml) includes the Android 11+ `<queries>` `ACTION_VIEW` (`https`) intent filter required for external gateway checkout launches.
- Non-secret runtime configuration defaults live in [backend/firebase/functions/.env.example](file:///d:/ScholarBird-Scholarship-Finder-App-main/ScholarBird-Scholarship-Finder-App-main/backend/firebase/functions/.env.example).

---

## 6. Reconciliation & Rollback Strategy

- **Daily Reconciliation:** Export `payment_transactions` filtered by `status == 'processing'` older than 1 hour and compare against SSLCommerz Merchant Panel transaction reports (`tran_id`); verify unnotified settlements or mark expired sessions `failed`. Check `users/{uid}/payments/*` parity with `payment_transactions/*`.
- **Safe Rollback:**
  1. Emergency kill switch for checkout issues: set `SSLCOMMERZ_IS_SANDBOX` or deploy previous `functions` revision via `firebase deploy --only functions` / Cloud Run traffic split while keeping `ALLOW_DEMO_UPGRADES=false`.
  2. Never loosen `firestore.rules` on `payment_transactions`, `payments`, or `users` subscription fields during incident response.
