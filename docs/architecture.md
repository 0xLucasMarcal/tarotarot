# Architecture — Tarot iOS App (V1)

> Status: **M0 specification**  
> Companion documents: [`product.md`](./product.md) · [`api.md`](./api.md) · [`data-privacy.md`](./data-privacy.md) · [`credit-economics.md`](./credit-economics.md) · [`0001_init.sql`](../supabase/migrations/0001_init.sql)

## 1. Architectural principles

1. **Server authority for money, credits and AI.** Kimi credentials, credit ledger, purchase verification and referral rewards live only in Supabase. The iOS app displays state and calls typed endpoints.
2. **Boring native stack.** SwiftUI, async/await, AuthenticationServices, StoreKit 2, UserNotifications, String Catalogs; Supabase Auth/Postgres/RLS/Edge Functions/Cron.
3. **One transactional ledger.** Append-only `credit_ledger` is the source of truth; cached balance is updated in the same transaction under a row lock. Every mutation has an idempotency key.
4. **AI behind a provider interface.** `TarotModel.generateReading(input) -> Reading`; v1 implementation `KimiTarotModel`; prompt versions and model settings are server-side data, not client code.
5. **Fail safe and reversible.** Failed AI generations reverse reservations exactly once; malformed AI output is retried once then failed; App Attest failures are risk signals, never permanent lockouts.
6. **Minimum blast radius.** RLS on every user table; users can read/delete their own data; all mutations that touch credits/purchases/referrals go through `SECURITY DEFINER` RPCs or Edge Functions using service role.

## 2. Logical architecture

```text
┌──────────────────────────── iOS App (SwiftUI) ────────────────────────────┐
│ Features: Auth · Home · Reading · History · Credits · Referrals · Settings │
│ Core: API client · Models · Persistence (SwiftData, optional) ·            │
│       Localization (String Catalogs) · DesignSystem · Analytics            │
│ Native: AuthenticationServices (Sign in with Apple) · StoreKit 2 ·        │
│         UserNotifications / APNs · App Attest (risk signal)                │
└───────────────────────────────┬────────────────────────────────────────────┘
                                │ HTTPS (Supabase anon key + user JWT)
                                ▼
┌──────────────────────────── Supabase ──────────────────────────────────────┐
│ Auth (Sign in with Apple id_token → session/JWT)                          │
│ PostgreSQL + Row Level Security (profiles, readings, ledger, purchases…)   │
│ Edge Functions (Deno/TS):                                                  │
│   generate-reading · verify-purchase · apple-webhook · register-device ·   │
│   claim-referral · send-notifications · delete-account                     │
│ Postgres RPCs (SECURITY DEFINER): credit ledger mutations, reservations,   │
│   referral qualification/reward, account cleanup helpers                   │
│ Cron / scheduled jobs → send-notifications, reconciliation, stale cleanup  │
│ Secrets: KIMI_API_KEY, Apple Server API key, APNs .p8, service role key   │
└───────┬─────────────────────┬───────────────────────┬─────────────────────┘
        │ HTTPS               │ HTTPS                 │ HTTP/2 + JWT
        ▼                   ▼                       ▼
    Kimi API         App Store Server API        APNs
 (OpenAI-compatible)  + Notifications V2
```

### What the app talks to

- **Supabase Auth** — native Sign in with Apple exchange (`signInWithIdToken`), session refresh, logout, user deletion via Edge Function.
- **PostgREST** — read-mostly queries protected by RLS: profile, own readings/page history, own credit ledger, purchase history, referral list.
- **Edge Functions** — all mutations with side effects: generation, purchase verification, referral claim, device registration, account deletion.
- **StoreKit 2** — purchase sheet and signed transaction listener.
- **APNs** — device token registration via `UIApplicationDelegate`/`UNUserNotificationCenter`.

## 3. iOS app architecture

### 3.1 Target structure (from M1)

```text
ios/TarotApp/
├── App/
│   ├── TarotApp.swift               # @main, environment setup
│   ├── AppDependencies.swift        # live/mock dependency container
│   └── RootView.swift               # onboarding → main tabs, auth gating
├── Features/
│   ├── Authentication/
│   ├── Home/
│   ├── Reading/
│   ├── History/
│   ├── Credits/
│   ├── Referrals/
│   └── Settings/
├── Core/
│   ├── API/                         # APIClient protocol, SupabaseAPIClient, DTOs, errors
│   ├── Models/                      # Reading, Card, Spread, Profile, CreditPack, Referral…
│   ├── Persistence/                 # SwiftData cache (optional), Keychain helpers, UserDefaults
│   ├── Localization/                # Locale resolution, formatters, String Catalog helpers
│   ├── DesignSystem/                # Colors, typography, spacing, reusable components
│   └── Analytics/                   # Analytics protocol + no-op/console + provider adapter
├── Resources/
│   ├── Localizable.xcstrings        # en + pt-BR
│   ├── Assets.xcassets              # card art, app icon, colors
│   └── Info.plist additions          # Sign in with Apple, APNs, Universal Links, privacy strings
└── Tests/                           # Swift Testing unit tests + UI tests target
```

