# TaroTarot website

Static HTML and CSS. No build step, no JavaScript.

| File | Purpose |
| --- | --- |
| `index.html` | Landing page |
| `privacy.html`, `terms.html`, `support.html` | Legal and support pages |
| `style.css` | Styles for every page |
| `logo.svg` | Logo and favicon, copied from the app's `LaunchLogo-dark.svg` |
| `_redirects` | Cloudflare rule that serves the landing page for `/r/<code>` |
| `.assetsignore` | Files that are not published, such as this one |

## Preview locally

From the repository root:

```bash
python3 -m http.server 8000 --directory site
```

Open <http://localhost:8000>. Use a server rather than opening the files directly, because paths start at `/`.

Python does not support the extensionless URLs or `/r/<code>`; check those on the live site.

## Deploy

The site is live at <https://tarot.velocitytools.ai>. From the repository root (needs Node):

```bash
npm install -g cf
```

```bash
cf auth login
```

```bash
cf deploy ./site
```

`cloudflare.config.ts` sets the project name and domain. Pushing to Git does not deploy the site.

Cloudflare serves `privacy.html` at `/privacy`, and the same for the other pages, which matches the links in the app.

Keep Cloudflare Web Analytics off. The privacy policy says this site has no analytics and sets no cookies, so also check that before enabling other Cloudflare features such as bot protection.

## Changing the domain

Replace `tarot.velocitytools.ai` in:

| URL | Where |
| --- | --- |
| `/` | `site/index.html` (`canonical` and `og:url`), `cloudflare.config.ts` |
| `/privacy` | `site/privacy.html` (`canonical`), `ios/TarotApp/Features/Settings/SettingsView.swift` |
| `/terms` | `site/terms.html` (`canonical`), `ios/TarotApp/Features/Settings/SettingsView.swift` |
| `/support` | `site/support.html` (`canonical`), `ios/TarotApp/Features/Settings/SettingsView.swift` |
| `/r/<code>` | `ios/TarotApp/Features/Referrals/ReferralsView.swift` (also the bare-domain fallback on the next line) |

Keep the old domain working while released app versions still link to it. The support email, `support@velocitytools.ai`, is in `privacy.html`, `terms.html` and `support.html`.

## Before the App Store launch

- Replace the App Store placeholder in `index.html`. Change `<span class="store">…</span>` to `<a class="store" href="https://apps.apple.com/app/id<APP_ID>">Download on the App Store</a>`.
- Set the privacy and support URLs in App Store Connect.
