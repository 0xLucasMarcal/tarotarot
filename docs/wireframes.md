# Wireframes & Screen Flows — V1

> Status: **M0 specification** — low-fidelity ASCII wireframes for iPhone (portrait, ~393×852 pt). Visual design tokens and final art land in M1/M3.

## 1. Navigation map

```text
Launch
  └─ Onboarding (first launch only) ──► Sign in with Apple (optional here)
        │
        ▼
Root
  ├─ Not signed in: Guest Home (draw cards locally; AI/history/store/referrals gated by sign-in sheet)
  └─ Signed in: TabView
        ├─ Home ──► Spread Picker ──► Question ──► Draw/Reveal ──► Generating ──► Reading Result
        │   ├────► Daily Card (same flow, no question)
        │   ├────► Credit Store (sheet)
        │   └────► Referrals (push)
        ├─ History ──► Reading Detail ──► Delete confirmation
        ├─ Credits (Store) ──► StoreKit purchase sheet
        └─ Settings ──► Profile · Language · Reversals · Notifications · Legal · Delete Account · Sign Out
              └────► Referrals · Credit ledger
```

Deep links: `https://<domain>/r/<CODE>` (Universal Link → onboarding/sign-in with code), `tarot://daily`, `tarot://referrals`, `tarot://home`.

---

## 2. W1 — Onboarding (first launch, 3 pages)

```text
┌─────────────────────────────────────┐
│                              Skip   │
│                                     │
│          [illustration: cards]      │
│                                     │
│   A quiet moment for reflection     │
│                                     │
│   Draw cards, notice what comes up, │
│   and save your reflections.        │
│                                     │
│   ● ○ ○                             │
│                                     │
│  ┌───────────────────────────────┐  │
│  │          Continue             │  │
│  └───────────────────────────────┘  │
└─────────────────────────────────────┘
```

Page 2: how readings work (1-card, 3-card, daily card free; credits for AI readings; prices shown in store).
Page 3: transparency & safety (“AI-generated reflections; entertainment/not journaling replacement for professional advice”; privacy summary + links; language picker defaulting to device locale).

**Continue** → if signed in state unknown, show Guest Home with sign-in prompt banner. **Skip** goes to page 3 (same destination).

---

## 3. W2 — Sign in with Apple (sheet or full-screen)

```text
┌─────────────────────────────────────┐
│  ✕                                  │
│                                     │
│  [app mark]                         │
│                                     │
│  Save readings. Get 2 credits.      │
│                                     │
│  Sign in with Apple to generate     │
│  AI readings, save history, buy     │
│  credits and invite friends.        │
│                                     │
│  ┌───────────────────────────────┐  │
│  │   Sign in with Apple        │  │
│  └───────────────────────────────┘  │
│                                     │
│  Continue as guest                  │
│                                     │
│  By continuing you agree to Terms   │
│  and Privacy Policy.                │
└─────────────────────────────────────┘
```

States: loading (spinner over button, disabled), error banner with retry, success → sheet dismisses, profile created, `+2` credited, balance pill updates to “2 credits”.

Also used as contextual gate: tapping **Reveal reading** as guest opens this sheet with a header that explains the current draw will continue after sign-in (draw state preserved in memory; if user cancels, returns to draw screen).

---

## 4. W3 — Home (signed in)

```text
┌─────────────────────────────────────┐
│  Good evening, Luna      ◉ 2 credits│
│                                     │
│  ┌───────────────────────────────┐  │
│  │  DAILY CARD          Free     │  │
│  │  ┌───┐                        │  │
│  │  │ ? │  Your card is waiting  │  │
│  │  └───┘  Tap to draw           │  │
│  │              [ Draw card → ]  │  │
│  └───────────────────────────────┘  │
│                                     │
│  Choose a reading                   │
│  ┌──────────────┐ ┌──────────────┐  │
│  │  ┌────┐      │ │  ┌────┐      │  │
│  │  │ 1  │      │ │  │ 3  │      │  │
│  │  └────┘      │ │  └────┘      │  │
│  │ One-card     │ │ Three-card   │  │
│  │ 1 credit     │ │ 2 credits    │  │
│  │ [Start]      │ │ [Start]      │  │
│  └──────────────┘ └──────────────┘  │
│                                     │
│  Recent reading              See all│
│  ┌───────────────────────────────┐  │
│  │ Three-card · A gentler path   │  │
│  │ Yesterday                     │  │
│  └───────────────────────────────┘  │
│  ┌───────────────────────────────┐  │
│  │ Invite a friend → 3 credits   │  │
│  └───────────────────────────────┘  │
│                                     │
├──────────┬──────────┬───────┬───────┤
│  Home    │ History  │ Store │Settings│
└──────────┴──────────┴───────┴───────┘
```