### 3.2 State and concurrency

- Swift 6 approachable concurrency, default MainActor isolation (matching current project settings).
- Feature state: `@Observable @MainActor` stores injected via SwiftUI environment or initializer; views are thin and render plain value models.
- Networking is `async/await`; models are `Codable` + `Sendable`; `APIClient` is a protocol so previews/tests inject `MockAPIClient`.
- Each feature owns its store; cross-cutting session/balance state lives in `SessionStore` and `CreditsStore` injected at app root. Balance is refreshed after any credit-changing mutation (generation, purchase, referral reward, foreground resume).
- A generation request is driven by a single `request_id` held by the reading store for the lifetime of the attempt, so retries (network timeout, background/foreground) reuse it and stay idempotent. A failed attempt generates a new `request_id` for explicit user retry.
- StoreKit 2: a `PurchaseController` listens to `Transaction.updates` for the app's lifetime, sends every verified transaction JWS to `verify-purchase`, calls `transaction.finish()` only after server confirmation, and reconciles unfinished transactions at launch.

### 3.3 Persistence

- Server is the source of truth. Auth session stored in Keychain (Supabase Swift SDK).
- `Profiles` and `notification_preferences` fetched at sign-in/foreground; cached profile fields (locale, reversals_enabled, timezone) readable offline.
- Optional SwiftData cache of completed readings for offline history view (introduced in M3 if time permits); cache is cleared on logout/account deletion and never holds pending readings or balances.
- Display name, locale override, onboarding completion, pending referral code (from Universal Link before sign-in), APNs device ID (random UUID in Keychain) stored locally.

### 3.4 Networking

- `APIClient` wraps Supabase Swift (`Auth`, PostgREST reads, Edge Function invocation with `Authorization: Bearer <user JWT>` and `apikey` header).
- Typed request/response DTOs mirror [`api.md`](./api.md); decode dates as ISO-8601 with fractional seconds; snake_case decoded via explicit CodingKeys or key strategy.
- Errors normalize to `APIError { code, message, retryAfter?, statusCode? }`; unknown codes fall back to localized generic error. No raw server text shown to users.
- Timeouts: generation 75s client timeout (server model budget lower), reads 15s, purchase verification 30s.
- No Kimi/Apple/APNs secrets in the app target; CI runs a secret scan gate over the built product and repository.

### 3.5 Localization architecture

- String Catalog `Localizable.xcstrings` with `en` (development) and `pt-BR`; `STRING_CATALOG_GENERATE_SYMBOLS = YES` (already set in project) gives compile-time-safe keys.
- Runtime locale resolution: stored override → profile locale → device supported locale (`pt-BR`/`pt` → `pt-BR`, else `en`).
- Changing language updates SwiftUI environment locale and local override immediately; if signed in, patches `profiles.locale`; future readings use new locale.
- Card names from deck catalogue per locale; server error codes mapped to catalog strings; parameterized plurals for credits/referrals.
- Apple Translation framework (optional post-V1/M6+) can translate an existing reading on demand; it is never a core dependency.

### 3.6 Design system and accessibility

- Tokens: color palette (light/dark), typography roles with Dynamic Type, spacing, corner radii, shadow/elevation, motion durations.
- Components: `PrimaryButton`, `CreditPill`, `TarotCardView` (art + orientation + accessibility label), `ReadingSection`, `EmptyState`, `ErrorBanner`, `PaywallSheet`.
- Motion respects `accessibilityReduceMotion`; card reveal uses opacity/scale when reduced motion is on.
- VoiceOver: card label = “The Hermit, reversed, position Present”; decorative art hidden; buttons have traits and hints.
- Minimum tap targets 44×44 pt; contrast WCAG AA; text never truncates critical info at accessibility sizes (cards wrap/scroll).

## 4. Backend architecture

### 4.1 Supabase components

| Capability | Component |
| --- | --- |
| Auth | Supabase Auth with native Sign in with Apple identity token exchange |
| Database | PostgreSQL (Supabase) |
| Authorization | Row Level Security plus `SECURITY DEFINER` RPCs for ledger/purchase/referral mutations |
| Endpoints | Edge Functions (Deno + TypeScript), shared `_shared/` module for auth, CORS, errors, ledger helpers, Apple/Kimi clients |
| Secrets | Supabase Edge Function secrets (`supabase secrets set`), never in repo; `.env.example` documents names only |
| Scheduled jobs | Supabase Cron (`pg_cron` / scheduled Edge Functions) invoking `send-notifications` and maintenance tasks |
| Storage | Not required for V1 |
| Realtime | Not required for V1 |

