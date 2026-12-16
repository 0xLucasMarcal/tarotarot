# API Specification — V1

> Status: **M0 specification**  
> Base URL: `https://<project-ref>.supabase.co`  
> Functions prefix: `/functions/v1`  
> PostgREST prefix: `/rest/v1`

All user-facing endpoints require:

```http
apikey: <SUPABASE_ANON_KEY>
Authorization: Bearer <SUPABASE_USER_JWT>
Content-Type: application/json
```

The anon key is public client configuration protected by RLS; the service-role key is server-only and never appears in the app.

## 1. Conventions

### 1.1 Error envelope

All Edge Function errors use the same JSON shape:

```json
{
  "error": {
    "code": "insufficient_credits",
    "message": "Not enough credits for this reading.",
    "details": { "required": 2, "balance": 1 },
    "request_id": "req_01J..."
  }
}
```

- `code` is stable and machine-readable. The iOS app maps codes to localized strings from the String Catalog; `message` is an English developer/support message never shown raw where a localized string exists.
- `request_id` is a server log correlation ID (also returned in the `X-Request-Id` response header).

### 1.2 Common HTTP statuses and error codes

| HTTP | `code` | Meaning |
| --- | --- | --- |
| 400 | `validation_error` | Request body/params failed schema or domain validation; `details` lists field issues |
| 401 | `unauthorized` | Missing/invalid/expired JWT |
| 403 | `forbidden` | Authenticated but not allowed (rare; e.g. account disabled) |
| 404 | `not_found` | Resource does not exist or is not visible to the user |
| 409 | `conflict` (or endpoint-specific code below) | State conflict |
| 413 | `payload_too_large` | Body exceeds size limit (e.g. question > 500 chars / oversized JWS) |
| 422 | `unprocessable` (or endpoint-specific code) | Well-formed but semantically rejected |
| 429 | `rate_limited` | Too many requests; `Retry-After` header in seconds |
| 500 | `internal_error` | Unexpected server failure; safe to retry later |
| 502/503 | `ai_unavailable`, `apple_verification_failed`, `service_unavailable` | Upstream dependency failure; retryable according to `retryable` hint in `details` |

Standard headers: `X-Request-Id`, `Retry-After` on 429/503.

### 1.3 Idempotency summary

| Operation | Idempotency key | Replay behavior |
| --- | --- | --- |
| Generate reading | `request_id` (client UUID, body) | Same `request_id` returns completed reading (200), 409 if pending/failed |
| Purchase verification | `transaction_id` (from verified Apple JWS) | Same transaction returns 200 with `already_processed: true`, no double grant |
| Apple refund webhook | `refund:{transaction_id}` ledger key | Duplicate notifications are no-ops, 200 |
| Referral reward | `referral:{referral_id}:reward` ledger key | Reward applied at most once per referral |
| Referral claim | `referred_user_id` unique | Same code replay returns existing pending referral |
| Ledger mutations | `UNIQUE(user_id, idempotency_key)` | RPC returns existing entry with `applied: false` |

## 2. Authentication (Supabase Auth)

Sign in with Apple is handled through Supabase Auth, not a custom Edge Function.

1. iOS requests an Apple identity token with `ASAuthorizationAppleIDProvider` using a random raw nonce; it sends the SHA-256 nonce to Apple.
2. iOS calls the Supabase Swift SDK:

```swift
try await supabase.auth.signInWithIdToken(
    credentials: .init(provider: .apple, idToken: appleIDToken, nonce: rawNonce)
)
```

3. Supabase validates the Apple identity token against Apple's public keys, creates/links the user, returns a session with access/refresh JWTs.
4. The `handle_new_user` trigger creates profile, balance, welcome bonus (+2), notification preferences and a referral code for the new user.
5. Immediately after first sign-in, iOS sends the Apple `authorizationCode` to `POST /functions/v1/apple-credential` (M2) so the backend can exchange and store the Apple refresh token for account-deletion revocation. Best-effort retry; failure does not block sign-in.
6. Session refresh and logout are handled by the Supabase Swift SDK. Logout clears local state and deactivates the APNs token (`register-device` with `active:false`, best effort).