- Balance pill: opens Credits tab/sheet; turns negative styling if balance < 0 (“−3 credits · Top up”).
- Daily card card-state when drawn today: shows card name + thumbnail, “Come back in 14h 22m”, tapping opens saved daily reading.
- If daily reading is in-flight: button shows generating state.
- Recent reading is last completed reading; hidden if none.
- Referral banner hidden if user has 5 rewarded referrals this month (shows “5/5 this month” on Referrals screen).
- Guest Home: same layout but balance pill shows “Sign in”, reading cards show “Sign in to start” gates; no recent reading/referral banner; drawing is allowed through to reveal gate.

---

## 5. W4 — Spread picker & question

Actually spread choice happens from Home cards; this screen is the **question** step for `one_card` / `three_card` (daily skips it).

```text
┌─────────────────────────────────────┐
│  ‹ Back      Three-card     1 of 3  │
│                                     │
│  Past · Present · Future            │
│  ┌────────┐  ┌────────┐  ┌────────┐ │
│  │   ?    │  │   ?    │  │   ?    │ │
│  └────────┘  └────────┘  └────────┘ │
│  Cost: 2 credits · Balance 2        │
│                                     │
│  What would you like to reflect on? │
│  (optional)                         │
│  ┌───────────────────────────────┐  │
│  │ What can help me approach     │  │
│  │ this transition with balance? │  │
│  │                               │  │
│  └───────────────────────────────┘  │
│  60 / 500                           │
│                                     │
│  Reversals: On (change in Settings) │
│                                     │
│  ┌───────────────────────────────┐  │
│  │        Draw cards →           │  │
│  └───────────────────────────────┘  │
└─────────────────────────────────────┘
```

- If balance < cost: primary button becomes “Get credits” → opens store sheet; secondary “Not now”.
- Welcome balance for new users is 2, so both 1-card and 3-card are available for first reading.
- Reversals line is read-only here; changing it in Settings updates global preference and is reflected on return.
- Keyboard dismisses on scroll/tap; question optional and trimmed; max 500 chars.

---

## 6. W5 — Draw & reveal

```text
Write for three_card (1-card and daily analogous, 1 slot):

┌─────────────────────────────────────┐
│  ✕          Draw your cards   2/3   │
│                                     │
│   Past       Present       Future   │
│  ┌──────┐   ┌──────┐    ┌──────┐    │
│  │ back │   │ back │    │  ?   │    │
│  │  of  │   │  of  │    │ tap  │    │
│  │ card │   │ card │    │      │    │
│  └──────┘   └──────┘    └──────┘    │
│                                     │
│   Deck ──► [back of card stack]     │
│                                     │
│  Tap a slot, then tap the deck to   │
│  draw. (Or tap deck to auto-draw.)  │
│                                     │
│  Reversals are on  ·  Change        │
│                                     │
│  ┌───────────────────────────────┐  │
│  │      Reveal reading (2 cr)    │  │
│  └───────────────────────────────┘  │
└─────────────────────────────────────┘
```

- Tap deck/slot draws next card with flip animation (shuffle + haptic); reversed cards render rotated 180° with a small “Reversed” badge.
- Cards drawn without replacement by client RNG; stored in memory with orientation.
- `Reveal reading` disabled until all slots filled. Shows cost / “Free” for daily.
- Guest: tapping Reveal opens W2 sign-in sheet; after sign-in same cards are submitted with a new `request_id`.
- Reduced motion: instant swap/fade instead of flip; haptics optional.

---

## 7. W6 — Generating state

```text
┌─────────────────────────────────────┐
│                                     │
│         [pulsing card / moon]       │
│                                     │
│      Reading the cards…             │
│                                     │
│   This usually takes 5–15 seconds.  │
│                                     │
│   ▓▓▓▓▓▓▓▓░░░░░░░░                  │
│                                     │
│   Tip: Tarot is a mirror, not a     │
│   forecast — notice what resonates. │
│                                     │
│           Cancel                    │
└─────────────────────────────────────┘
```

