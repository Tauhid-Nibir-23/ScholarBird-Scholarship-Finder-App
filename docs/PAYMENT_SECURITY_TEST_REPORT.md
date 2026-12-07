# ScholarBird — SSLCommerz Payment Security Test Report

**Project ID:** `scholarbird-6b7f3`  
**Date:** 2026-12-02  
**Distinction:** All gateway HTTP tests below use **mocked SSLCommerz sandbox JSON/form responses** via `global.fetch` and in-memory Firestore/Auth mocks; Firestore rules isolation tests run against the **live local Firestore Emulator**. Live end-to-end SSLCommerz sandbox gateway transactions remain pending manual merchant sandbox credentials.

---

## 1. Automated Security Verification Matrix

| Test Domain | Environment | Expected / Verified Behavior | Status |
| --- | --- | --- | --- |
| Unauthenticated Callables (`createPaymentSession`, `getPaymentTransactionStatus`, `processPaymentRefund`, `verifySslCommerzPayment`, `confirmAssistancePayment`, `confirmMentorBookingPayment`) | Node `security.test.js` (mocked DB) | Rejected with `unauthenticated` | **PASS** |
| Invalid & Suspended Users on `createPaymentSession` | Node `security.test.js` | Missing user -> `not-found`; suspended/banned -> `permission-denied` | **PASS** |
| Client Amount & Currency Manipulation (`amount: 1`, `currency: 'USD'`, bad `referenceId`) | Node `security.test.js` | Rejected with `invalid-argument`; `store_passwd` absent from responses | **PASS** |
| Session Initiation (`pro_membership`, `application_assistance`, `mentor_marketplace`), Idempotency & Mentor Package Price Lock | Node `security.test.js` (mocked `/gwprocess/v4/api.php`) | Creates `pending -> processing` ledger; `idempotencyKey` replays same `tranId` cleanly; `mentor_packages` overrides lower tampered booking price | **PASS** |
| Browser Redirect Callback (`sslcommerzCallback` `?mode=success`) | Node `security.test.js` | Returns `200 text/html`; zero Pro/service entitlement mutation | **PASS** |
| Forged IPN (`store_id` mismatch, unknown `tran_id`, validator `INVALID_TRANSACTION`) | Node `security.test.js` (mocked validator) | Unknown `tran_id` -> `404`; merchant mismatch -> `403`; forged validator -> `400`; user remains `free` | **PASS** |
| Wrong Amount / Wrong Currency Validation | Node `security.test.js` | Validator mismatch rejected (`400`); no entitlement activated | **PASS** |
| Failed & Cancelled IPNs + Illegal Terminal Transitions | Node `security.test.js` | `FAILED`/`CANCELLED` transition ledger cleanly without entitlement; subsequent `failed -> paid` IPN rejected (`>= 400`) | **PASS** |
| Duplicate / Replayed IPN Idempotency | Node `security.test.js` | Duplicate `VALID` IPN returns `200 { alreadyProcessed: true }` without double receipts or expiry extension | **PASS** |
| Entitlement Activation & 15% / 85% Commission | Node `security.test.js` | Free->Pro activated; Pro renewal extends `subscriptionExpiry`; Assistance `pending_payment -> paid`; Mentor booking `confirmed` (`platformFee: 300`, `mentorPayout: 1700` on `2000`) | **PASS** |
| Admin Refund Handling (`processPaymentRefund`) | Node `security.test.js` (mocked refund API) | Non-admin denied (`permission-denied`); Admin transitions `paid -> refunded`, downgrades Pro if `lastTransactionId` matches, sets Assistance & Mentor booking to `refunded` | **PASS** |
| Concurrency Guards, Strict Validator `tran_id`, Suspended Mod Status Lockout & USD Package Currency | Node `security.test.js` (mocked) | In-flight `pending` idempotency throws `aborted`; settled `paid` idempotency rejects replay; fast IPN settling `pending -> paid` is never overwritten back to `processing`; validator missing `tran_id` rejected (`403`); suspended moderator denied on `getPaymentTransactionStatus`; `USD` mentor package enforces matching `USD` currency | **PASS** |
| Firestore Rules Payment Ledger & Idempotency Isolation | Live Firestore Emulator (`firestore.rules.test.js`) | Owner reads own `payment_transactions/*` & `payments/*`; cross-user reads and all client SDK writes to `payment_transactions/*`, `payments/*`, and `paymentIdempotency/*` denied (`7 PERMISSION_DENIED`) | **PASS (`8 / 8`)** |
| Flutter `ServerSslCommerzPaymentGateway` & Production UI | Flutter test (`business_model_and_revenue_test.dart`, `release_configuration_test.dart`, `backend_security_audit_test.dart`) | Gateway uses `createPaymentSession` & `getPaymentTransactionStatus`; `verified` is `false` for `processing`/`failed`; `SubscriptionUpgradeView` shows SSLCommerz button while keeping demo locked in production; Android HTTPS `<queries>` intent & `.env.example` verified | **PASS** |

---

## 2. Live Gateway Verification Status

- **Mocked Sandbox Simulation Tests:** **17 / 17 PASS** (`node --test backend/firebase/functions/security.test.js`).
- **Live SSLCommerz Sandbox Gateway End-to-End Test:** **BLOCKED / NOT RUN** (no live merchant Sandbox Store ID / Store Password or deployed public HTTP IPN endpoint in this offline-from-merchant environment).