## 3. Read access via PostgREST (RLS-protected)

All queries are automatically scoped by Row Level Security to `auth.uid()`. Filters below are illustrative; the server still enforces ownership.

### 3.1 Profile

```http
GET /rest/v1/profiles?select=id,display_name,locale,timezone,reversals_enabled,created_at,credit_balances(balance)
```

```http
PATCH /rest/v1/profiles?id=eq.<user_id>
Content-Type: application/json
Prefer: return=representation

{ "display_name": "Luna", "locale": "pt-BR", "timezone": "America/Sao_Paulo", "reversals_enabled": true }
```

Only `display_name`, `locale`, `timezone`, `reversals_enabled` are intended for client updates; credit balance is in a separate read-only table.

### 3.2 History

List (page with `Range: 0-19`, next `Range: 20-39`, or `limit`/`offset`):

```http
GET /rest/v1/readings?select=id,spread,title,summary,credits_charged,locale,created_at,reading_cards(card_id,position,position_label,orientation)&status=eq.completed&order=created_at.desc&limit=20
```

Detail:

```http
GET /rest/v1/readings?id=eq.<reading_id>&select=id,spread,question,locale,title,summary,cards:reading_cards(card_id,position,position_label,orientation,interpretation),synthesis,reflection_question,closing,credits_charged,created_at
```

Delete (own reading; cascades `reading_cards`; ledger entries remain):

```http
DELETE /rest/v1/readings?id=eq.<reading_id>
```

Returns `204 No Content`. Deleting a reading never refunds credits.

### 3.3 Credit ledger

```http
GET /rest/v1/credit_ledger?select=id,delta,source,reference_id,balance_after,created_at&order=created_at.desc&limit=50
```

Read-only for users.

### 3.4 Purchases

```http
GET /rest/v1/purchases?select=id,product_id,transaction_id,credits_granted,status,verified_at,refunded_at&order=verified_at.desc
```

### 3.5 Referrals

```http
GET /rest/v1/referral_codes?select=code,created_at
```

```http
GET /rest/v1/referrals?select=id,status,rejection_reason,created_at,qualified_at,rewarded_at&order=created_at.desc
```

### 3.6 Notification preferences

```http
GET /rest/v1/notification_preferences?select=notifications_authorized,daily_card_enabled,reading_reminder_enabled,referral_rewards_enabled,marketing_enabled,preferred_hour,preferred_daypart,updated_at
```

```http
PATCH /rest/v1/notification_preferences?user_id=eq.<user_id>
Prefer: return=representation

{
  "notifications_authorized": true,
  "daily_card_enabled": true,
  "reading_reminder_enabled": false,
  "referral_rewards_enabled": true,
  "marketing_enabled": false,
  "preferred_hour": 9,
  "preferred_daypart": "morning"
}
```

Default after sign-up: all category toggles off except `referral_rewards_enabled` (true), `notifications_authorized` (false until OS permission granted). `preferred_hour` 0–23; `preferred_daypart` is `morning` (6–11), `afternoon` (12–17), or `evening` (18–22) and must be consistent with the hour bucket.

## 4. Edge Function: `POST /functions/v1/generate-reading`

Generates and saves a tarot reading, charging credits exactly once for paid spreads. Minimum milestone: M4 (mock provider) / M5 (credits).

### Request

Validate against [`schemas/generate-reading-request.schema.json`](./schemas/generate-reading-request.schema.json). Example (3-card):

```json
{
  "request_id": "3f1c9e9a-6a0e-4e62-9f0e-6d2f8a3b5c77",
  "spread": "three_card",
  "question": "What can help me approach this transition with more balance?",
  "locale": "en",
  "cards": [
    { "position": 0, "card_id": "major-09-hermit", "orientation": "upright" },
    { "position": 1, "card_id": "major-16-tower", "orientation": "reversed" },
    { "position": 2, "card_id": "major-17-star", "orientation": "upright" }
  ]
}
```

