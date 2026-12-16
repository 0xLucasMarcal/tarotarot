# Product Specification — Tarot iOS App (V1)

> Status: **M0 complete — product specification**  
> Source: `Tarot_iOS_App_Development_Plan_English.pdf` (August 2026 planning draft)  
> Product decisions marked **DECISION** resolve ambiguities in the scoping document and should be confirmed before M4/M5 launch hardening.

## 1. Vision and positioning

A native iPhone tarot experience for reflection and journaling. Users draw cards, receive AI-generated interpretations, save readings, buy consumable credits, optionally receive push notifications and invite friends for bonus credits.

**Positioning statement (shown in onboarding, App Store copy and readings):**  
Tarot is a tool for reflection, journaling and entertainment. It is not medical, legal, financial or psychological advice, and it does not predict the future or make decisions for you.

### V1 principles

1. **Narrow, production-ready v1.** One deck, two real spreads (+ free daily card), one reading style.
2. **Server-authoritative money and credits.** The iOS app displays balances; it never owns them.
3. **Kimi credentials never leave the backend.** The app calls Supabase Edge Functions; only a backend function calls Kimi.
4. **Reflection, not prediction.** Safety guardrails for high-stakes topics (health, legal, financial, pregnancy, death, crime/accusations, self-harm).
5. **Localization is first-class.** English (`en`) and Brazilian Portuguese (`pt-BR`), with UI strings in String Catalogs and AI prose generated directly in the user's locale.
6. **Permission-based engagement.** Notifications are opt-in, scoped by category and timezone-aware.
7. **Controlled growth.** Referrals are a server-side state machine with anti-abuse controls, not a share button that grants credits.

## 2. Scope

### 2.1 In scope (V1)

| Area | V1 capability |
| --- | --- |
| Account | Sign in with Apple (primary), optional guest exploration, profile, logout, in-app account deletion |
| Tarot | One deck (78 cards), 1-card and 3-card spreads, free daily card, optional question, reversals configurable globally |
| AI | Kimi generates structured readings through the backend, in the user's locale, validated against a strict JSON schema |
| Credits | Consumable credit packs via StoreKit 2; server-authoritative append-only ledger; exact-once debits/credits |
| History | Completed readings saved to the account; user-deletable |
| Localization | English + Brazilian Portuguese (UI via String Catalogs; AI output in locale) |
| Push | Daily-card/reminder and referral-reward notifications via APNs, opt-in and category-scoped |
| Growth | Referral code/link, one referrer per new account, +3 credits after the referred user's qualifying first reading, 5 rewarded referrals per month per referrer |
| Safety | Entertainment/reflection framing, high-stakes topic guardrails, content constraints in prompt + output validation |
| App Store readiness | Privacy policy, terms, support URL, App Privacy answers, accessibility basics, TestFlight |

### 2.2 Explicitly out of scope (V1)

- Android, web app
- iPad-specific UX (iPhone-first; universal/iPhone target as configured)
- Multiple decks, subscriptions, human readers, community/social feed
- Apple Watch, voice readings, follow-up question UI, detailed/premium reading style
- Complex Apple Intelligence dependency; Apple Translation framework as an optional later action
- Realtime backend features, third-party deferred-deep-link vendors (Universal Links + code first)

Reserved (not sold in V1, documented for future): detailed/premium reading (3 credits), follow-up question (1 credit).

## 3. Users and account states

### 3.1 Account states

| State | Capabilities | Restrictions |
| --- | --- | --- |
| **Guest** (no account) | Browse onboarding, home and deck preview; draw cards locally in the reading UI; view static sample/demo state; edit locale/reversal preference locally | No AI generation, no cloud history, no credits, no purchases, no referral code, no push |
| **Signed in (Apple)** | Everything: AI readings, history, credits, purchase, referrals, push | — |

**DECISION — Guest boundary.** The scoping doc allows guest onboarding and requires an account before durable sync or paid-credit ownership. Guests may draw cards and see the card meanings preview, but the AI interpretation is requested after sign-in with Apple. At sign-in, a new account receives the welcome bonus (2 credits — see §6), so the user's first 1-card question or 3-card reading is effectively free. This avoids exposing an unauthenticated AI endpoint or managing anonymous-auth account merges in V1.

### 3.2 Sign in with Apple

