# ScholarBird — SSLCommerz Sandbox & Production Operator Guide

**Target Firebase Project:** `scholarbird-6b7f3`  
**Audience:** Release Engineer / Billing Administrator  
**Important:** Never commit store passwords, transaction secrets, or card data to Git, docs, or Flutter build files.

---

## 1. SSLCommerz Merchant Portal Setup (Sandbox & Live)

1. **Sandbox Account Registration:** Create/access your SSLCommerz Sandbox Merchant account at `https://developer.sslcommerz.com/registration/`. Obtain only your Sandbox `Store ID` and `Store Password`.
2. **Callback & IPN URLs:** Configure the Cloud Functions v2 HTTP endpoints in Merchant Panel (or dynamically passed per session by `createPaymentSession`):
   - **IPN URL (`ipn_url`):** `https://us-central1-scholarbird-6b7f3.cloudfunctions.net/sslcommerzIpn`
   - **Success URL (`success_url`):** `https://us-central1-scholarbird-6b7f3.cloudfunctions.net/sslcommerzCallback?mode=success`
   - **Fail URL (`fail_url`):** `https://us-central1-scholarbird-6b7f3.cloudfunctions.net/sslcommerzCallback?mode=fail`
   - **Cancel URL (`cancel_url`):** `https://us-central1-scholarbird-6b7f3.cloudfunctions.net/sslcommerzCallback?mode=cancel`
3. **Production Cutoff (`ISSUE-004`):** When moving from Sandbox to Live SSLCommerz (`securepay.sslcommerz.com`), replace secrets and set `SSLCOMMERZ_IS_SANDBOX=false` + `ALLOW_DEMO_UPGRADES=false`.

---

## 2. Secret & Runtime Flag Provisioning (Prefer Dedicated Staging Project First)

```powershell
# Add an isolated staging Firebase project alias without overwriting production default:
firebase use --add  # alias: staging -> <STAGING_FIREBASE_PROJECT_ID>

# Validate deployment preflight safely (blocks staging operations if pointing at scholarbird-6b7f3):
python scripts/firebase_preflight.py --env staging --project <STAGING_FIREBASE_PROJECT_ID> --preflight-only

# Provision Sandbox Credentials in GCP Secret Manager on the staging project:
firebase use <STAGING_FIREBASE_PROJECT_ID>
firebase functions:secrets:set SSLCOMMERZ_STORE_ID
firebase functions:secrets:set SSLCOMMERZ_STORE_PASSWORD

# Staging Sandbox QA environment settings (gitignored .env.<STAGING_ID> or Cloud Run env vars):
# SSLCOMMERZ_IS_SANDBOX=true
# ALLOW_DEMO_UPGRADES=false

# Live Production environment settings (`scholarbird-6b7f3`, live merchant keys only):
# SSLCOMMERZ_IS_SANDBOX=false
# ALLOW_DEMO_UPGRADES=false
```

*(Optionally set `SSLCOMMERZ_CALLBACK_BASE_URL` if exposing functions through a custom domain or ngrok tunnel during staging IPN verification.)*

---

## 3. Reproducible 13-Scenario End-to-End Sandbox Verification Matrix (`BLOCKED Locally Until Credentials Provisioned`)

1. Deploy staging Rules & Functions via preflight guard (`python scripts/firebase_preflight.py --env staging --project <STAGING_FIREBASE_PROJECT_ID> --deploy --confirm-project <STAGING_FIREBASE_PROJECT_ID>`) only after explicit deployment approval (or route local Functions Emulator through a public HTTPS tunnel via `SSLCOMMERZ_CALLBACK_BASE_URL` so SSLCommerz Sandbox can reach `sslcommerzIpn`).