Optional headers for App Attest risk signal (M5.5; best effort): `X-App-Attest-Key-Id`, `X-App-Attest-Assertion`.

Server-side additional validation:
- JWT valid; profile exists.
- `spread`/`cards` count match; positions contiguous from 0; card IDs exist in the v1 deck (`docs/deck.md`); no duplicate card IDs.
- If `profiles.reversals_enabled` is false, no card may be `reversed`.
- `daily`: `question` absent/null; check daily entitlement in user's timezone; 409 `daily_already_claimed` if an existing non-failed daily reading matches `local_date`.
- `question` trimmed, ≤ 500 chars.
- Rate limits: e.g. 6 requests/minute and 30/hour/user.

### Responses

**200 OK — new or replayed completed reading**

```json
{
  "reading": {
    "id": "8d0b8a0e-2a54-4a6f-9d9e-0a6f0f3d1c22",
    "spread": "three_card",
    "question": "What can help me approach this transition with more balance?",
    "locale": "en",
    "title": "A gentler way through change",
    "summary": "Short overview of the reading's theme...",
    "cards": [
      {
        "position": 0,
        "position_label": "Past",
        "card_id": "major-09-hermit",
        "card": "The Hermit",
        "orientation": "upright",
        "interpretation": "Card interpretation in the request locale..."
      },
      {
        "position": 1,
        "position_label": "Present",
        "card_id": "major-16-tower",
        "card": "The Tower",
        "orientation": "reversed",
        "interpretation": "..."
      },
      {
        "position": 2,
        "position_label": "Future",
        "card_id": "major-17-star",
        "card": "The Star",
        "orientation": "upright",
        "interpretation": "..."
      }
    ],
    "synthesis": "...",
    "reflection_question": "...",
    "closing": "...",
    "credits_charged": 2,
    "created_at": "2026-12-15T18:04:12.123Z"
  },
  "balance": 0,
  "replayed": false
}
```

- On replay of the same `request_id` with a completed reading: same shape with `"replayed": true`, no new charge, balance is current balance.
- `cards` are returned in position order; `card` is the localized display name for the request locale; prose is plain text.

**Error responses**

| HTTP | `code` | When / details |
| --- | --- | --- |
| 400 | `validation_error` | Schema/deck/orientation/reversal/question errors; `details.issues[]` |
| 401 | `unauthorized` | Missing/invalid JWT |
| 402 | `insufficient_credits` | `details: { required, balance }`; no reading created; app opens Credit Store |
| 409 | `daily_already_claimed` | Today's free daily reading already exists/pending; `details: { next_reset_at }` |
| 409 | `request_in_progress` | Same `request_id` still pending; `Retry-After: 5` |
| 409 | `request_failed` | Same `request_id` previously failed; client must generate a new UUID |
| 429 | `rate_limited` | `Retry-After` |
| 502 | `ai_generation_failed` | Kimi unreachable/invalid after retries; reservation reversed exactly once; `details: { retryable: true }` |
| 503 | `service_unavailable` | Transient backend dependency; reservation reversed if created |

**Failure semantics:**
- Debit is reserved before the Kimi call with ledger key `reading:{reading_id}:charge`; if generation fails for any reason, a `failed_refund` entry `reading:{reading_id}:refund` restores credits exactly once and the reading is marked `failed`.
- A completed reading's response returned twice (client retry) is safe and does not recharge.
- If the client disconnects mid-generation, the server continues to completion/failure and persisted status determines later behavior; a retry with the same `request_id` resolves to completed/`request_in_progress`/`request_failed`.

## 5. Edge Function: `POST /functions/v1/verify-purchase`

Verifies a StoreKit 2 signed transaction and grants credits exactly once.

### Request

