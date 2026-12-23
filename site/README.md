# TaroTarot website

Static HTML and CSS. No build step, no JavaScript.

| File | Purpose |
| --- | --- |
| `index.html` | Landing page |
| `privacy.html`, `terms.html`, `support.html` | Legal and support pages |
| `style.css` | Styles for every page |
| `logo.svg` | Logo and favicon, copied from the app's `LaunchLogo-dark.svg` |
| `_redirects` | Cloudflare rule that serves the landing page for `/r/<code>` |

## Preview locally

From the repository root:

```bash
python3 -m http.server 8000 --directory site
```

Open <http://localhost:8000>. Use a server rather than opening the files directly, because paths start at `/`.

Python does not support the extensionless URLs or `/r/<code>`. To test those as Cloudflare serves them (needs Node):

```bash
npx wrangler pages dev site
```

## Deploy to Cloudflare Pages

With the CLI:

```bash
npx wrangler pages deploy site --project-name tarotarot
```

Or connect the Git repository in the Cloudflare dashboard with no build command and `site` as the output directory.

Cloudflare serves `privacy.html` at `/privacy`, and the same for the other pages, which matches the links in the app.

Keep Cloudflare Web Analytics off. The privacy policy says this site has no analytics and sets no cookies, so also check that before enabling other Cloudflare features such as bot protection.

## Before launch: swap the placeholders

Replace `https://tarot.example` with the real domain:

| URL | Where |
| --- | --- |
| `https://tarot.example/` | `site/index.html` (`canonical` and `og:url`) |
| `https://tarot.example/privacy` | `site/privacy.html` (`canonical`), `ios/TarotApp/Features/Settings/SettingsView.swift` |
| `https://tarot.example/terms` | `site/terms.html` (`canonical`), `ios/TarotApp/Features/Settings/SettingsView.swift` |
| `https://tarot.example/support` | `site/support.html` (`canonical`), `ios/TarotApp/Features/Settings/SettingsView.swift` |
| `https://tarot.example/r/<code>` | `ios/TarotApp/Features/Referrals/ReferralsView.swift` (also the bare-domain fallback on the next line) |

Also replace:

- `support@tarot.example` in `privacy.html`, `terms.html` and `support.html`, with an inbox that works.
- The App Store placeholder in `index.html`. Change `<span class="store">…</span>` to `<a class="store" href="https://apps.apple.com/app/id<APP_ID>">Download on the App Store</a>`.
- “The developer of TaroTarot” in `privacy.html` and `terms.html`, with your legal name or company.
- The privacy and support URLs in App Store Connect.

Find anything left over, from the repository root:

```bash
grep -rn "tarot\.example" site ios
```