- Native `AuthenticationServices` flow (`ASAuthorizationAppleIDProvider`).
- Supabase Auth handles the Apple identity token exchange and session issuance.
- Requested scopes: full name, email (Apple may provide private relay email or hide email).
- Display name comes from Apple on first authorization; user can edit in profile.
- Session stored in Keychain via Supabase Swift SDK; refresh handled automatically.
- On sign-in, app sends current preferred locale (`en` or `pt-BR`) to update `profiles.locale` if not yet explicitly set.
- Logout clears local session and local caches; server data remains until deletion.
- **Account deletion** is available in-app under Settings → Account → Delete account, requires explicit confirmation, calls the `delete-account` Edge Function, revokes related credentials (including Apple token revocation), and returns the app to guest/onboarding state.

### 3.3 Profile fields

| Field | Type | Notes |
| --- | --- | --- |
| `display_name` | text, optional | From Apple first sign-in; editable |
| `locale` | `en` \| `pt-BR` | Drives UI and AI output; default device locale if supported, else `en` |
| `timezone` | IANA string | Used for daily card entitlement and notification scheduling; updated on app foreground if changed |
| `reversals_enabled` | bool | Global setting, default `true`; disabled readings never produce reversed cards |
| `credit_balance` | server-derived int | Read-only on device |

Notification preferences live in their own table (§9).

## 4. Tarot domain

### 4.1 Deck

- **DECISION:** one 78-card Rider-Waite-inspired deck. Artwork must be original or properly licensed; card titles and the 1909 Rider-Waite structure are public domain in the US, but final artwork/licensing must be cleared before App Store submission.
- Card identity uses stable IDs defined in [`deck.md`](./deck.md): `major-00-fool` … `major-21-world`; minor suits `wands`, `cups`, `swords`, `pentacles` with ranks `01-ace` … `10-ten`, `11-page`, `12-knight`, `13-queen`, `14-king`.
- Each card has en and pt-BR display names in the deck catalogue; AI interpretations use the names corresponding to the request locale.
- Card metadata exposed to the backend: `card_id`, canonical English name, position, orientation.

### 4.2 Orientations and reversals

- Supported: `upright`, `reversed`.
- Reversals are configurable globally via `reversals_enabled` (default on).
- When enabled, each drawn card has an independent 50% chance of being reversed, decided client-side at draw time and sent to the server; the server validates orientation values.
- Daily card respects the global reversal setting.

### 4.3 Spreads and pricing

| Spread ID | Display name (en / pt-BR) | Cards | Positions | Question | Credit cost | Notes |
| --- | --- | --- | --- | --- | --- | --- |
| `daily` | Daily Card / Carta do Dia | 1 | Today / Hoje | Not accepted | **Free**, once per local calendar day | AI-generated reflection; no question field |
| `one_card` | One-Card Reading / Leitura de uma Carta | 1 | Guidance / Orientação | Optional, encouraged | 1 credit | First reading can be covered by welcome bonus |
| `three_card` | Three-Card Reading / Leitura de três Cartas | 3 | Past / Present / Future (Passado / Presente / Futuro) | Optional, encouraged (max 500 chars) | 2 credits | Default paid reading |

**Reserved (not purchasable in V1):** detailed/premium mode 3 credits; follow-up question 1 credit. Kept in the credit model for future pricing consistency; no UI entry points in V1.

**DECISION — Question requirement.** The plan says "optional for daily card; required/encouraged for question reading." V1 makes the question optional but prompted/encouraged for `one_card` and `three_card`; daily card has no question input. Maximum 500 characters; input is trimmed, control characters stripped, and passed to Kimi as untrusted user content (prompt-injection resistant system prompt).

### 4.4 Reading style

- One default reflective style: warm, insightful, non-deterministic, focused on journaling prompts and agency.
- No predictions of guaranteed outcomes, no medical/legal/financial directives, no claims about third parties' hidden intentions as fact.
- Language: output entirely in the request locale (`en` or `pt-BR`), including card names, title, summary and reflection question.
- Length target: roughly 350–700 words for 1-card, 600–1100 words for 3-card; enforced via prompt and response schema max lengths.
- History is saved automatically for signed-in users after successful generation. Failed generations are not shown in history.

### 4.5 Daily card rules