```json
{
  "signed_transaction": "<jwsRepresentation from StoreKit VerificationResult<Transaction>.verified>"
}
```

The app sets `appAccountToken` to its Supabase user UUID in `Product.PurchaseOption.appAccountToken(userID)` when purchasing, so the server can require `appAccountToken == user.id`.

### Server verification steps

1. JWT → `user_id`.
2. Verify JWS signature chain with Apple root certificates; decode `JWSTransactionDecodedPayload`.
3. Validate `bundleId == APPLE_BUNDLE_ID`, `productId ∈ {credits.small, credits.medium, credits.large}`, `environment ∈ {Production, Sandbox}`, `transactionId`/`originalTransactionId` present, `appAccountToken == user_id`.
4. Optionally / as defense-in-depth call App Store Server API `Get Transaction Info` for the transaction ID.
5. Grant using `purchases.transaction_id` unique + ledger key `purchase:{transaction_id}` in one transaction.

### Responses

**200 OK — new purchase:**

```json
{
  "transaction_id": "2000000123456789",
  "product_id": "credits.medium",
  "credits_granted": 30,
  "already_processed": false,
  "balance": 32
}
```

**200 OK — replay (already granted to this user):**

```json
{
  "transaction_id": "2000000123456789",
  "product_id": "credits.medium",
  "credits_granted": 0,
  "already_processed": true,
  "balance": 32
}
```

**Errors**

| HTTP | `code` | Notes |
| --- | --- | --- |
| 400 | `validation_error` | Missing/oversized `signed_transaction` |
| 400 | `invalid_transaction` | JWS signature/chain invalid or malformed payload |
| 409 | `transaction_bound_to_other_account` | Transaction already belongs to another user; audit alert, no grant |
| 422 | `product_unknown` | Product not in server catalogue |
| 422 | `transaction_mismatch` | Bundle ID/env/appAccountToken mismatch |
| 429 | `rate_limited` | Rate limit (e.g. 20/hour/user) |
| 503 | `apple_verification_failed` | Apple verification service temporarily unavailable; retryable |

The app calls `transaction.finish()` only after a 200 response. If the call fails transiently, the transaction stays unfinished and is retried on next launch via `Transaction.updates`/`Transaction.unfinished`.

## 6. Edge Function: `POST /functions/v1/apple-webhook`

Receives **App Store Server Notifications V2** configured in App Store Connect. No user JWT; authenticates via Apple's signed payload.

### Request (from Apple)

```json
{ "signedPayload": "<JWS from Apple>" }
```

### Server steps

1. Verify `signedPayload` JWS chain and decode `responseBodyV2DecodedPayload`.
2. Read `notificationType` and signed transaction info (`transactionId`, `originalTransactionId`, `productId`, `revocationDate`).
3. On `REFUND` (and `REVOKE` where relevant for consumables): locate `purchases` by `transaction_id` (fallback `original_transaction_id`), mark `refunded` with `refunded_at`, apply `apply_credit_change(-credits_granted, source='apple_refund', reference_id=transaction_id, idempotency_key='refund:{transaction_id}', allow_negative=true)`, audit log.
4. On `CONSUMPTION_REQUEST`: optionally respond via App Store Server API consumption endpoint in a later iteration; log and ignore for V1.
5. Store minimal notification metadata (type, transaction id, received_at) in audit events/logs (no secrets).

### Responses

- `200 OK { "ok": true }` for processed, duplicate, or intentionally ignored notification types.
- `400` / `401` for invalid signature/malformed body (Apple will retry).
- `500` for transient processing failure (Apple retries with backoff).

## 7. Edge Function: `POST /functions/v1/claim-referral`

Attaches a referral code to a newly created account. Reward is never granted here.

### Request

```json
{ "code": "LUNA7K" }
```

Code is trimmed and uppercased; format `^[ABCDEFGHJKLMNPQRSTUVWXYZ23456789]{6}$`.

### Eligibility checks (server)

