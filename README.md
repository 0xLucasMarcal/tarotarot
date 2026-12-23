# Tarot — iOS App

Native iPhone tarot experience: draw cards, receive AI-generated reflections from Kimi (behind a Supabase Edge Function), save readings, buy consumable credits with StoreKit 2, opt into push notifications and invite friends for bonus credits.

Source of truth for scope: [`Tarot_iOS_App_Development_Plan_English.pdf`](./Tarot_iOS_App_Development_Plan_English.pdf) (August 2026 planning draft).

## Status

| Milestone | Scope | Status |
| --- | --- | --- |
| **M0 — Product specification** | Deck/spreads, credit economics, AI schema, wireframes, data/privacy model | **Complete — see [`docs/`](./docs)** |
| M1 — iOS foundation | SwiftUI shell, navigation, design system, localization scaffold, API client, CI | **Complete — see [`ios/`](./ios)** |
| M2 — Auth & profile | Supabase, Sign in with Apple, guest state, profile, logout, deletion | **Complete — code + backend; needs a live Supabase project to activate** |
| M3 — Tarot experience | Deck data, draw logic, 1-card/3-card, animation, reading UI, history | **Complete — full 78-card deck, placeholder art, asset-ready** |
| M4 — Kimi intelligence | Edge Function, prompt v1, schema validation, retries, logging, safety | **Complete — needs `KIMI_API_KEY` secret + on-device test** |
| M5 — Credits & StoreKit | Ledger, products, transaction validation, failure recovery, refunds, sandbox tests | Built; not live (needs App Store products, Apple key and deploy) |
| M5.5 — Referrals & growth | Codes, Universal Links, landing page, state machine, reward ledger, limits, analytics | Planned |
| M6 — Localization & push | en + pt-BR, runtime locale, APNs, preferences, schedules | Planned |
| M7 — App Store readiness | Privacy, terms, disclosures, accessibility, analytics/crash, screenshots, TestFlight | Planned |

## M0 deliverables

- [`docs/product.md`](./docs/product.md) — V1 product specification: scope, journeys, spreads, reading rules, credits, referrals, notifications, localization, safety, analytics and acceptance criteria.
- [`docs/deck.md`](./docs/deck.md) — single-deck specification and the 78-card ID catalogue (en + pt-BR).
- [`docs/credit-economics.md`](./docs/credit-economics.md) — credit model, illustrative IAP catalogue, margin formula and pre-launch validation rules.
- [`docs/architecture.md`](./docs/architecture.md) — iOS + Supabase architecture, data model, ledger design, purchase verification, referral state machine, security, push and CI.
- [`docs/api.md`](./docs/api.md) — Edge Function contracts, auth, idempotency, error model and PostgREST read access.
- [`docs/wireframes.md`](./docs/wireframes.md) — screen inventory, ASCII wireframes, states and the complete install → reading → purchase → reading journey.
- [`docs/data-privacy.md`](./docs/data-privacy.md) — data inventory, retention, account deletion, AI data handling and App Privacy / policy outline.
- [`docs/schemas/`](./docs/schemas) — JSON Schemas for the `generate-reading` request and the Kimi structured output.
- [`supabase/migrations/0001_init.sql`](./supabase/migrations/0001_init.sql) — draft initial schema: tables, constraints, indexes, RLS and the new-user trigger (welcome bonus + referral code).
- [`supabase/prompts/`](./supabase/prompts) — draft v1 prompt and safety policy for M4 review.

## Repository layout

```text
tarot/  (this repository root)
├── ios/
│   ├── TarotTarot.xcodeproj/        # Xcode 27 JSON-format (.xcproj) project
│   └── TarotApp/
│       ├── App/                     # @main, AppState, RootView, MainTabView
│       ├── Features/                # Authentication, Home, Reading, History, Credits, Referrals, Settings
│       ├── Core/                    # API, Models, Persistence, Localization, DesignSystem, Analytics
│       └── Resources/               # Localizable.xcstrings (en + pt-BR), Assets.xcassets, deck.json
├── scripts/
│   └── generate_deck.py             # regenerates Resources/deck.json from the 78-card catalogue
├── Package.swift                    # local Swift package for unit tests (TarotCore + tests)
├── Tests/
│   └── TarotCoreTests/              # Swift Testing suite for deck/spreads/models
├── docs/
│   ├── product.md
│   ├── deck.md
│   ├── credit-economics.md
│   ├── architecture.md
│   ├── api.md
│   ├── wireframes.md
│   ├── data-privacy.md
│   └── schemas/
├── supabase/
│   ├── migrations/                  # Postgres schema + RLS (0001_init.sql)
│   ├── functions/                   # Edge Functions (apple-credential, delete-account)
│   └── prompts/                     # Versioned prompt drafts (seeded in M4)
└── .github/workflows/ci.yml         # iOS build + swift test
```

The app target is named **TarotApp**; the Xcode project file keeps its original `TarotTarot.xcodeproj` name. The target uses the Xcode 27 synchronized-folder model, so files under `ios/TarotApp/` are compiled automatically.