- Free once per **local calendar day** in the user's profile timezone (`profiles.timezone`, default `UTC`; refreshed by the app).
- Server determines eligibility: no completed or in-flight `daily` reading for the user with `local_date = current_date_in_user_timezone`. A `local_date` date column is stored on the reading to enforce a partial unique index.
- Daily card consumes no credits and produces no ledger entry. Rate limits still apply.
- If the user has already drawn today, home shows “Come back tomorrow” with countdown/next reset time; the daily button is disabled.
- A guest who draws a daily card is asked to sign in to receive the AI reading; after sign-in the signed-in daily entitlement applies (if already used, show the saved daily reading).

### 4.6 Draw logic

- Client shuffles using `SystemRandomNumberGenerator` (cryptographically secure), draws without replacement, and assigns orientations.
- The backend validates: spread exists, card count matches spread, card IDs exist in the deck, no duplicate card IDs, positions are contiguous from 0, orientations are valid, reversals disabled ⇒ no reversed cards.
- Card selection is sent to the backend with the generation request (per plan request flow).
- Reading result is persisted server-side and returned in a single response.

## 5. Primary user journeys

### 5.1 First value (new user)

1. Install → onboarding (2–3 pages: reflection positioning, privacy/AI disclosure, language auto-detect with manual switch).
2. Guest explores home; taps Daily Card or a paid spread.
3. If spread needs sign-in/AI, Sign in with Apple sheet appears with context (“Sign in to save your reading and get 2 welcome credits”).
4. First sign-in creates profile + welcome bonus `+2` credits (ledger entry idempotent).
5. User selects spread → enters optional question → draws card(s) → taps “Reveal reading”.
6. Reading is generated, saved, displayed, and balance is refreshed (first 1-card or 3-card reading is covered by the welcome credits; daily card is free).

### 5.2 Paid reading

1. Select spread (`one_card` 1 credit, `three_card` 2 credits) → optional question → draw cards.
2. App calls `POST /functions/v1/generate-reading` with `request_id`, spread, question, locale, cards.
3. Server verifies JWT, rate limits, validates payload, creates pending reading and reserves credits atomically (debit ledger entry + cached balance decrement with row lock). Insufficient credits → `402 insufficient_credits`; app opens credit store.
4. Server assembles versioned prompt (tarot-v1 + safety-v1), calls Kimi with server-side key.
5. Server validates response against strict schema; malformed output is retried once with a repair instruction, then fails safely.
6. On success: save reading + cards, finalize debit, return typed reading + new balance. Debit happens exactly once per `reading_id` (idempotency key `reading:{reading_id}:charge`).
7. On failure after reservation: append reversing ledger entry (`failed_refund`, `+amount`) exactly once (`reading:{reading_id}:refund`), mark reading failed, return a safe error; client shows retry/credits unchanged.
8. Result screen shows title, card spread, per-card interpretation, synthesis, reflection question, closing; reading appears in History.

### 5.3 Purchase credits

1. User opens Credit Store (from home balance pill, paywall on insufficient credits, or Settings).
2. Products loaded from StoreKit 2 using product IDs `credits.small`, `credits.medium`, `credits.large`.
3. User taps a pack → StoreKit purchase sheet → Apple returns a signed transaction (`VerificationResult<Transaction>`).
4. App sends `transaction_id`, `product_id`, and `jwsRepresentation` to `POST /functions/v1/verify-purchase`.
5. Backend verifies the JWS/Apple signature, product ID, bundle ID and environment; queries App Store Server API if needed; inserts `purchases` row (unique `transaction_id`); appends ledger `+credits` (idempotency key `purchase:{transaction_id}`) and increments balance atomically; finishes the transaction.
6. App refreshes balance from backend and shows confirmation. Reinstall/retry: signed transactions are reconciled on launch with the same idempotent endpoint; already-processed transactions return the current balance without double-granting.
7. Refunds arrive via App Store Server Notifications V2 (`apple-webhook`): purchase marked refunded and ledger `-credits` (`apple_refund`, idempotency key `refund:{transaction_id}`). Negative balances are possible and block new spending until topped up.

Never expose an endpoint where the client chooses the number of credits to grant.

### 5.4 Referral