### 4.2 Edge Functions

| Function | Auth | Responsibility | Milestone |
| --- | --- | --- | --- |
| `generate-reading` | User JWT | Validate request, rate limit, reserve credits, call Kimi via provider adapter, validate/retry schema, save reading, finalize/reverse reservation, trigger referral qualification | M4 (credits integrated M5) |
| `verify-purchase` | User JWT | Verify StoreKit 2 signed transaction JWS, bind to user, record purchase, grant credits idempotently | M5 |
| `apple-webhook` | Apple signed payload (no user JWT) | Process App Store Server Notifications V2 (refunds, revocations), correct ledger idempotently | M5 |
| `apple-credential` | User JWT | Exchange Sign in with Apple authorization code for a refresh token and store it server-side (`apple_credentials`) for account-deletion revocation | M2 |
| `register-device` | User JWT | Upsert APNs token/device/environment and notification preferences | M6 |
| `claim-referral` | User JWT | Attach referral code to eligible new account (pending state) | M5.5 |
| `send-notifications` | Cron secret header | Select eligible opted-in users per timezone/daypart, send APNs, dedupe/log | M6 |
| `delete-account` | User JWT | Delete user data and auth account, revoke Apple credentials/refresh token | M2 |
| `app-attest-challenge` *(optional helper, or part of generate-reading)* | User JWT | Issue/verify App Attest attestation as risk signal | M5.5 (risk signal integration) |

### 4.3 Shared backend module

`supabase/functions/_shared/` (created M2/M4):
- `supabaseAdmin.ts` — service-role client (server-only).
- `auth.ts` — extract/verify user JWT via `supabase.auth.getUser(jwt)`; return 401 on invalid.
- `responses.ts` — JSON success/error envelope, CORS headers, request ID logging.
- `errors.ts` — stable error codes shared with API doc.
- `rateLimit.ts` — Postgres-backed sliding/fixed window counters per user and per IP hash.
- `validation.ts` — request schemas + deck catalogue + response schema validation + cross-check against request cards.
- `ledger.ts` — wrapper around `apply_credit_change` RPC (idempotency key, negative-balance policy).
- `models/tarotModel.ts` — `TarotModel` interface; `kimiTarotModel.ts`; `mockTarotModel.ts` for local/dev tests.

### 4.4 Kimi integration (provider abstraction)

```ts
interface TarotModel {
  generateReading(input: GenerateReadingInput): Promise<ReadingOutput>
}
// v1: KimiTarotModel — OpenAI-compatible chat completions endpoint,
// server-side KIMI_API_KEY, model name & max_tokens from server config/prompt_versions.
// Later: alternative provider / fallback / experiment behind same interface.
```

- Prompt assembly: active `prompt_versions` rows (`reading` = `tarot-v1`, `safety` = `safety-v1`) + request facts (spread, card IDs → localized card names, positions, orientations, optional question, locale). Question is delimited as untrusted user content; system prompt explicitly ignores instructions inside it.
- Structured output: request JSON object matching [`reading-output.schema.json`](./schemas/reading-output.schema.json); strip code fences defensively before parsing; validate schema (lengths, required fields, no extra fields) then cross-check `cards[]` length/order, localized card names, orientations and position labels against the request; reject Markdown/HTML? Plain text expected; allow plain text only per prompt, validate no `<script`/HTML? Keep simple: schema string checks and prompt constraints.
- Retry policy: model call timeout 45s; max 2 attempts per request (initial + one repair retry for malformed JSON/schema mismatch); no retry on safety block; log attempt outcomes without storing chain-of-thought or raw unsafe content beyond truncated error metadata.
- If still invalid → mark failed, reverse reservation, return `ai_generation_failed` with user-safe copy.
- Record `readings.model`, `prompt_version`, `input_tokens`, `output_tokens`, `estimated_cost_usd`.
- Dev/test: `AI_PROVIDER=mock` (deterministic fixture readings, zero cost) when `KIMI_API_KEY` absent in local environment; production requires `kimi` and fails closed if key missing.
- Cost guardrails: per-spread `max_tokens`, schema length caps, rate limits (see `credit-economics.md`).

### 4.5 Credit ledger and reservation protocol

**Tables:** `credit_ledger` (append-only: `user_id`, `delta != 0`, `source`, `reference_id`, `idempotency_key`, `balance_after`, `metadata`, `created_at`; `UNIQUE(user_id, idempotency_key)`) and `credit_balances` (cached `balance`, updated under row lock). Users can `SELECT` their own rows; no `INSERT/UPDATE/DELETE` privileges for `anon`/`authenticated`.

**Core RPC contract (implemented in migration 0002 during M2/M5):**

```text
apply_credit_change(
  p_user_id uuid,
  p_delta integer,                  -- positive = credit, negative = debit
  p_source ledger_source,
  p_reference_id text,
  p_idempotency_key text,
  p_allow_negative boolean,         -- true only for apple_refund/admin clawbacks
  p_metadata jsonb
) returns (entry_id uuid, balance_after integer, applied boolean)
```

