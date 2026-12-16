# Data & Privacy Model — V1

> Status: **M0 specification** (not legal advice). Validate final policies, App Privacy answers and GDPR/LGPD compliance with qualified counsel before launch.

## 1. Data inventory

| Data | Where stored | Purpose | Who can access | Retention |
| --- | --- | --- | --- | --- |
| Apple user identifier, email (may be private relay), name (first sign-in) | Supabase Auth (`auth.users`), profile `display_name` | Account creation, sign-in, support | User (own display name/email), backend service role | Until account deletion |
| Profile: locale, timezone, reversals_enabled | `profiles` | Localized UI/AI, daily card entitlement, notification scheduling | User (own), backend | Until account deletion |
| Tarot question (optional) and reading prose (title, summary, per-card interpretations, synthesis, reflection question, closing) | `readings`, `reading_cards` | Generate and save reading history | User (own), backend | Until user deletes reading or account |
| Card draw metadata: card_id, position, orientation, spread, request_id | `readings`, `reading_cards` | Reading record, idempotency, audit | User (own via history), backend | Until reading/account deleted |
| AI metadata: locale, prompt_version, model, token counts, estimated cost, status, error_code | `readings` | Cost controls, debugging, quality | Backend/service role | Until reading/account deleted (aggregated metrics may be retained without personal identifiers) |
| Credit ledger: delta, source, reference_id, idempotency_key, balance_after, metadata, timestamps | `credit_ledger`, `credit_balances` | Server-authoritative credits, purchase/refund/referral audit | User (own ledger read), backend | Until account deletion; accounting retention handled as below |
| Purchase records: Apple transaction/original transaction IDs, product ID, environment, credits granted, status, raw JWS/payload metadata | `purchases` | Verify purchases, grant credits, process refunds, fraud prevention, support | User (own purchase list), backend | Until account deletion; financial/tax obligations handled as below |
| Sign in with Apple refresh token (exchanged at sign-in) | `apple_credentials` (server-only) | Required by Apple to revoke tokens on account deletion | Backend service role only | Until revoked/deleted at account deletion |
| APNs token, device ID, environment | `device_tokens` | Deliver opt-in push notifications, token rotation | User (own, limited), backend | Until deactivated, token rotation, logout or account deletion |
| Notification preferences, preferred hour/daypart, timezone, authorization state | `notification_preferences`, `profiles.timezone` | Respect opt-in and schedule notifications | User (own), backend | Until account deletion |
| Push delivery log: category, dedupe key, status, error, sent_at | `notification_log` | Prevent duplicate sends, observability | Backend service role | Rolling 90 days (recommended), then purge |
| Referral code, referral attribution/status, risk signals (hashed IP/device signals, App Attest risk score), timestamps | `referral_codes`, `referrals` | Operate invite-and-earn program, anti-abuse, reward audit | User sees own code and referral statuses (no other user's email/IP); backend; admin via service role | Until account deletion or admin cleanup; rejected/risk metadata purged after 180 days recommended |
| Prompt versions and model config | `prompt_versions` | Versioned AI prompts and rollout | Backend/service role | Not personal data |
| Audit events: actor, event_type, entity ids, minimal metadata | `audit_events` | Dispute resolution, fraud/abuse investigation, purchase/referral/credit audit | Backend service role | 12 months recommended; user_id set null and PII minimized on account deletion |
| Local device data: session tokens (Keychain), profile cache, language override, onboarding flag, pending referral code, APNs device ID, optional SwiftData history cache | On-device | Session, offline convenience | User/device; app | Cleared on logout/account deletion (session/keychain items removed; caches deleted) |
| Analytics events (funnel/user pseudonymous ID) | Chosen analytics provider (TBD M7) | Product analytics/funnel health | Backend/analytics admin | Per provider policy; no question/reading content or PII |
| Crash diagnostics | Crash reporting provider (TBD M7) | Stability | Admin | Per provider policy; scrub sensitive data |

**Not collected or not logged:** precise location, contacts, photos, health data, advertising identifier (IDFA), ATT tracking, contact list. Question text, reading prose, emails, display names, Apple tokens, transaction JWS and APNs tokens must never appear in analytics events or server logs.

## 2. AI processing and Kimi data flow

- The app sends the reading request to Supabase `generate-reading` with user JWT. Supabase authenticates the user and stores the reading/question in the user's account history.
- The backend calls **Kimi API** server-side with: spread type, card names/IDs/positions/orientations in the request locale, optional question text, locale, and versioned system prompts (`tarot-v1.md`, `safety-v1.md`).
- **Not sent to Kimi:** user name, email, Apple identifier, Supabase user ID, IP address, purchase data, referral data, device token. The backend uses only a server-side API key; no user identifier is attached where avoidable.
- Questions may contain personal information voluntarily entered by the user; treat as untrusted user content. Prompt v1 and safety policy instruct the model not to repeat/retain sensitive identifiers and to avoid high-stakes advice.
- Before launch: verify Kimi's current API terms, data processing/retention and model-training practices; document in the privacy policy that readings are generated using a third-party AI provider, and whether the provider retains inputs/outputs. If Kimi's terms require consent or disclosure, add it to onboarding/policy. Consider disabling provider-side retention/training where available.
- Locale-aware output: the request locale determines the output language; readings store the locale used for display metadata.
- Failed/malformed model output is not shown to the user and must not be saved as a completed reading; error metadata may be logged truncated for debugging.
- Users can delete individual readings and their entire account in-app; deleted reading prose is removed from active data (backups expire per provider retention, see §3).

## 3. Retention and deletion

### 3.1 Per-record retention

- **Saved readings/cards:** retained until user deletes the reading or account; no automatic content expiry in V1.
- **Failed/pending readings:** stale pending readings > 24h are failed with credit reversal; rows may be purged by `maintenance` after 30 days.
- **Deleting a reading:** immediately hard-deletes `readings` row and cascades `reading_cards`. Ledger entries are append-only and remain for accounting/audit, but reading prose/question is gone. Deleting does not refund credits.
- **Notification log:** rolling 90 days (purge job), then deleted.
- **Rejected referral risk metadata:** purge raw risk signals after 180 days recommended; keep referral status/audit minimal.
- **Backups:** Supabase project backups may retain deleted data until backup rotation (typically 7–30 days depending on plan). Document that deleted data disappears from backups on the backup retention cycle; do not restore backups over deletion requests without re-applying deletions.
- **Audit events:** 12 months recommended; on account deletion, user_id is nullified and metadata retains only anonymized identifiers needed for financial/fraud audit.

### 3.2 Account deletion (`delete-account`)

1. Authenticated user confirms in-app (`confirm: "DELETE"`) → Edge Function verifies JWT.
2. Revoke Sign in with Apple refresh token via Apple REST `/auth/revoke` (if stored); transient Apple failure returns 503 so the account is not deleted with an unrevoked credential (user can retry).
3. Delete Supabase Auth user via admin API → cascade deletes `profiles`, `credit_balances`, `credit_ledger`, `readings`, `reading_cards`, `purchases`, `device_tokens`, `notification_preferences`, `referral_codes`, `referrals`, `apple_credentials`.
4. Append anonymized audit event `account_deleted` (`user_id = null`, no PII).
5. Return success; app clears local session, Keychain items, caches, pending referral code and pending notifications; local notification permissions can remain in iOS settings but no tokens remain registered server-side.
6. Target completion: immediate in primary database; backups according to Supabase backup retention. Apple requires in-app account deletion for apps supporting account creation (App Review 5.1.1(v)).

Financial/accounting caveat: purchase transaction records may be subject to tax/accounting retention laws. V1 cascade-deletes them with the account to honor deletion; if counsel/accountant requires retention, move minimal tax records (transaction ID, date, amount) to a separate tax archive detached from personal identifiers with a documented legal basis and retention period. Decide with counsel before launch.

## 4. Legal bases and user rights (GDPR/LGPD)

- **Contract/performance:** account sign-in, generating and saving readings, credits/purchases, referrals, support.
- **Legitimate interests:** fraud/abuse prevention (referral anti-abuse, App Attest risk signals, rate limiting, audit events), service security, cost protection.
- **Consent:** optional push notifications (category opt-ins, OS permission), marketing notifications (explicit opt-in only), optional analytics/crash if required in jurisdiction. Consent can be withdrawn in Settings; withdrawal does not affect past processing.
- **Legal obligation:** tax/accounting records if required (see §3.2).
- **User rights (access, rectification, deletion, portability, objection/restriction):** in-app history/ledger reading, profile edit, reading delete, account delete; support channel for data export/requests; verify identity via signed-in account email/support process. Respond within GDPR (1 month) / LGPD (15 days) timelines; document process in support runbook.
- **International transfers:** Supabase/Kimi/APNs/analytics regions must be documented in privacy policy; use appropriate safeguards (SCCs/DPF where applicable) and select regions (e.g. Supabase region) before launch.
- **Age/children:** App Store age rating appropriate for reflection/entertainment (not directed to children under 13/16); privacy policy states not intended for children. Tarot content includes mature-themed cards (Death, Devil) presented reflectively.

## 5. Push notifications privacy

- Permission requested contextually after sign-in; no notifications sent without OS authorization and category opt-in (referral reward defaults on after authorization and can be disabled).
- Payloads contain no question text or reading prose; only localized title/body and deep link/category.
- Device tokens stored per user; logout/account deletion deactivates/removes them. Token rotation updates existing row. APNs 410/`BadDeviceToken` deactivates invalid tokens.
- Notification content: daily card reminder (“Your daily card is ready”), reminder (“A moment to check in with your cards”), referral reward (“A friend completed their first reading — 3 credits were added.”). Marketing none in V1.

## 6. Analytics and crash reporting (planning)

- Events in `product.md` §12 are pseudonymous (Supabase user UUID or install ID), no free-text content, no email/name, no transaction JWS, no APNs token.
- V1 has no advertising/IDFA and no ATT prompt; if a provider would require tracking, choose a privacy-friendly analytics provider or defer analytics until beta (per plan).
- Crash/error reporting must scrub request bodies, headers (`Authorization`, `apikey`) and reading/question text; validate before enabling in M7.
- Data Processing Agreements with Supabase, Kimi, Apple (APNs) and analytics provider (if any) reviewed before launch.

## 7. App Privacy / App Store disclosures (draft answers)

Likely App Store Connect App Privacy labels (confirm final implementation):

| Data type | Collected? | Linked to user? | Used for tracking? | Purposes |
| --- | --- | --- | --- | --- |
| Contact Info — Email | Yes (Apple private relay or Apple ID email) | Yes | No | App Functionality (account) |
| Contact Info — Name | Yes (display name, optional) | Yes | No | App Functionality |
| User Content — Other User Content (tarot questions/readings) | Yes | Yes | No | App Functionality |
| Purchases — Purchase History (IAP transactions) | Yes | Yes | No | App Functionality |
| Financial Info — Other (credit ledger/balance) | Yes (if considered financial info) | Yes | No | App Functionality |
| Identifiers — User ID | Yes (Supabase user ID, Apple user ID) | Yes | No | App Functionality |
| Identifiers — Device ID | Yes (random app device ID for push/token mapping, not IDFA) | Yes | No | App Functionality |
| Usage Data — Product Interaction (analytics events) | Yes if analytics enabled | Yes/No per provider | No | Analytics, App Functionality |
| Diagnostics — Crash Data | Yes if crash reporting enabled | No | No | App Functionality |
| Location, Contacts, Health, Photos, Browsing, Search | No | — | — | — |

- Privacy policy URL and support URL required in App Store Connect; terms of use (EULA) link or Apple standard EULA with supplementary terms.
- App Tracking Transparency: not used in V1 (no tracking across apps/websites or data broker sharing).
- Required-reason APIs (e.g. UserDefaults, file timestamps) must have valid reasons in privacy manifests if used; add `PrivacyInfo.xcprivacy` in M7 (and earlier if App Store validation flags).

## 8. Privacy policy outline (en + pt-BR before launch)

1. Who we are and contact/support channel.
2. What we collect (account, readings/questions, credits/purchases, push tokens/preferences, referrals, diagnostics/analytics).
3. How we use it (provide readings, save history, process purchases/credits, referrals, notifications, safety/anti-abuse, support).
4. AI processing: third-party Kimi API, what is sent (cards, question, locale), what is not sent (identity), retention/training per provider, no professional advice.
5. Legal bases (GDPR/LGPD) and consent choices.
6. Sharing/processors: Supabase, Kimi, Apple (Sign in with Apple, IAP, APNs), analytics/crash if enabled; no sale of personal data; no advertising.
7. Retention and deletion: in-app controls, account deletion effects, backups, legal retention exceptions.
8. Security measures.
9. International transfers and safeguards.
10. Your rights and how to exercise them (in-app + support email; supervisory authority complaint).
11. Children's privacy / age rating.
12. Push notifications and how to opt out (in-app + iOS Settings).
13. Changes to policy and effective date.
14. Tarot/AI safety disclaimer: reflection and entertainment, not medical/legal/financial advice, no guaranteed outcomes.

## 9. Terms of use outline (en + pt-BR before launch)

Service description and entertainment/reflection positioning; eligibility/account; Sign in with Apple; acceptable use and safety restrictions; AI-generated content limitations and no professional advice; credits and consumables (no cash value, non-transferable, no withdrawal; consumed on generation even if user deletes reading; no refunds except as required by law/Apple; balance may be adjusted for refunds/abuse; bonus credits terms and referral caps); purchases through Apple subject to Apple's terms; referral program rules and anti-abuse/revocation rights; user content/readings license for processing; privacy reference; disclaimers/limitation of liability (to extent permitted); termination/deletion; changes; governing law/dispute resolution; contact.

## 10. Pre-launch privacy checklist

- [ ] Finalize privacy policy + terms in en and pt-BR with counsel; host at support domain; link in onboarding, Settings, App Store.
- [ ] Document Kimi data processing/retention terms and update policy/AI disclosure accordingly.
- [ ] Confirm Supabase project region, backup retention and DPA; confirm analytics/crash provider and DPA (if enabled).
- [ ] Implement account deletion including Apple token revocation; test end-to-end (new account → readings → delete → verify auth/data gone, token revoked).
- [ ] Implement reading delete and verify cascade; test history empty state.
- [ ] Configure log scrubbing (no question/readings/JWS/tokens/secrets) and analytics event allow-list.
- [ ] Add `PrivacyInfo.xcprivacy` and complete App Store Connect App Privacy answers per §7.
- [ ] Support runbook for data access/portability requests and law-enforcement/privacy inquiries.
- [ ] Validate App Review notes document credits/refunds/referral mechanics and account deletion.