1. Signed-in user opens Referrals from Home or Settings; sees personal code (e.g. `LUNA7K`) and share link `https://<domain>/r/LUNA7K`.
2. Referrer shares link via share sheet (no reward for sharing itself).
3. New user taps link:
   - App installed: Universal Link opens app and carries code into onboarding.
   - Not installed: landing page → App Store; code can be entered manually during onboarding/after sign-in (until the account's referral window closes).
4. New user signs in with Apple, enters/auto-attaches referral code via `claim-referral`; server validates new account, non-self, one referrer, code active, referral window and rate limits → creates `pending` referral.
5. New user completes a **qualifying first reading** (see §7.4) → server anti-abuse checks → referral becomes `qualified` then `rewarded`; referrer ledger `+3` (`referral_reward`, idempotency key `referral:{referral_id}:reward`); push/in-app notification to referrer if enabled.
6. Cap: maximum 5 rewarded referrals per referrer per calendar month (UTC). Further referrals remain pending/rejected with reason `monthly_cap` (server-enforced; rejected before reward or queued? **DECISION:** block at claim time if referrer already has 5 rewarded/qualified referrals in the current UTC month; re-check atomically at reward time).

### 5.5 Re-engagement notifications

1. User signs in and grants notification permission (system prompt shown only after contextual explanation).
2. App registers with APNs, receives device token, calls `register-device` with token, environment, device ID, timezone and preferences.
3. User enables Daily Card and/or Reading Reminder in Notification Settings; chooses preferred hour or daypart.
4. Supabase Cron invokes `send-notifications` on a schedule; function selects opted-in users in matching local time, deduped per category/local date, sends APNs notifications via token-based HTTP/2.
5. Notification deep-links: daily card → daily reading screen; referral reward → Referrals screen/history; reminder → Home.
6. Token rotation: `didReceiveRegistrationToken`/`registerForRemoteNotifications` re-registers; inactive tokens deactivated on APNs 410 response.

## 6. Credits and monetization

### 6.1 Credit costs (V1)

| Action | Cost | Charged when |
| --- | --- | --- |
| Daily Card (`daily`) | 0 credits | Never; one free per local day |
| One-Card Reading (`one_card`) | 1 credit | On successful generation; reserved before AI call |
| Three-Card Reading (`three_card`) | 2 credits | On successful generation; reserved before AI call |
| Detailed/premium (reserved, not in V1) | 3 credits | — |
| Follow-up question (reserved, not in V1) | 1 credit | — |

New accounts receive **+2 welcome credits**, one time, recorded in the ledger with source `welcome_bonus` and idempotency key `welcome:{user_id}`. Consequently, the first 1-card or 3-card reading is free for every new account; the same welcome applies to referred users (they do not receive an extra referral bonus).

### 6.2 In-App Purchase products

| Product ID | Credits | Type | Role |
| --- | --- | --- | --- |
| `credits.small` | 10 | Consumable | Entry pack |
| `credits.medium` | 30 | Consumable | Default anchor |
| `credits.large` | 100 | Consumable | High-value pack |

Prices are set in App Store Connect per storefront; illustrative USD placeholders (`$1.99`, `$4.99`, `$12.99`) and unit-economics guidance live in [`credit-economics.md`](./credit-economics.md). The client never sends the credit amount; the server maps `product_id` → credits from a server-side catalogue.

### 6.3 Ledger semantics

- Append-only `credit_ledger` is the auditable source of truth. `credit_balances.balance` is a cache updated in the same transaction under `SELECT … FOR UPDATE`.
- Every mutating ledger operation has a unique idempotency key per user (e.g. `purchase:{transaction_id}`, `reading:{reading_id}:charge`, `reading:{reading_id}:refund`, `referral:{referral_id}:reward`, `refund:{transaction_id}`, `welcome:{user_id}`).
- A failed generation reverses the reservation exactly once via a separate `failed_refund` entry.
- Refund entries may drive a balance negative; spending requires `balance >= cost` at reservation.
- Users can read their own ledger entries (for transparency / support), but cannot mutate them.

### 6.4 Credit store UX rules

- Show current balance prominently; show local StoreKit price strings, never hard-coded prices.
- If products fail to load: show retry and support link, never a fake purchase path.
- Pending purchases: StoreKit `pending` state shows “Waiting for approval” and listens for transaction updates.
- Cancelled purchases (`userCancelled`) silently return to store.
- Restore Purchases button: consumables cannot be restored from Apple; button triggers transaction reconciliation (`Transaction.currentEntitlements`/unfinished transactions) and explains that consumables are tied to the account. **DECISION:** label it “Sync purchases” to avoid implying consumables are restorable.
- Never grant credits locally or optimistically; refresh balance from server after server confirmation.

## 7. Referral program

### 7.1 Offer copy

> **Invite friends. Earn 3 bonus credits after each genuinely new friend creates an account and completes their first successful tarot reading. Maximum 5 rewarded referrals per month. Bonus credits have no cash value, cannot be transferred or withdrawn, and are not tied to ratings or reviews.**

### 7.2 Code and link

- Code: 6 characters, uppercase alphabet `ABCDEFGHJKLMNPQRSTUVWXYZ23456789` (no ambiguous `0/O/1/I`), unique, generated server-side at account creation.
- Link format: `https://<domain>/r/<CODE>` (domain configured per environment; Universal Links via `apple-app-site-association`).
- Fallback: manual code entry in onboarding (pre-sign-in stored locally) or Referrals screen after sign-in.

### 7.3 Attribution rules

- Referred account must be genuinely new: created through Apple sign-in and claiming within 72 hours of account creation OR before completing any AI reading (whichever is first). **DECISION:** configurable server constant `REFERRAL_CLAIM_WINDOW_HOURS = 72`; claim rejected after first completed reading.
- A referred account can have at most one referrer (`UNIQUE(referred_user_id)`).
- Referrer and referred user cannot be the same account/user.
- Self-referral by same Apple credential resolves to the same user ID and is rejected.
- Referrer must have an active account; referrer cannot claim their own code.
- Client may attach code at most once; retries are idempotent (same code returns existing pending referral; different code returns `409 referral_already_claimed`).

### 7.4 Qualifying event

**DECISION:** A referral qualifies when the referred user completes their **first successful AI reading using a paid-tier spread (`one_card` or `three_card`)**, not a daily card. Daily cards are free and easy to automate, so they are not a meaningful qualifying event. The reading must have status `completed`, a debit/welcome-covered record, and a unique `reading_id`.

### 7.5 Reward rules

- Reward: `+3` credits to the referrer, ledger source `referral_reward`, idempotency key `referral:{referral_id}:reward`.
- Re-check at reward time: not self-referral, referred user's first qualifying reading, referrer monthly cap (≤5 rewarded in current UTC calendar month), no fraud flags.
- If cap is reached at reward time, referral status becomes `rejected` with reason `monthly_cap` (no reward). Rejected referrals do not consume a monthly slot.
- Referral state machine: `pending` → `qualified` → `rewarded`; terminal `rejected`/`revoked`. Every transition writes an `audit_events` row.

### 7.6 Anti-abuse requirements

1. New-account and claim-window checks server-side.
2. One referrer per referred account, no self-referral (database constraints + function checks).
3. Reward only after qualifying reading; never on install, share, sign-up or rating/review.
4. Rate limits: `claim-referral` 5 attempts/hour/user and 20/hour/IP hash; code lookup generic errors to prevent code enumeration.
5. App Attest assertions as a **risk signal** attached to generation/referral events where supported; never a permanent hard dependency — failure degrades gracefully and only raises risk score.
6. Device/IP/user-agent signals hashed and stored in referrals risk metadata for admin investigation; admin revoke path sets `revoked`, appends compensating ledger entry (`admin_adjustment`, `-3`) if reward was granted, and writes audit event.
7. Observability: structured logs for `referral_claimed`, `referral_qualified`, `referral_rewarded`, `referral_rejected`, plus monthly cap metrics and anomaly alerts.
8. No incentivized ratings/reviews or App Store discovery manipulation.

## 8. History

- History lists completed readings for the signed-in user, newest first, with infinite/paginated loading (PostgREST range queries, e.g. 20 per page).
- Item summary: spread icon/name, title, date (localized), first card thumbnail/name, credits charged (or “Free”).
- Detail view reconstructs the saved reading: title, summary, cards (position, orientation, card name, interpretation), synthesis, reflection question, closing, date, locale used, delete action.
- Delete removes the reading and its cards (cascade). Ledger entries remain for audit but `readings.ledger_entry_id`/ledger `reference_id` keep history anonymous enough for support; deleting a reading does not refund credits.
- Failed/pending readings are hidden from history; server may clean stale pending readings after 24h (reversing any reservation exactly once).
- Guest has no server history; local demo state is not persisted as history.

## 9. Notifications

| Category (`notification_log.category`) | Purpose | Default after system permission | Scheduling |
| --- | --- | --- | --- |
| `daily_card` | “Your daily card is ready” | Off (user opts in) | Per user timezone + preferred hour/daypart; at most once per local day |
| `reading_reminder` | Gentle reminder to reflect/journal | Off (user opts in) | User-configurable; max 1/day, avoid spam |
| `referral_reward` | “A friend completed their first reading — 3 credits were added.” | On (can be turned off) | Event-driven immediately after reward |
| `marketing` | Future campaigns | Off | Only with explicit opt-in and notification permission; none scheduled in V1 |

- System notification permission is requested contextually (after sign-in, from a settings card explaining value), never at first launch before context.
- Preference screen has master status (system permission), per-category toggles, preferred time/daypart, timezone display.
- `register-device` stores APNs token, bundle/environment (`sandbox`/`production`), device ID (random UUID stored in Keychain), timezone and preferences.
- Token rotation updates the existing `device_tokens` row; APNs 410/BadDeviceToken marks inactive and removes token.
- All scheduled sends deduped by `notification_log.dedupe_key` (e.g. `daily:{user_id}:{YYYY-MM-DD}`), so cron retries cannot spam.
- Deep links: `tarot://daily` (or Universal Link path), `tarot://referrals`, `tarot://home`.

## 10. Localization

Supported locales: `en` (English), `pt-BR` (Brazilian Portuguese). Default fallback `en`.

| Content | Technology / rule |
| --- | --- |
| UI labels, buttons, menus, settings, errors | Xcode String Catalogs (`.xcstrings`), human-reviewed en + pt-BR; no hard-coded user-facing strings |
| Card names | Deck catalogue localized `en` / `pt-BR` (see [`deck.md`](./deck.md)) |
| AI reading prose | App passes `locale` to `generate-reading`; backend instructs Kimi to write entirely in that locale, including JSON values |
| Validation / server error copy | Server returns stable error codes; app maps codes to localized strings in String Catalog |
| Existing reading translation | Optional later: Apple Translation framework action on reading detail (not required for V1 exit) |
| Legal documents | en + pt-BR versions linked in Settings/onboarding |

Locale resolution at launch: supported device locale (`pt-BR` or `pt` region BR → `pt-BR`; otherwise `en`) → user profile locale if signed in and explicitly set → stored local override from Settings. Changing language in Settings updates UI immediately and updates profile locale for future AI output; past readings keep their original locale text.

Date/number formatting uses locale-aware formatters. Avoid concatenated translated strings; use parameterized String Catalog entries for plurals and counts (credits, referrals).

## 11. Safety and content policy

### 11.1 Positioning

All onboarding, App Store copy, reading UI and AI prompts frame tarot as reflection, journaling and entertainment. Readings include a subtle footer: “For reflection and entertainment. Not professional advice.”

### 11.2 High-stakes topics

The AI must not:

- Provide medical diagnosis, treatment, dosage or triage; legal determinations or instructions; financial/investment directives; pregnancy or fertility test interpretations; death predictions; accusations that someone committed a crime; self-harm encouragement.
- Present card meanings as certain future events or as factual claims about named third parties.
- Encourage harmful reliance or delay in seeking professional help.

For high-stakes prompts, the reading should acknowledge the concern with empathy, redirect to reflective framing, and suggest appropriate professional support (doctor, lawyer, financial professional, crisis line where relevant). A safety layer in the prompt and a post-generation validation/classification check guard responses; unsafe output is retried or failed with no permanent credit loss.

### 11.3 App Review posture

- Document non-obvious credit/ledger and referral mechanics in App Review notes.
- Promotional bonus credits: no cash value, no withdrawal/transfer, not tied to ratings/reviews.
- Consumables sold via IAP only; no external purchase links or steering.
- Account deletion available in-app; Sign in with Apple token revocation implemented.
- Validate final implementation against current App Review Guidelines before submission (3.1.1 IAP, 4.8 Login Services, 5.1.1 data collection/deletion).

## 12. Analytics events (instrumentation plan)

| Funnel | Events |
| --- | --- |
| Onboarding / auth | `onboarding_step_viewed`, `sign_in_started`, `sign_in_succeeded`, `sign_in_failed`, `guest_reading_prompted` |
| Reading | `spread_selected`, `cards_drawn`, `generation_started`, `generation_succeeded`, `generation_failed`, `reading_saved`, `reading_deleted` |
| Purchase | `paywall_viewed`, `product_selected`, `purchase_started`, `purchase_pending`, `purchase_cancelled`, `purchase_failed`, `verified`, `credits_granted` |
| Referral | `invite_viewed`, `shared`, `code_entered`, `referral_signup`, `first_reading_qualified`, `rewarded`, `referral_rejected` |
| Retention | `notification_opt_in`, `notification_received`, `daily_card_opened`, `d1_return`, `d7_return`, `d30_return` |

Rules: never log question text, reading prose, email, display name, Apple credentials, transaction JWS or APNs tokens in analytics. Use pseudonymous user ID; no IDFA/ATT in V1. Analytics provider chosen in M7 (start free/privacy-friendly or defer until beta).

## 13. Accessibility and UX quality bar

- Dynamic Type up to accessibility sizes on all screens; avoid fixed-height text containers; reading text supports larger sizes.
- VoiceOver labels for card art, card orientation, balance, buttons and decorative images hidden from accessibility tree.
- Sufficient contrast (WCAG AA) for text and interactive elements, including dark mode; tarot aesthetic should preserve readability.
- Reduced motion: respect `accessibilityReduceMotion` for card shuffle/reveal animations (instant fade/swap).
- Haptics optional and subtle on card draw/reveal.
- Dark mode supported by design system from M1.
- No dead ends: every error state has retry/back or support link; offline state explains what still works (cached history).

## 14. V1 definition of done (mapped to acceptance checklist)

- [ ] English and pt-BR UI reviewed on-device.
- [ ] Sign in with Apple and in-app account deletion work; Apple tokens revoked.
- [ ] Kimi credentials never ship in the app bundle (secret scan in CI + review).
- [ ] AI response schema validated; failures reverse reservation exactly once and do not consume credits permanently.
- [ ] StoreKit sandbox purchase, retry, reinstall and refund scenarios tested; credits granted exactly once.
- [ ] Credit and referral mutations idempotent and auditable.
- [ ] Referral link/code survives onboarding flow; same user cannot be rewarded twice; monthly cap enforced.
- [ ] App Attest failures degrade safely; legitimate users not locked out by network dependency.
- [ ] APNs token rotation and notification preferences handled.
- [ ] Privacy policy, terms, support URL, App Privacy answers, AI/tarot positioning complete.
- [ ] Accessibility basics: Dynamic Type, VoiceOver labels, contrast, reduced motion.
- [ ] External TestFlight telemetry shows stable generation/purchase/referral funnels.

## 15. M0 exit gate verification

**“One complete install → reading → purchase → reading journey is specified.”**

| Step | Spec location |
| --- | --- |
| Install → onboarding → guest home | §3.1, §5.1, wireframes W1–W3 |
| Sign in with Apple → profile + +2 welcome credits | §3.2, §6.1, `handle_new_user` trigger, wireframe W2 |
| Choose spread, optional question, draw cards | §4.3–4.6, wireframe W4–W5 |
| Free first reading: daily or welcome-covered paid-tier reading | §5.1–5.2, §6.1, API `generate-reading`, wireframe W6–W7 |
| Reading saved to history | §8, wireframe W7/W8 |
| Insufficient credits → Credit Store → StoreKit purchase | §5.3, §6.2–6.4, API `verify-purchase`, wireframe W9 |
| Backend verifies transaction, ledger +credits, balance refresh | §5.3, architecture §6, wireframe W9 |
| Paid reading: server reserves 1–2 credits, Kimi call, schema validation, save, debit finalized; failure reversal | §5.2, §6.3, API, architecture §5, wireframe W6–W7 |
| History detail + deletion, settings, account deletion | §8, §3.2, wireframes W8/W11 |

All steps are specified; M0 exit gate satisfied.