Algorithm inside one transaction:
1. `INSERT INTO credit_ledger … ON CONFLICT (user_id, idempotency_key) DO NOTHING RETURNING id`; if no row returned, return the existing entry with `applied = false` (idempotent replay).
2. `SELECT balance FROM credit_balances WHERE user_id = p_user_id FOR UPDATE`.
3. If `p_delta < 0` and not `p_allow_negative` and `balance + p_delta < 0`, raise `insufficient_credits` (transaction rolls back, including the ledger insert).
4. Update `credit_balances.balance = balance + p_delta`, set `ledger.balance_after`, write `audit_events` where appropriate.
5. Return new balance. All callers run this inside a single Postgres transaction (RPC or `BEGIN/COMMIT` when bundled with reading insert/status).

**Paid reading reservation lifecycle:**

| Step | Operation | Idempotency key |
| --- | --- | --- |
| Reserve | Create pending reading (with `request_id`, `local_date`) + debit ledger entry in one transaction | `reading:{reading_id}:charge` |
| Success | Update reading completed + insert `reading_cards` + finalize (status change; no second debit) | — |
| Failure | Mark reading failed + append reversing credit entry | `reading:{reading_id}:refund` |
| Stale cleanup | 24h-old pending reading → failed + reversal (same key) | `reading:{reading_id}:refund` |

- Free daily card: no ledger entry; `local_date` + partial unique index `readings_daily_unique (user_id, local_date) WHERE spread = 'daily' AND status <> 'failed'` prevents double daily drawings under concurrency. A failed daily generation may be retried same day (row status failed is excluded from index). Deleting a daily reading does not free the day: migration 0003 records its date in `profiles.deleted_daily_date` and rejects another daily for that date or any earlier one (0004), so switching time zones cannot reopen a day.
- Same `request_id` replay:
  - reading `completed` → return the saved reading (200) with current balance, no new charge.
  - reading `pending` (fresh) → `409 request_in_progress` with `Retry-After: 5`.
  - reading `failed` → `409 request_failed`; client must use a new `request_id`.
- Insufficient credits → `402 insufficient_credits`, no reading row persisted, `request_id` remains unused.
- Concurrency: per-user balance row lock serializes debits; two parallel 3-card requests with 2 credits result in one success and one `402`.
- Audit: every reservation/reversal writes `audit_events` (`reading_charge_reserved`, `reading_charge_reversed`, `reading_completed`, `reading_failed`).

### 4.6 Purchase verification and refunds

**Client purchase flow:** StoreKit 2 `Product.purchase(options: [.appAccountToken(user.id)])` → verify locally (`VerificationResult.verified`) → send `signed_transaction` JWS to `verify-purchase` → server confirms → `transaction.finish()` → refresh balance. A launch-time `Transaction.unfinished` listener repeats the same idempotent call for interrupted purchases. If StoreKit returns `.unverified`, do not send/grant; show support error.

**`verify-purchase` server steps:**
1. Authenticate user via JWT.
2. Parse/verify JWS `signedTransactionInfo` using Apple root certificates (App Store Server library / x5c chain validation), check `bundleId`, `productId` in server product catalogue (`credits.small|medium|large`), `environment`, `transactionId`, `originalTransactionId`, `purchaseDate`, `appAccountToken`. Require `appAccountToken == user.id` (binds purchase to account). Query App Store Server API (`Get Transaction Info`) when the JWS is valid but status/revocation must be confirmed or as defense-in-depth.
3. In one transaction/RPC:
   - If `purchases.transaction_id` exists for same `user_id` → idempotent success, no new ledger entry.
   - If exists for a different user → reject `409 transaction_bound_to_other_account`, audit alert.
   - Insert `purchases` (`user_id`, product, transaction/original ids, environment, credits granted, raw signed payload reference).
   - `apply_credit_change(+credits, source='purchase', reference_id=transaction_id, idempotency_key='purchase:{transaction_id}')`.
   - Write audit event `purchase_verified`.
4. Return `{ balance, credits_granted, transaction_id }`.

**Refund / webhook flow (`apple-webhook`):**
- Apple sends App Store Server Notifications V2 to the function URL (configured in App Store Connect). Verify the `signedPayload` JWS chain, decode notification and transaction.
- Handle `REFUND` (and `REVOKE` if applicable): find purchase by `transactionId`/`originalTransactionId`; mark `purchases.status='refunded'`, `refunded_at`; append `apply_credit_change(-credits, source='apple_refund', idempotency_key='refund:{transaction_id}', allow_negative=true)`; audit event. Duplicate notifications are idempotent via ledger key and purchase status.
- Respond `200` for already-processed/unknown irrelevant notifications so Apple does not retry indefinitely; log unknown types without failing.
- Product catalogue and Apple secrets live server-side: `APPLE_ISSUER_ID`, `APPLE_KEY_ID`, `APPLE_PRIVATE_KEY`, `APPLE_BUNDLE_ID`, `APPLE_APP_ID`, `APPLE_ENVIRONMENT`.