- No fake percentage; indeterminate progress with rotating reflective tips.
- App holds one `request_id` for this attempt. Network timeout/backgrounding: on return, retry with same `request_id` resolves to completed/`request_in_progress`/`request_failed`.
- Cancel: dismisses UI only; server completes and saves if successful; credits handled server-side. If the reading completes after cancel, it appears in History (and a subtle “Your reading is ready” state on Home if still foregrounded).
- Failure: replaces content with error state:
  - `ai_generation_failed`: “The cards didn’t come through clearly. Your credits were not charged.” Buttons: **Try again** (new `request_id`), **Back to home**.
  - `insufficient_credits`: “You need 2 credits for this reading.” Buttons: **Get credits** (store sheet), **Back**.
  - Offline: “You’re offline. Reconnect to finish your reading.” Retry with same `request_id`.

---

## 8. W7 — Reading result

```text
┌─────────────────────────────────────┐
│  ‹ Home        Three-card        ⋯  │
│                                     │
│  A gentler way through change       │
│  [Past]      [Present]    [Future]  │
│  ┌──────┐    ┌──────┐     ┌──────┐  │
│  │Hermit│    │Tower ↺│     │ Star │  │
│  └──────┘    └──────┘     └──────┘  │
│  The Hermit  The Tower     The Star │
│  (upright)   (reversed)    (upright)│
│                                     │
│  Overview                           │
│  Short summary paragraph…           │
│                                     │
│  The Hermit — Past                  │
│  Interpretation text…               │
│                                     │
│  The Tower — Present (reversed)     │
│  Interpretation text…               │
│                                     │
│  The Star — Future                  │
│  Interpretation text…               │
│                                     │
│  Putting it together                │
│  Synthesis text…                    │
│                                     │
│  ┌───────────────────────────────┐  │
│  │ A question to sit with        │  │
│  │ Reflection question…          │  │
│  └───────────────────────────────┘  │
│                                     │
│  Closing thought                    │
│  Closing text…                      │
│                                     │
│  Saved to history · 2 credits used  │
│  For reflection and entertainment.  │
│                                     │
│  ┌───────────────────────────────┐  │
│  │      Start another reading    │  │
│  └───────────────────────────────┘  │
└─────────────────────────────────────┘
```

- `⋯` menu: Share (system share sheet with text reading, no private question by default? **DECISION:** share includes cards/title, question excluded unless toggle), Delete reading (confirmation), Copy text.
- Daily card result uses title “Today’s card” style, no cost line (“Free · Saved to history”).
- Plain-text rendering with Dynamic Type; card art accessible labels “The Tower, reversed, Present”.
- Saved automatically on success; balance refresh reflected in Home.

---

## 9. W8 — History list & detail

```text
W8a History (tab)                    W8b Detail (same content as W7 read-only)
┌─────────────────────────────────────┐
│  History                            │
│                                     │
│  ┌───────────────────────────────┐  │
│  │ Today · Daily card            │  │
│  │ The Star (upright)       Free │  │
│  └───────────────────────────────┘  │
│  ┌───────────────────────────────┐  │
│  │ Yesterday · Three-card        │  │
│  │ A gentler way through change  │  │
│  │ 2 credits                     │  │
│  └───────────────────────────────┘  │
│  ┌───────────────────────────────┐  │
│  │ Dec 12 · One-card             │  │
│  │ A quiet beginning        1 cr │  │
│  └───────────────────────────────┘  │
│                                     │
│  (load more on scroll, 20/page)     │
├──────────┬──────────┬───────┬───────┤
│  Home    │ History  │ Store │Settings│
└──────────┴──────────┴───────┴───────┘
```

- Empty state: illustration + “Your saved readings will appear here.” + **Start a reading** button.
- Swipe-to-delete or detail `⋯` → Delete reading → confirmation alert: “Delete this reading? This cannot be undone. Credits already used are not refunded.”
- Failed/pending readings are not listed.
- Logout/account deletion clears local cache and history.

---

## 10. W9 — Credit Store & purchase states

```text
┌─────────────────────────────────────┐
│  Credits                            │
│                                     │
│  Your balance                       │
│        ◉ 2 credits                  │
│                                     │
│  ┌───────────────────────────────┐  │
│  │ 10 credits          $1.99     │  │
│  │ Entry pack                    │  │
│  └───────────────────────────────┘  │
│  ┌───────────────────────────────┐  │
│  │ 30 credits          $4.99     │  │
│  │ Most popular                  │  │
│  └───────────────────────────────┘  │
│  ┌───────────────────────────────┐  │
│  │ 100 credits        $12.99     │  │
│  │ Best value                    │  │
│  └───────────────────────────────┘  │
│                                     │
│  Credits are used for AI readings:  │
│  one-card = 1 · three-card = 2.     │
│  Daily card is free. Purchases are  │
│  tied to your account.              │
│                                     │
│  [ Sync purchases ]   [ Terms ]     │
└─────────────────────────────────────┘
```