- Account age ≤ 72 hours (`REFERRAL_CLAIM_WINDOW_HOURS`) and no completed AI reading yet.
- Code exists and belongs to an active user.
- Not the claiming user's own code.
- No existing referral row for this referred user (one referrer max).
- Referrer has fewer than 5 `rewarded`/`qualified` referrals in the current UTC month at claim time (re-checked at reward time).
- Rate limits: 5 attempts/hour/user and 20/hour/IP hash.

### Responses

**201 Created (new pending referral):**

```json
{
  "referral": {
    "id": "b1f5e8a2-4e6c-4f0e-9d9a-2f6c7b8a1d33",
    "status": "pending",
    "code": "LUNA7K",
    "created_at": "2026-12-15T18:10:00.000Z"
  }
}
```

**200 OK (idempotent replay with the same code):** same shape, existing pending/qualified/rewarded referral for that code. A rewarded referral (if claim retried after qualification) is returned as-is; no new reward.

**Errors**

| HTTP | `code` | Notes |
| --- | --- | --- |
| 400 | `validation_error` | Malformed code |
| 404 | `invalid_code` | Unknown/inactive code (generic message to limit enumeration) |
| 409 | `self_referral_not_allowed` | Claiming own code |
| 409 | `referral_already_claimed` | Different code already attached to this account |
| 409 | `referral_not_eligible` | `details.reason`: `window_closed` \| `already_read` \| `monthly_cap` \| `referrer_inactive` |
| 429 | `rate_limited` | Rate limit |

### Reward trigger (no client call)

When the referred user completes their first successful `one_card` or `three_card` reading, the backend transitions `pending → qualified → rewarded` and appends `+3` to the referrer's ledger (`referral_reward`, idempotency key `referral:{referral_id}:reward`). If any step fails after qualification, the scheduled `maintenance` job retries from `qualified`. Referral reward push is sent by `send-notifications` (dedupe key `referral_reward:{referral_id}`).

## 8. Edge Function: `POST /functions/v1/apple-credential`

Stores the Apple refresh token (exchanged from the Sign in with Apple `authorizationCode`) so account deletion can revoke Apple credentials. Internal, server-only table; added in M2.

### Request (user JWT)

```json
{ "authorization_code": "<authorizationCode from ASAuthorizationAppleIDCredential>" }
```

Server exchanges the code at `https://appleid.apple.com/auth/token` using the Sign in with Apple client secret (derived from the SIWA `.p8` key: `APPLE_SIWA_CLIENT_ID`, `APPLE_SIWA_TEAM_ID`, `APPLE_SIWA_KEY_ID`, `APPLE_SIWA_PRIVATE_KEY`), stores the refresh token server-side (`apple_credentials`, service-role only), and returns `200 { "stored": true }`. Errors: `400 validation_error`, `502 apple_exchange_failed` (app may retry; does not block sign-in).

## 9. Edge Function: `POST /functions/v1/register-device`

Registers or updates an APNs device token, timezone and notification preferences.

### Request (user JWT)

```json
{
  "token": "a1b2c3...64-byte-hex-apns-token",
  "device_id": "5c2d1e0b-8b2a-4a7d-9f4e-0b0f4b5c6d7e",
  "environment": "sandbox",
  "timezone": "America/Sao_Paulo",
  "active": true,
  "preferences": {
    "notifications_authorized": true,
    "daily_card_enabled": true,
    "reading_reminder_enabled": false,
    "referral_rewards_enabled": true,
    "marketing_enabled": false,
    "preferred_hour": 9,
    "preferred_daypart": "morning"
  }
}
```

- `token`, `device_id`, `environment` required; `active` defaults `true` (set `false` on logout to deactivate).
- `preferences` optional; partial updates allowed.
- Updates `profiles.timezone` when provided.
- Token upsert keyed by `token`; reassigns to current user, updates `last_seen_at`, deactivates stale tokens for the same user + `device_id` if the token changed.

### Response (200)