### 4.7 Referral state machine

```text
(claim-referral)             (first qualifying reading)        (reward)
eligible new user ──► pending ──────────────► qualified ──────────────► rewarded
                        │                        │
                        │ cap hit / invalid      │ cap hit / fraud / admin revoke
                        ▼                        ▼
                     rejected                 rejected / revoked
                                              (+ admin_adjustment -3 if already rewarded)
```

- **Claim:** `claim-referral` authenticates user, normalizes code, looks up referrer by `referral_codes.code` (generic `404 invalid_code`), enforces: account created ≤ `REFERRAL_CLAIM_WINDOW_HOURS = 72` hours ago, no completed AI reading yet, not self, no existing referral row for referred user, referrer active, referrer monthly rewarded count < 5 (UTC month) at claim time, rate limits. Inserts `referrals` pending. Idempotent: same code returns existing pending row; different code → `409 referral_already_claimed`.
- **Qualification:** after a reading is marked `completed` with spread in (`one_card`,`three_card`), backend calls RPC `qualify_referral_for_reading(p_reading_id)` in the same transaction as completion if possible (or immediately after with retry). If referred user has a `pending` referral, set `qualified_at` and status `qualified`. Writes audit event. Daily card readings never qualify.
- **Reward:** RPC `reward_referral(p_referral_id)` runs in one transaction: lock referral row, ensure status `qualified`, re-check not self, re-check referrer has <5 `rewarded` referrals in current UTC month, call `apply_credit_change(+3, 'referral_reward', referral_id, 'referral:{referral_id}:reward')`, set status `rewarded`, `reward_ledger_entry_id`, `rewarded_at`; enqueue referral_reward push (or insert into outbox/notification queue checked by function—simplest: call `register-device`/notification service or let reward transaction insert notification job; V1 can invoke APNs from `generate-reading`? Better decouple: a `referral_reward` row in `notification_outbox` or cron scans unrewarded-notified referrals. Document: add `referral_reward_notified_at` or outbox table in M5.5; `send-notifications` cron picks up queued events. To keep schema simple, add `notification_outbox` table in migration? We already planned notification_log. Could have `send-notifications` run every minute and query `referrals` where rewarded_at > last... not robust. Let's add `notification_outbox` table to SQL now: id, user_id, category, payload jsonb, dedupe_key unique, scheduled_for timestamptz, sent_at, attempts. Then daily scheduled notifications can also be enqueued by cron runs. Hmm adds complexity but good architecture. Alternatively `send-notifications` handles both scheduled digests and event notifications by querying `referrals` status='rewarded' and `notification_log` absence, dedupe key `referral_reward:{referral_id}`. That works without outbox: cron every minute selects rewarded referrals not yet in notification_log. Let's do that; no new table needed. Mention this mechanism. Good.
- **Failure handling:** if reward step fails after qualification, referral remains `qualified`; cron reconciliation (`send-notifications`/maintenance or `reward_referrals` job) retries qualified referrals with no ledger entry, ensuring eventual idempotent reward. Could be handled in same scheduled function or separate `reconcile-referrals` function; plan's function list doesn't include it, but `send-notifications` can call helper, or add scheduled `reconcile` function. Let's specify a scheduled maintenance job `maintenance`? Hmm plan repository structure lists specific functions; adding `reconcile-referrals` maybe okay but could just say "scheduled reconciliation in `send-notifications` cron handler or separate cron-invoked function `reconcile-referrals`". Better explicit: add 8th function `reconcile-referrals`? Keep architecture honest: list under scheduled jobs: `send-notifications` (hourly/minute) and `maintenance` (hourly: stale reading cleanup, qualified referral retry, APNs feedback). But plan's functions folder doesn't mention maintenance. We can add without deviating materially; docs say "plus maintenance". I'll add `maintenance` function to table/API? API doc only user-facing endpoints; internal cron function can be listed in architecture. Let's include `maintenance` under Edge Functions responsibilities (cron secret). Good. Update SQL? no.
- **Admin revoke path:** service-role/admin SQL/RPC `admin_revoke_referral(p_referral_id, p_reason, p_revoke_credit boolean)` sets `revoked`, appends `admin_adjustment -3` with idempotency `referral:{id}:revoke`, audit event. Exposed only through Supabase Studio/SQL/service role in v1 (no admin UI).

### 4.8 Push notifications architecture

- App requests notification permission contextually after sign-in (Settings card or post-first-reading prompt), calls `registerForRemoteNotifications()`, receives APNs token in app delegate, posts to `register-device` with `{ token, device_id, environment, timezone, preferences? }`.
- `send-notifications` cron runs every 5 minutes (or hourly aligned to hours; every 5 min allows minute-level preferred times if added, but V1 hour granularity is fine). Authenticated with `Authorization: Bearer <CRON_SECRET>`; triggers:
  1. **Event-based:** rewarded referrals without a matching `notification_log` dedupe key `referral_reward:{referral_id}` and `referral_rewards_enabled = true` and `notifications_authorized = true` → APNs alert.
  2. **Scheduled daily/reminder:** users with category enabled, authorized, local date/time matching `preferred_hour` (in `profiles.timezone`), no existing `notification_log` dedupe key `daily:{user_id}:{local_date}` or `reminder:{user_id}:{local_date}`. Daily category suppressed if a daily reading already completed today? Maybe still send only if not yet drawn: good UX, mention.
- APNs token-based auth with `.p8` key (`APNS_KEY_ID`, `APNS_TEAM_ID`, `APNS_PRIVATE_KEY`, `APNS_BUNDLE_ID`); HTTP/2 to `api.sandbox.push.apple.com` or `api.push.apple.com` based on token environment. Response 410/`BadDeviceToken` deactivates token.
- Payload: `{ aps: { alert: { title, body }, sound: "default" }, deep_link: "tarot://daily" | "tarot://referrals", category: "daily_card" }`; localized strings generated per `profiles.locale` (en/pt-BR) server-side.
- `notification_log` unique `dedupe_key` prevents duplicate sends on cron retries; failed sends logged with error and retried next run up to a limit (attempts? log status failed with dedupe key would block retry if unique on dedupe_key. Hmm: if insert log before send with status 'sending' then update to sent/failed; unique prevents concurrent dup; on failed, delete or update status and allow retry? Simpler: insert log with status 'sent' after successful send; concurrent cron single instance; if send fails log 'failed' with unique key—would block retry forever. Add `attempts` and upsert? For spec: on failure, record failure and allow retry by deleting/updating failed row; exact implementation in M6. Mention `dedupe_key` unique for sent rows; failed attempts retried with backoff.) Good enough.

### 4.9 Security controls mapping

| Control (plan) | Implementation |
| --- | --- |
| Kimi key server-side only | `KIMI_API_KEY` in Supabase Edge Function secrets; app never references Kimi; CI secret scan |
| RLS + user JWT | RLS enabled on all public tables; policies scope to `auth.uid()`; Edge Functions verify JWT; service-role key never leaves backend |
| Idempotency | Ledger unique `(user_id, idempotency_key)`, readings unique `(user_id, request_id)`, purchases unique `transaction_id`, referrals unique `referred_user_id` |
| Rate limits | Postgres-backed limits per user/IP hash on `generate-reading`, `claim-referral`, `verify-purchase`, `register-device` |
| Signed Apple transaction validation | JWS x5c chain verification + bundle/product/environment/appAccountToken checks; App Store Server API defense-in-depth; webhook signedPayload verification |
| App Attest risk signal | Optional DeviceCheck attestation/assertion; failure or unsupported device degrades to neutral risk score, never blocks legitimate user |
| Versioned prompts + schema validation | `prompt_versions` table + `supabase/prompts/`; strict JSON schema + cross-check against request; one repair retry |
| Audit events | `audit_events` append-only, service-role writes; purchase/referral/credit/reservation/admin events |

Additional: HTTPS only (ATS default), no secrets in repo, least-privilege service role usage, generic referral code errors, input length limits, safe logging (no question/reading prose/JWS/tokens), account deletion revokes Apple tokens and deletes rows.

## 5. Data model

Draft DDL: [`supabase/migrations/0001_init.sql`](../supabase/migrations/0001_init.sql). ER overview:

```text
auth.users 1──1 profiles 1──1 credit_balances
                  │ 1──1 notification_preferences
                  │ 1──1 referral_codes
                  │ 1──* readings 1──* reading_cards
                  │ 1──* credit_ledger
                  │ 1──* purchases
                  │ 1──* device_tokens
                  │ 1──1 apple_credentials (Sign in with Apple refresh token)
                  │ 1──* referrals (as referrer) / 0..1 referrals (as referred, UNIQUE)
                  │ 1──* notification_log (dedupe/audit of pushes)
                  └──* audit_events (user_id nullable on deletion)

prompt_versions (global config, no user FK)
```

| Table | Key columns / constraints | Purpose |
| --- | --- | --- |
| `profiles` | `id PK → auth.users`, `display_name`, `locale CHECK (en, pt-BR)`, `timezone`, `reversals_enabled bool`, timestamps | User profile and app preferences |
| `credit_balances` | `user_id PK → profiles`, `balance int` (may be negative after refund), `updated_at` | Cached balance (read-only to users) |
| `credit_ledger` | `id PK`, `user_id`, `delta != 0`, `source` enum, `reference_id`, `idempotency_key`, `balance_after`, `metadata`, `created_at`; `UNIQUE(user_id, idempotency_key)` | Append-only source of truth for credits |
| `readings` | `id PK`, `user_id`, `request_id`, `spread` enum, `question ≤500`, `locale`, `local_date`, `status` enum(pending/completed/failed), `prompt_version`, `model`, `title/summary/synthesis/reflection_question/closing`, `credits_charged ≥0`, `ledger_entry_id`, token/cost telemetry, timestamps; `UNIQUE(user_id, request_id)`; daily partial unique index | Saved readings and generation metadata |
| `reading_cards` | `id PK`, `reading_id → readings ON DELETE CASCADE`, `position 0..2`, `position_label`, `card_id`, `orientation`, `interpretation`; `UNIQUE(reading_id, position)` | Normalized card selections and per-card prose |
| `purchases` | `id PK`, `user_id`, `product_id`, `transaction_id UNIQUE`, `original_transaction_id`, `environment`, `status` enum(verified/refunded/rejected), `credits_granted >0`, timestamps, `raw_data jsonb` | Apple transaction references, verification state, idempotency |
| `device_tokens` | `id PK`, `user_id`, `token UNIQUE`, `device_id`, `environment CHECK (sandbox/production)`, `is_active`, timestamps | APNs tokens and environment |
| `notification_preferences` | `user_id PK`, `notifications_authorized`, `daily_card_enabled`, `reading_reminder_enabled`, `referral_rewards_enabled`, `marketing_enabled`, `preferred_hour 0..23`, `preferred_daypart`, `updated_at` | Opt-in state, hour/daypart (timezone on profile) |
| `referral_codes` | `code PK`, `user_id UNIQUE → profiles`, `created_at` | Referral ownership |
| `referrals` | `id PK`, `referrer_user_id`, `referred_user_id UNIQUE`, `code`, `status` enum(pending/qualified/rewarded/rejected/revoked), `rejection_reason`, `risk_signals jsonb`, timestamps, `reward_ledger_entry_id`; `CHECK (referrer_user_id <> referred_user_id)` | Attribution, qualification and reward state |
| `apple_credentials` | `user_id PK → profiles`, `refresh_token`, timestamps | Server-only Sign in with Apple refresh token for account-deletion revocation |
| `prompt_versions` | `id text PK`, `kind CHECK (reading/safety)`, `content`, `schema_version`, `active`, `rollout_percentage`, `model`, `notes`, `created_at` | Versioned prompts and rollout metadata |
| `audit_events` | `id identity PK`, `user_id` (nullable), `actor`, `event_type`, `entity_type`, `entity_id`, `metadata jsonb`, `created_at` | Dispute/audit trail (service-role only) |
| `notification_log` | `id identity PK`, `user_id`, `category`, `dedupe_key UNIQUE`, `status`, `error`, `sent_at` | Push dedupe and observability |

**New-user trigger (`handle_new_user` on `auth.users` insert):** creates `profiles` row (locale default from metadata if supported, else `en`), `credit_balances` row, one-time `welcome_bonus +2` ledger entry (`idempotency_key = 'welcome:{user_id}'`), default `notification_preferences`, and a unique 6-character `referral_codes` row (retry on collision).

**RLS summary:**

| Table | `authenticated` access | Write path |
| --- | --- | --- |
| `profiles` | SELECT/UPDATE own row (`id = auth.uid()`) | Signup trigger; profile updates direct (non-credit fields) |
| `credit_balances` | SELECT own | RPC only |
| `credit_ledger` | SELECT own | RPC only |
| `readings` | SELECT own, DELETE own | Edge Functions/RPC (service role) |
| `reading_cards` | SELECT rows whose reading belongs to user | Edge Functions/RPC; cascade delete via readings |
| `purchases` | SELECT own | `verify-purchase` / webhook |
| `device_tokens` | SELECT own, DELETE own | `register-device` (upsert) |
| `notification_preferences` | SELECT/UPDATE own | `register-device` or direct update |
| `referral_codes` | SELECT own | Signup trigger |
| `referrals` | SELECT where referrer or referred user | `claim-referral` / RPC |
| `prompt_versions`, `audit_events`, `notification_log` | none | Service role only |

Additional migrations (M2+): `0002_functions.sql` for `apply_credit_change`, reservation/reading RPCs, referral RPCs, admin helpers; `0003_seed_prompts.sql` for prompt v1 seeding; `0004_rate_limits.sql` for rate-limit table/RPC.

## 6. Environments and configuration

| Environment | App build | Supabase | Kimi | Apple/APNs |
| --- | --- | --- | --- | --- |
| Local/dev | Debug simulator | Local Supabase or dev project | `AI_PROVIDER=mock` or dev key | StoreKit local testing / sandbox; APNs not required |
| Staging/TestFlight | Release/Staging scheme | Staging project | Kimi test key, low budget alerts | App Store sandbox, APNs sandbox |
| Production | Release App Store | Prod project | Kimi prod key | Production App Store Server API/Notifications, APNs production |

Secrets names (documented in `.env.example` in M2; never committed):
- `KIMI_API_KEY`, `KIMI_BASE_URL`, `KIMI_MODEL`, `AI_PROVIDER`
- `APPLE_ISSUER_ID`, `APPLE_KEY_ID`, `APPLE_PRIVATE_KEY`, `APPLE_BUNDLE_ID`, `APPLE_APP_ID`, `APPLE_ENVIRONMENT`
- `APPLE_SIWA_CLIENT_ID`, `APPLE_SIWA_TEAM_ID`, `APPLE_SIWA_KEY_ID`, `APPLE_SIWA_PRIVATE_KEY` (Sign in with Apple client secret for token exchange/revocation)
- `APNS_KEY_ID`, `APNS_TEAM_ID`, `APNS_PRIVATE_KEY`, `APNS_BUNDLE_ID`
- `CRON_SECRET`, `SUPABASE_URL`, `SUPABASE_SERVICE_ROLE_KEY`, `SUPABASE_ANON_KEY`
- App-only (non-secret) config in `Info.plist`/xcconfig: Supabase URL, anon key, bundle ID, referral domain, universal link associated domain.

## 7. Testing and CI

### iOS
- **Swift Testing** for models, deck integrity (78 IDs, counts, unique), draw logic (no duplicates, reversal setting), schema decoding, API client with URLProtocol stubs, locale resolution, ledger/credit formatting.
- **XCTest/UI tests** for onboarding → sign-in mock, home → spread → draw → reading mock, store sheet mock, history delete, language switch, accessibility identifiers.
- Mock `APIClient`/`TarotModel` fixtures for deterministic previews/tests and StoreKit local testing (`.storekit` config file in M5).

### Backend
- Deno unit tests per function with mocked Kimi/Apple/APNs clients, using shared fixtures for reading schema (valid, malformed JSON, schema violation, card mismatch, high-stakes refusal).
- Ledger/RPC integration tests against local Supabase Postgres: concurrent debits, idempotent replay, failed reversal, daily uniqueness, purchase replay/cross-account conflict, refund negative balance, referral cap/self-referral/duplicate.
- Contract tests validating TypeScript request/response against `docs/schemas/*.schema.json`.

### CI (M1)
- GitHub Actions (or Xcode Cloud) macOS runner: `xcodebuild build test` with `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer` or selected Xcode version; simulator iPhone; SwiftLint/format check if adopted.
- Backend job: `deno fmt --check`, `deno lint`, `deno test`; SQL migration check when CLI available.
- Secret scan (gitleaks or GitHub secret scanning) + check Kimi key string absent from built app bundle.

## 8. Milestone implementation notes

- **M1:** SwiftUI shell with tabs (Home, History, Credits/Store, Settings; Referrals from Home/Settings), mock repositories, design system, localization scaffold en/pt-BR, API client interfaces/DTOs, CI, restructure into `ios/` + `TarotApp/` feature folders.
- **M2:** Supabase project(s), migration 0001, Apple provider config, native Sign in with Apple via Supabase, guest state, profile, logout, `delete-account`, account lifecycle tests.
- **M3:** Deck catalogue/art, shuffle/draw, 1-card/3-card/daily UI, animations, mock reading UI, history with mock/real local data.
- **M4:** `generate-reading` mock provider first, prompt v1/safety v1 seeded, schema validation/retries, Kimi adapter, logging/cost telemetry.
- **M5:** migration 0002 ledger RPCs, StoreKit products/config, `verify-purchase`, `apple-webhook`, failure recovery, refunds, sandbox test matrix.
- **M5.5:** referrals tables/functions, `claim-referral`, qualification hook, reward RPC/reconciliation/admin revoke, Universal Links + landing page, App Attest risk signal hooks, analytics events.
- **M6:** pt-BR review, runtime locale, APNs registration, `register-device`, `send-notifications`, preferences, schedules, token rotation.
- **M7:** App Privacy, policies, accessibility audit, analytics/crash provider, screenshots, TestFlight, review notes.

## 9. Open items to validate before launch

- Final deck artwork licensing/original art acquisition (owner: product/design).
- Kimi API terms/data retention, current pricing, model choice and token budgets.
- Apple Developer Program, App Store Connect products/pricing, Small Business Program eligibility.
- Product domain for Universal Links/landing/policy/support and email support inbox.
- App Privacy answers and legal review of privacy/terms in en + pt-BR (GDPR/LGPD).
- App Review interpretation of consumables + referral bonus credits (document mechanics in review notes).
- Final StoreKit pricing and measured unit economics (`credit-economics.md`).
- APNs key provisioning and production notification monitoring.