Execute and verify all **13 reproducible scenarios** (Automated mocked equivalents already pass in [security.test.js](file:///d:/ScholarBird-Scholarship-Finder-App-main/ScholarBird-Scholarship-Finder-App-main/backend/firebase/functions/security.test.js); live Sandbox runs remain **BLOCKED** pending merchant credentials):

| # | Scenario | Action / Trigger | Expected Verified Backend Outcome | Live Sandbox Status |
| --- | --- | --- | --- | --- |
| 1 | **Pro Membership Purchase** | Open `SubscriptionUpgradeView` -> tap `Pay with SSLCommerz` (`pro_monthly` / `pro_six_months`) -> complete Sandbox Success | `payment_transactions/{tranId}.status == 'paid'`, `users/{uid}.subscriptionStatus == 'premium'`, `premium == true`, `subscriptionExpiry` set | **BLOCKED** |
| 2 | **Pro Membership Renewal** | While active Pro, purchase `pro_monthly` via SSLCommerz Sandbox -> complete Success | `subscriptionExpiry` extends cleanly beyond existing expiry (`existingExpiry + 30d`), no lost remaining days | **BLOCKED** |
| 3 | **Application Assistance Purchase** | Create order in `AssistanceRequestsView` -> tap `Pay Now` -> complete Sandbox Success | `assistance_requests/{id}.status == 'paid'`, `paymentProvider == 'sslcommerz'`, server amount enforced | **BLOCKED** |
| 4 | **Mentor Booking Payment** | Book package in `MentorMarketplaceView` -> tap `Pay` -> complete Sandbox Success | `mentor_bookings/{id}.status == 'confirmed'`, `commissionRate == 0.15`, `platformFee == 15%`, `mentorPayout == 85%` | **BLOCKED** |
| 5 | **Failed Payment** | In Sandbox checkout, select Bank/Card Failure -> wait for `FAILED` IPN + `sslcommerzCallback?mode=fail` | `payment_transactions/{tranId}.status == 'failed'`; Pro/Assistance/Booking remains inactive | **BLOCKED** |
| 6 | **Cancelled Payment** | In Sandbox checkout, click Cancel -> wait for `CANCELLED` IPN + `sslcommerzCallback?mode=cancel` | `payment_transactions/{tranId}.status == 'cancelled'`; Pro/Assistance/Booking remains inactive | **BLOCKED** |
| 7 | **Duplicate IPN** | Replay identical `VALID` POST payload to `sslcommerzIpn` for a settled `tran_id` | HTTP `200 { ok: true, alreadyProcessed: true }`; zero duplicate receipts or expiry extensions | **BLOCKED** |
| 8 | **Invalid Transaction ID** | POST IPN with unknown `tran_id` or call `createPaymentSession` with `../bad` | HTTP `404` on unknown IPN `tran_id`; `invalid-argument` on path traversal `referenceId` | **BLOCKED** |
| 9 | **Amount Mismatch** | Call `createPaymentSession` with tampered `amount: 1`, or replay IPN where gateway `amount != order.amount` | `invalid-argument` at session init; HTTP `400` / validator rejection at IPN | **BLOCKED** |
| 10 | **Currency Mismatch** | Send `currency: 'USD'` for BDT plan (`pro_monthly`) or mismatched `currency` in IPN | `invalid-argument` at session init; HTTP `400` at IPN; no activation | **BLOCKED** |
| 11 | **Invalid Validation Response** | Trigger IPN while `store_id` mismatches or validator returns `INVALID_TRANSACTION` / missing `tran_id` | HTTP `403` (`merchant mismatch` / `tran_id mismatch`) or `400`; ledger never becomes `paid` | **BLOCKED** |
| 12 | **Refund Processing** | Call `processPaymentRefund` as Admin on settled `tranId` | Gateway refund API invoked (`merchantTransIDvalidationAPI.php`), ledger -> `refunded`, Pro downgraded / order `refunded` | **BLOCKED** |
| 13 | **Repeated Checkout With Same Idempotency Key** | Double-tap pay button / call `createPaymentSession` twice with same `idempotencyKey` | Returns `{ replay: true }` with existing `checkoutUrl` (or `aborted` if initial `gwprocess` still in flight); never creates duplicate charge sessions | **BLOCKED** |

Only after all 13 live SSLCommerz sandbox scenarios pass against deployed `sslcommerzIpn` and Sandbox credentials may **ISSUE-004** be marked **RESOLVED** in [SCHOLARBIRD_MASTER_ISSUE_TRACKER.md](file:///d:/ScholarBird-Scholarship-Finder-App-main/ScholarBird-Scholarship-Finder-App-main/docs/SCHOLARBIRD_MASTER_ISSUE_TRACKER.md).