## M1 — iOS foundation (done)

- SwiftUI app shell: onboarding → mock Sign in with Apple → tab bar (Home / History / Store / Settings).
- Mock reading flow: choose spread → optional question → draw cards (with reversals) → generating → result.
- Design system (`Core/DesignSystem`): adaptive palette, card face, credit pill, buttons, surfaces.
- Localization scaffold (`Resources/Localizable.xcstrings`): English + pt-BR, live language switch in Settings.
- Typed API surface (`Core/API/APIClient`) with a `MockAPIClient`; the Supabase client lands in M2 behind the same protocol.
- CI build workflow (`.github/workflows/ci.yml`).

Build locally:

```bash
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
  xcodebuild -project ios/TarotTarot.xcodeproj -scheme TarotApp \
  -destination 'generic/platform=iOS Simulator' build
```

## M2 — Auth & profile (done)

- **iOS**: real Sign in with Apple via `ASAuthorization` (`AppleSignInService`), thin URLSession-based `SupabaseClient` (no third-party SDK), Keychain-persisted session with token refresh, profile fetch/update over PostgREST, guest state, logout, and in-app account deletion.
- **Backend**: `supabase/config.toml` (Apple provider), Edge Functions `apple-credential` (exchange + store Apple refresh token) and `delete-account` (revoke Apple token + hard-delete user), plus `_shared/` helpers (CORS/JSON/auth/JWT, Apple client-secret signing with `jose`).
- **Fallback**: `AppConfig` defaults to the linked production project; if you override `SupabaseURL`/`SupabasePublishableKey` to empty (Info.plist), the mock sign-in path is used instead.

Files: `Core/API/{AppConfig,Keychain,AuthModels,SupabaseClient}.swift`, `Features/Authentication/{AppleSignInService,SignInSheet,OnboardingView}.swift`, `Features/Settings/{SettingsView,ProfileEditorView}.swift`, `App/{AppState,RootView}.swift`.

### Connected to Supabase — `kjznzfxosaeihbgkiudc` (TaroTarot) ✅

Done and verified:

1. **Schema applied** (`supabase db push --remote`) — 14 tables + RLS + `handle_new_user` trigger (profile + 2 welcome credits + referral code on sign-up).
2. **Apple provider enabled** (`supabase config push`) — client ID `com.TaroTarot`.
3. **Edge Functions deployed** — `apple-credential`, `delete-account` (with `_shared/`). Verified reachable and returning our JSON error shape.
4. **App wired** — `AppConfig` points at the project using the publishable key (safe to embed); the GoTrue `id_token` grant path is confirmed active.

Remaining (needs your keys / Xcode — I can't do these from here):

1. **Set the Apple secrets** for account-deletion token revocation (sign-in works without them). In `supabase/.env` (gitignored) set `APPLE_SIWA_KEY_ID`, `APPLE_SIWA_TEAM_ID`, `APPLE_SIWA_CLIENT_ID=com.TaroTarot`, `APPLE_SIWA_PRIVATE_KEY` (the `.p8` key, with `-----BEGIN/END PRIVATE KEY-----` lines), then run `supabase secrets set --env-file supabase/.env`.
2. **Enable the Sign in with Apple capability** in Xcode (target → Signing & Capabilities → + Capability → Sign in with Apple).
3. **Test on a device** (or simulator signed into an Apple ID): sign in → relaunch (session restored) → edit profile → sign out → delete account.

Exit gate: sign in → relaunch → profile edits persist → sign out → delete account revokes the Apple token and removes server data. Run this end-to-end once the above three items are done.

## Local toolchain

- Xcode 27.3 (installed at `/Applications/Xcode.app`; `xcode-select` currently points at Command Line Tools, so prefix builds with `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer`).
- iOS Simulator runtime 27.3 is installed.
- `supabase` CLI 3.6.0 installed (`brew install supabase/tap/supabase`); linked to `kjznzfxosaeihbgkiudc`. `psql` not installed (not needed — use the CLI).

## Certificates & profiles (fastlane match)

`fastlane` + `match` own the signing assets, stored encrypted in a private repo: `git@github.com:0xLucasMarcal/tarotarot-certificates.git`.

```bash
cp fastlane/.env.example fastlane/.env   # fill in FASTLANE_USER and MATCH_PASSWORD
fastlane certs                            # first run: Apple ID + 2FA; creates/updates dev + App Store certs/profiles
fastlane certs_readonly                   # install existing certs/profiles without creating new ones (other machines/CI)
```

- Keep `MATCH_PASSWORD` in your password manager; without it the certs repo can't be decrypted.
- Xcode signing is manual: Debug uses `match Development com.TaroTarot`, Release uses `match AppStore com.TaroTarot`. Add new devices in the Developer Portal, then re-run `fastlane certs` to regenerate the development profile.
- CI later: set `MATCH_PASSWORD` and `FASTLANE_USER` (or use an App Store Connect API key) and run `fastlane certs_readonly`.

## TestFlight

1. Create an **App Store Connect API key** (App Store Connect → Users and Access → Integrations → App Store Connect API → Team Keys → +). Download the `.p8` once, note the Issuer ID + Key ID, and save `fastlane/api_key.json` (gitignored):

   ```json
   { "key_id": "KEYID", "issuer_id": "ISSUERID",
     "key": "-----BEGIN PRIVATE KEY-----\n...\n-----END PRIVATE KEY-----",
     "in_house": false }
   ```

2. Create the App Store Connect app record once: `fastlane produce_app`
3. Bump `CURRENT_PROJECT_VERSION` in `ios/TarotTarot.xcodeproj/project.xcproj` for each new build, then upload: `fastlane beta`

The `beta` lane archives with the `match AppStore com.TaroTarot` profile (manual signing), exports an App Store IPA, and uploads it to TestFlight (export compliance pre-answered: no encryption).

## M3 — Tarot experience (done)

- **Full 78-card deck** (`ios/TarotApp/Resources/deck.json`, generated by `scripts/generate_deck.py`): 22 major + 56 minor, stable IDs, en + pt-BR names, loaded at launch (`Core/Models/Deck.swift`) and validated in DEBUG builds.
- **Draw logic**: cryptographically-secure shuffle without replacement, independent reversal orientation, respecting the global reversals setting.
- **Card rendering** (`TarotCardFace`): renders real art from the asset catalog when present, otherwise a themed placeholder (suit symbol + localized name); reversed = 180° rotation; 3D flip reveal animation (respects Reduce Motion).
- **Localized card names** follow the app language in the draw view and reading detail.
- **Asset-ready**: drop imagesets named `card_<id>` into `Assets.xcassets` to replace the placeholder — see `docs/deck.md` → "Adding real card art".

## Testing

Unit tests run against the app's **exact same source files** via a local Swift package (no `.xcproj` test-target changes needed, since the Xcode 27 JSON format doesn't expose one I can hand-edit safely):