Purchase state flow:
1. **Product selected** → StoreKit sheet appears (price always from StoreKit localized `displayPrice`).
2. **Purchasing** → button spinner, store disabled.
3. **Pending** (Ask to Buy / SCA) → banner “Waiting for approval. We’ll add credits when it’s approved.” Listener finishes later.
4. **Verified & server confirmed** → success sheet/checkmark: “+30 credits added · New balance 32”; store refreshes balance.
5. **User cancelled** → silent return, no error banner.
6. **StoreKit unverified / server rejected** → error alert with localized message + support link; no local credit grant.
7. **Network/server failure after Apple purchase** → “Purchase received, confirming with the server…” retry loop; transaction remains unfinished and automatically retries on launch; balance stays server-authoritative.
8. **Products failed to load** → inline error “Couldn’t load store” + Retry.
9. `Sync purchases` reconciles unfinished transactions and explains consumables can't be restored by Apple; credits stay in account.

Balance negative state: headline balance shown as “−3 credits” with explanation “A refund adjusted your balance. Buy credits to keep going.” (support link).

---

## 11. W10 — Referrals

```text
┌─────────────────────────────────────┐
│  ‹ Settings      Invite friends     │
│                                     │
│  ┌───────────────────────────────┐  │
│  │  Earn 3 bonus credits         │  │
│  │  when a new friend completes  │  │
│  │  their first reading.         │  │
│  └───────────────────────────────┘  │
│                                     │
│  Your code                          │
│  ┌───────────────────────────────┐  │
│  │          LUNA7K      [Copy]   │  │
│  └───────────────────────────────┘  │
│                                     │
│  ┌───────────────────────────────┐  │
│  │          Share invite         │  │
│  └───────────────────────────────┘  │
│                                     │
│  This month: 2 / 5 rewarded         │
│                                     │
│  Friends                            │
│  ┌───────────────────────────────┐  │
│  │ Friend 1 · Pending            │  │
│  │ Friend 2 · Reward sent (+3)   │  │
│  └───────────────────────────────┘  │
│                                     │
│  Bonus credits have no cash value   │
│  and can’t be transferred. Max 5    │
│  rewarded referrals per month.      │
└─────────────────────────────────────┘
```

- Share uses system share sheet with link `https://<domain>/r/LUNA7K` and localized invite text.
- Referred user onboarding variant: if app opened via Universal Link or code entered, show “Invited by a friend? Enter code” field (prefilled if link) with **Apply code**. On apply success: “Invite code applied! Complete your first reading to unlock your friend’s bonus.” Error codes map to localized messages (invalid code, already claimed, not eligible, self).
- If referred user has no referrer yet, code field is available in Referrals screen (post-sign-in) until window closes; hidden once claimed.
- Referral list shows display name/initial or “Friend” (no email/private relay exposure) + status (`pending`, `qualified`, `rewarded`, `rejected`).
- Reward push deep-links here; reward also reflected in ledger/balance.

---

## 12. W11 — Settings, notifications & account

```text
┌─────────────────────────────────────┐
│  Settings                           │
│                                     │
│  [avatar] Luna                      │
│           Signed in with Apple      │
│                                     │
│  ACCOUNT                            │
│  Profile                      ›     │
│  Invite friends               ›     │
│  Credit history               ›     │
│                                     │
│  READINGS                           │
│  Language              English ›    │
│  Reversals              On  [●]     │
│                                     │
│  NOTIFICATIONS                      ›
│  Daily card              Off  [○]   │
│  Reading reminder        Off  [○]   │
│  Referral rewards        On   [●]   │
│  Preferred time          9:00 AM ›  │
│  (System notifications: Allowed)    │
│                                     │
│  ABOUT                              │
│  Privacy policy               ›     │
│  Terms of use                 ›     │
│  Support                      ›     │
│                                     │
│  Sign out                           │
│  Delete account                     │
└─────────────────────────────────────┘
```