```json
{
  "registered": true,
  "device_token_id": "e4a2...",
  "preferences": {
    "notifications_authorized": true,
    "daily_card_enabled": true,
    "reading_reminder_enabled": false,
    "referral_rewards_enabled": true,
    "marketing_enabled": false,
    "preferred_hour": 9,
    "preferred_daypart": "morning"
  }
}
```

Errors: `400 validation_error` (bad token/environment/timezone/preferences), `401`, `429 rate_limited`.

## 10. Edge Function: `POST /functions/v1/delete-account`

Deletes the authenticated user's account and related data, revoking Apple credentials.

### Request (user JWT)

```json
{ "confirm": "DELETE" }
```

### Server steps

1. Verify JWT and `confirm == "DELETE"`.
2. If `apple_credentials` has a refresh token: revoke at Apple `https://appleid.apple.com/auth/revoke`; if Apple transiently fails, return `503 apple_revocation_failed` (retryable) without deleting so no unrevoked credential is orphaned.
3. Delete the Supabase Auth user via admin API → cascades `profiles` and all user-owned rows (`readings`, `reading_cards`, `credit_ledger`, `credit_balances`, `purchases`, `device_tokens`, `notification_preferences`, `referral_codes`, `referrals`, `apple_credentials`). Credentials/APNs tokens are thus removed. Write a final anonymized audit event (`account_deleted`, no PII) that survives (`user_id = null`).
4. Return `200 { "deleted": true }`.

Errors: `400 validation_error` (missing confirm), `401`, `429`, `503 apple_revocation_failed` / `service_unavailable`.

Deletion is immediate and irreversible; the app clears local session/cache and returns to onboarding.

## 11. Internal scheduled functions (Cron only)

These are not called by the iOS app. They require `Authorization: Bearer <CRON_SECRET>` and are invoked by Supabase Cron / scheduled functions.

### `POST /functions/v1/send-notifications`

- Event sends: rewarded referrals without `notification_log` dedupe key `referral_reward:{referral_id}` and with `referral_rewards_enabled` + `notifications_authorized` true.
- Scheduled sends: opted-in users whose local time in `profiles.timezone` matches `preferred_hour` for `daily_card` (suppressed if daily reading already completed/claimed today) or `reading_reminder`, with `notification_log` unique dedupe key `{category}:{user_id}:{local_date}`.
- Sends via APNs token-based HTTP/2 auth, deactivates tokens on 410/BadDeviceToken, logs result.
- Response: `200 { "scanned": 12, "sent": 10, "skipped": 2, "failed": 0 }`.

### `POST /functions/v1/maintenance`

- Fails pending readings older than 24h and appends `failed_refund` reversal exactly once (`reading:{id}:refund`).
- Retries `qualified` referrals lacking a reward ledger entry (idempotent `referral:{id}:reward`).
- Cleans up expired pending purchases if any, stale rate-limit rows, etc.
- Response summary counts.

## 12. Rate limits (V1 defaults, server-enforced)

| Endpoint | Limit |
| --- | --- |
| `generate-reading` | 6/min and 30/hour per user (includes free daily) |
| `verify-purchase` | 20/hour per user |
| `claim-referral` | 5/hour per user and 20/hour per IP hash |
| `register-device` | 30/hour per user |
| `delete-account` | 5/hour per user |
| `apple-credential` | 10/hour per user |

Implementation: Postgres-backed fixed/sliding window counters keyed by user ID / hashed IP; return `429` with `Retry-After`. Limits are configurable via environment/constants and tunable after beta telemetry.

## 13. Request/response schema files

- `docs/schemas/generate-reading-request.schema.json` — Edge request body for `generate-reading`.
- `docs/schemas/reading-output.schema.json` — strict Kimi structured output schema (backend validates and maps `reflectionQuestion` → `readings.reflection_question`).

Additional schemas will be added alongside implementation in M4–M6 (error envelope, purchase request, register-device) and exercised by contract tests.