```bash
swift test
```

`Package.swift` defines a `TarotCore` library target pointing at `ios/TarotApp/Core/Models/` (Foundation-only logic) and a `Tests/TarotCoreTests/` Swift Testing suite. It covers deck integrity (78 unique cards, 22/14×4 counts, pt-BR diacritics), draw logic (count, no replacement, reversals), localization, and spread costs. CI runs it in the `core-tests` job.

## M4 — Kimi intelligence (done)

- **`generate-reading` Edge Function** (`supabase/functions/generate-reading/`) with `_shared/` modules: `deck` (78-card validation + localized names), `prompts` (tarot-v1 + safety-v1), `validate` (request + strict output schema/cross-check), `models` (`TarotModel` → `KimiTarotModel` OpenAI-compatible / `MockTarotModel`).
- **Server-authoritative credits**: migration `0002_reading_rpcs.sql` adds `create_reading_reservation` (atomic pending-reading insert + debit, idempotent via `request_id`, row-locked), `finalize_reading`, and `fail_reading` (exact-once reversal). All callable only by `service_role`.
- **One repair retry** on schema/validation failure; on generation failure the reservation is reversed and `502 ai_generation_failed` returned (no permanent credit loss).
- **iOS**: `Reading`/`ReadingCard` are now `Codable`; `SupabaseClient.generateReading` calls the endpoint; `AppState` routes signed-in reads through the real backend (with `ReadingError` → localized alerts) and keeps the mock path for guests/dev.

### Go live (Kimi) — ✅ live

`KIMI_API_KEY` is set; the provider defaults to **`kimi-k3`** with `reasoning_effort=low` (the `max` default takes 60–90s per reading). Override via `supabase secrets set KIMI_MODEL=... KIMI_REASONING_EFFORT=high` if you prefer `kimi-k3.1-pro` or deeper reasoning. The function lists your available models in the error if the configured one is ever retired; Kimi's concurrency limit is 1 per account, so overlapping requests wait their turn (bounded by a 135s budget, then refunded).

Testing without Apple: enable anonymous sign-ins (already on) and use the **"Sign in anonymously (debug)"** button in DEBUG builds — it creates a real session, so a draw hits the real Kimi pipeline. (The "Sign in for testing (debug)" button is a local mock only.) `AI_PROVIDER=mock` is still available for zero-cost deterministic output.

## Next step

Take **M5 — Credits & StoreKit** live:

1. Create the consumables `credits.small`, `credits.medium` and `credits.large` in App Store Connect (needs an active Paid Apps Agreement).
2. Create an In-App Purchase key and set `APPLE_ISSUER_ID`, `APPLE_KEY_ID` and `APPLE_PRIVATE_KEY` as Supabase secrets.
3. Apply migration 0005 and deploy `verify-purchase` and `apple-webhook`, then set the webhook URL in App Store Connect.
4. Test a purchase and a refund in the sandbox, and update the "planned" purchase wording on the legal pages.