- **Language** row opens picker: English / Português (Brasil). Immediate UI change; updates profile locale when signed in; affects future readings only.
- **Reversals** toggle updates profile setting; if guest, local preference.
- **Notifications**: if OS permission not determined, toggling any category shows contextual pre-permission explanation then system prompt; if denied, row shows “Open iOS Settings”. Category toggles update preferences via PostgREST `PATCH` or `register-device` if token exists. Preferred time picker (hour or daypart) updates preferences; timezone shown as footnote and refreshed from system.
- **Credit history**: ledger list (delta, source localized, date, balance after); read-only.
- **Sign out**: clears session/cache, deactivates APNs token; returns to Guest Home.
- **Delete account**: red row → confirmation screen:
  ```text
  ┌─────────────────────────────────────┐
  │  Delete account?                    │
  │                                     │
  │  This permanently deletes your      │
  │  profile, saved readings, credits,  │
  │  purchases and referral data.       │
  │  This cannot be undone.             │
  │                                     │
  │  [ Cancel ]   [ Delete account ]    │
  └─────────────────────────────────────┘
  ```
  Calls `delete-account` with `confirm: "DELETE"`; loading state; on success clears local data and returns to onboarding/guest. Failure keeps user signed in with error and retry/support.

---

## 13. W12 — Global states

| State | Presentation |
| --- | --- |
| Offline, signed in | Cached profile/history visible where available; generation/purchase disabled with offline banner and retry; reads show error with retry |
| Loading reads | Subtle skeleton rows (history/profile), not blocking spinners |
| Session expired | Supabase refresh automatic; if refresh fails, route to sign-in sheet preserving current draft/draw in memory |
| Push permission denied | Non-blocking settings notice + Open iOS Settings |
| Store unavailable | Store tab shows error + Retry + support; balance still visible |
| Maintenance/degraded | Edge functions return safe errors; app shows localized generic retry state; no credit loss |
| Dynamic Type / VoiceOver | All layouts scroll/wrap; card labels include name, orientation, position; toggles have values; alerts announce |

---

## 14. End-to-end journey: install → reading → purchase → reading

```text
1. Install & launch
   Onboarding (W1) → Guest Home.
2. First reading (free path)
   Tap Three-card (W3) → optional question (W4) → draw 3 cards (W5)
   → Reveal → Sign in with Apple (W2) → account created via handle_new_user:
     profile, credit_balances, +2 welcome_bonus ledger entry, referral code, prefs
   → generate-reading (request_id, three_card, locale, 3 cards)
     → server reserves 2 credits (balance 2 → 0, ledger -2 three_card_read)
     → Kimi prompt v1/safety v1 → schema validation → reading completed + saved
   → Reading Result (W7), balance pill shows 0; history list has the reading.
3. Exhausted balance
   Tap One-card (W3) → question (W4) → Draw cards → draws 1 card
   → Reveal → generate-reading returns 402 insufficient_credits (required 1, balance 0)
   → app shows “Get credits” → Credit Store sheet (W9).
4. Purchase credits
   Select 30-credit pack (credits.medium) → StoreKit sheet (price from StoreKit)
   → Apple returns verified transaction JWS (appAccountToken = user id)
   → verify-purchase: verify JWS, record purchase, ledger +30 purchase (balance 30)
   → transaction.finish() → Store shows “+30 credits added · New balance 30”.
5. Second (paid) reading
   Close store, return to draw draft (cards preserved) or start again
   → Reveal → generate-reading with same/retained request_id?
     (after 402 the request_id was not consumed; app keeps it or generates fresh)
   → server reserves 1 credit (balance 30 → 29, ledger -1 one_card_read)
   → Kimi call → validation → reading completed + saved → W7 shows reading,
     “Saved to history · 1 credit used”, balance pill 29.
6. Failure path
   If step 5 Kimi output fails schema after retry:
   → reading marked failed, ledger +1 failed_refund (balance back to 30),
     error banner “The cards didn’t come through clearly. Your credits were not
     charged.” [Try again] with a new request_id.
7. Referral path (optional)
   Share link → friend installs/signs in → claim-referral pending → friend completes
   first three_card/one_card reading → referral qualified → rewarded → referrer
   ledger +3 referral_reward (balance 29 → 32) → optional push.
```

All screens, API calls, ledger mutations, error states and exit gates for the M0 journey are covered above and in [`product.md`](./product.md), [`api.md`](./api.md), [`architecture.md`](./architecture.md).
