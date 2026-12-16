# Credit Economics — V1 Working Model

> Status: **M0 working hypothesis** — numbers marked illustrative are not accounting rules. Re-measure Kimi token usage, App Store pricing/commission, refunds and conversion before launch (plan §02, §09).

## 1. Why credits exist

- AI readings cost real money per call (Kimi usage-based tokens). Credits convert real-money consumable IAP into a spendable balance that the backend can debit exactly once per reading.
- Credits are **not** a currency with cash value: no transfer, no withdrawal, no cash-out, no tie to ratings/reviews.
- The ledger is append-only and server-authoritative; bonus credits (welcome + referrals) share the ledger with purchased credits but have separate sources for audit and unit economics.

## 2. Active V1 actions and costs

| Action | Spread ID | Credits | Ledger source | Notes |
| --- | --- | --- | --- | --- |
| Daily Card | `daily` | 0 | *(none)* | Free once per local calendar day; still has Kimi token cost |
| One-Card Reading | `one_card` | 1 | `one_card_read` (debit) | Welcome bonus covers first paid-tier reading |
| Three-Card Reading | `three_card` | 2 | `three_card_read` (debit) | Default paid reading |
| Welcome bonus | — | +2 | `welcome_bonus` | One per new account, idempotent |
| Referral reward | — | +3 | `referral_reward` | To referrer after referred user's first completed `one_card`/`three_card` reading; max 5/month/referrer |
| Failed generation reversal | — | +cost | `failed_refund` | Exactly once per failed reservation |
| Apple refund | — | −purchased credits | `apple_refund` | Via App Store Server Notifications V2; may make balance negative |

Reserved for later (not sold in V1): detailed/premium reading 3 credits; follow-up question 1 credit.

## 3. Illustrative IAP catalogue

StoreKit consumables (`product_id` → credits fixed on the server):

| Product ID | Credits | Role | Illustrative USD price¹ | Gross USD/credit | Net after 15% commission² |
| --- | --- | --- | --- | --- | --- |
| `credits.small` | 10 | Entry pack | $1.99 | $0.199 | $0.169 |
| `credits.medium` | 30 | Default anchor | $4.99 | $0.166 | $0.141 |
| `credits.large` | 100 | High-value pack | $12.99 | $0.130 | $0.110 |

¹ Prices are placeholders for wireframes and modelling only. Set final prices in App Store Connect per storefront (Apple's price tiers/local currency); the app always displays StoreKit's localized `displayPrice`.
² 15% Small Business Program rate assumes eligibility; standard rate is 30%. Taxes/withholding are additional and vary by region; model them separately.

## 4. Unit economics formula

Per reading:

```text
AI cost per reading =
    (input_tokens  × input_price_per_token
   + output_tokens × output_price_per_token) / 1_000_000   (or provider's billing unit)

Gross contribution per purchased credit pack =
    net_revenue_per_pack
  − expected_credits_spent × avg_AI_cost_per_credit
  − expected_refund_and_fraud_loss
```

Where `net_revenue_per_pack = storefront_price × (1 − commission_rate) − taxes`.

Track actuals on every `generate-reading` call:
- `readings.input_tokens`, `readings.output_tokens`, `readings.estimated_cost_usd`, `readings.model`, `readings.prompt_version` (add live pricing table in backend config; update when Kimi pricing changes).
- Monthly dashboards: average tokens/cost per spread, daily-card cost per DAU (free cost centre), cost per 3-card reading, credits issued vs consumed vs refunded, breakage for unused credits.

### Break-even check

For a pack with `C` credits sold at net revenue `R` USD, break-even average AI cost per credit is `R / C`:

| Pack | Net revenue (15% commission) | Break-even AI cost/credit (if 100% redeemed) |
| --- | --- | --- |
| 10 credits @ $1.99 | $1.69 | $0.169 |
| 30 credits @ $4.99 | $4.24 | $0.141 |
| 100 credits @ $12.99 | $11.04 | $0.110 |

If actual average AI cost per credit approaches these numbers, adjust pack credit counts/prices, tighten prompt length limits, or optimize model choice — do not change ledger semantics. Measure Kimi's actual token distribution before launch; do not assume a fixed per-reading cost.

## 5. Free and bonus credit exposure

| Source | Amount per user | Controls |
| --- | --- | --- |
| Daily card (free) | 1 AI reading per local day | Daily uniqueness enforced server-side; per-user rate limit; token caps in schema (see §6) |
| Welcome bonus | +2 credits per account | One-time idempotent ledger entry on signup trigger |
| Referral reward | +3 credits per qualifying referral | Max 5 rewarded referrals/month/referrer → max 15 bonus credits/month/referrer; qualification on first completed paid-tier reading; anti-abuse in product §7 |

Worst-case AI cost exposure per new account = welcome bonus max 2 credits + 5 referrals × 3 credits = 17 credits of bonus issuance, but referral rewards require genuine new accounts each completing a qualifying reading (which themselves consume welcome credits). Monitor bonus issuance ratio (`bonus_credits_issued / paid_credits_issued`).

## 6. Token and cost guardrails

- Prompt v1 sets explicit output targets per spread and the response schema caps string lengths (`docs/schemas/reading-output.schema.json`): title ≤ 80 chars, summary ≤ 400, per-card interpretation ≤ 1200, synthesis ≤ 1500, reflectionQuestion ≤ 300, closing ≤ 500. Total output should stay within these worst cases.
- Backend defines `max_tokens` per spread in the model adapter; log token usage per reading; alert when average or p95 token usage exceeds the planned envelope.
- One retry allowed for malformed JSON/schema only; safety refusals/falls back without extra charge.
- Rate limits on `generate-reading` (e.g. 6 requests/min, 30/hour/user) cap runaway usage; daily card free path shares the limit.
- A failed generation reverses the reservation exactly once, so users are never permanently charged for errors.

## 7. Refunds and negative balances

- Apple-initiated refunds arrive as App Store Server Notifications V2 and append `apple_refund` entries (`-credits`). If the user already spent those credits, the cached balance may go negative.
- Negative balance is allowed in storage; new paid readings require `balance >= cost`, so a negative account simply cannot spend until it purchases/receives bonus credits. Document this in App Review notes and support macros.
- Voluntary refunds are handled by Apple; support may apply `admin_adjustment` ledger entries only with an audit event.
- Failed AI generations are always reversed (`failed_refund`); refunds for successfully delivered readings are not automatic — support can escalate.

## 8. Pre-launch validation checklist

- [ ] Measure actual Kimi input/output token distribution for each spread with real prompts and model settings.
- [ ] Plug measured cost per reading into §4 and confirm positive contribution margin at final App Store prices net of commission/tax.
- [ ] Confirm Small Business Program eligibility (15% vs 30%).
- [ ] Verify Kimi API pricing and terms at implementation and launch (pricing changes).
- [ ] Confirm referral cap and bonus economics with expected invite conversion.
- [ ] Set up cost/usage alerts in backend logs/monitoring before TestFlight.
