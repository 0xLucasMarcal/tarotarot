# Deck Specification — v1

## Rules

- **One deck, 78 cards:** 22 Major Arcana + 56 Minor Arcana (4 suits × 14 ranks).
- **Artwork:** original or licensed Rider-Waite-inspired art. Final artwork and licensing must be cleared before App Store submission. The 1909 Rider-Waite structure is public domain in the United States; confirm jurisdiction and do not copy a specific modern deck's protected artwork.
- **Stable IDs:** lower-kebab-case, immutable once shipped. Never derive interpretation logic from localized names.
- **Orientations:** `upright` and `reversed`; reversals configurable globally (`profiles.reversals_enabled`, default on).
- **Positions by spread:**
  - `daily`: `[0: Today]`
  - `one_card`: `[0: Guidance]`
  - `three_card`: `[0: Past, 1: Present, 2: Future]`
- **Localized names:** display names below are used in UI and passed to the AI prompt in the request locale. The AI output schema still returns the canonical `card` name matching the locale used for the request; backend validation maps `card_id` ↔ displayed name.
- **Card count:** 78 unique IDs; duplicates in a single reading are rejected by the backend.

## ID conventions

- Major: `major-{00..21}-{slug}`
- Minor: `{suit}-{01..14}-{rank-slug}`
  - `suit`: `wands` (Paus), `cups` (Copas), `swords` (Espadas), `pentacles` (Ouros)
  - `rank-slug`: `01-ace`, `02-two`, `03-three`, `04-four`, `05-five`, `06-six`, `07-seven`, `08-eight`, `09-nine`, `10-ten`, `11-page`, `12-knight`, `13-queen`, `14-king`

## Major Arcana (22)

| Card ID | English | Português (pt-BR) |
| --- | --- | --- |
| `major-00-fool` | The Fool | O Louco |
| `major-01-magician` | The Magician | O Mago |
| `major-02-high-priestess` | The High Priestess | A Sacerdotisa |
| `major-03-empress` | The Empress | A Imperatriz |
| `major-04-emperor` | The Emperor | O Imperador |
| `major-05-hierophant` | The Hierophant | O Hierofante |
| `major-06-lovers` | The Lovers | Os Enamorados |
| `major-07-chariot` | The Chariot | O Carro |
| `major-08-strength` | Strength | A Força |
| `major-09-hermit` | The Hermit | O Eremita |
| `major-10-wheel-of-fortune` | Wheel of Fortune | A Roda da Fortuna |
| `major-11-justice` | Justice | A Justiça |
| `major-12-hanged-man` | The Hanged Man | O Pendurado |
| `major-13-death` | Death | A Morte |
| `major-14-temperance` | Temperance | A Temperança |
| `major-15-devil` | The Devil | O Diabo |
| `major-16-tower` | The Tower | A Torre |
| `major-17-star` | The Star | A Estrela |
| `major-18-moon` | The Moon | A Lua |
| `major-19-sun` | The Sun | O Sol |
| `major-20-judgement` | Judgement | O Julgamento |
| `major-21-world` | The World | O Mundo |

## Minor Arcana — Wands / Paus (14)

| Card ID | English | Português (pt-BR) |
| --- | --- | --- |
| `wands-01-ace` | Ace of Wands | Ás de Paus |
| `wands-02-two` | Two of Wands | Dois de Paus |
| `wands-03-three` | Three of Wands | Três de Paus |
| `wands-04-four` | Four of Wands | Quatro de Paus |
| `wands-05-five` | Five of Wands | Cinco de Paus |
| `wands-06-six` | Six of Wands | Seis de Paus |
| `wands-07-seven` | Seven of Wands | Sete de Paus |
| `wands-08-eight` | Eight of Wands | Oito de Paus |
| `wands-09-nine` | Nine of Wands | Nove de Paus |
| `wands-10-ten` | Ten of Wands | Dez de Paus |
| `wands-11-page` | Page of Wands | Valete de Paus |
| `wands-12-knight` | Knight of Wands | Cavaleiro de Paus |
| `wands-13-queen` | Queen of Wands | Rainha de Paus |
| `wands-14-king` | King of Wands | Rei de Paus |

## Minor Arcana — Cups / Copas (14)

| Card ID | English | Português (pt-BR) |
| --- | --- | --- |
| `cups-01-ace` | Ace of Cups | Ás de Copas |
| `cups-02-two` | Two of Cups | Dois de Copas |
| `cups-03-three` | Three of Cups | Três de Copas |
| `cups-04-four` | Four of Cups | Quatro de Copas |
| `cups-05-five` | Five of Cups | Cinco de Copas |
| `cups-06-six` | Six of Cups | Seis de Copas |
| `cups-07-seven` | Seven of Cups | Sete de Copas |
| `cups-08-eight` | Eight of Cups | Oito de Copas |
| `cups-09-nine` | Nine of Cups | Nove de Copas |
| `cups-10-ten` | Ten of Cups | Dez de Copas |
| `cups-11-page` | Page of Cups | Valete de Copas |
| `cups-12-knight` | Knight of Cups | Cavaleiro de Copas |
| `cups-13-queen` | Queen of Cups | Rainha de Copas |
| `cups-14-king` | King of Cups | Rei de Copas |

## Minor Arcana — Swords / Espadas (14)

| Card ID | English | Português (pt-BR) |
| --- | --- | --- |
| `swords-01-ace` | Ace of Swords | Ás de Espadas |
| `swords-02-two` | Two of Swords | Dois de Espadas |
| `swords-03-three` | Three of Swords | Três de Espadas |
| `swords-04-four` | Four of Swords | Quatro de Espadas |
| `swords-05-five` | Five of Swords | Cinco de Espadas |
| `swords-06-six` | Six of Swords | Seis de Espadas |
| `swords-07-seven` | Seven of Swords | Sete de Espadas |
| `swords-08-eight` | Eight of Swords | Oito de Espadas |
| `swords-09-nine` | Nine of Swords | Nove de Espadas |
| `swords-10-ten` | Ten of Swords | Dez de Espadas |
| `swords-11-page` | Page of Swords | Valete de Espadas |
| `swords-12-knight` | Knight of Swords | Cavaleiro de Espadas |
| `swords-13-queen` | Queen of Swords | Rainha de Espadas |
| `swords-14-king` | King of Swords | Rei de Espadas |

## Minor Arcana — Pentacles / Ouros (14)

| Card ID | English | Português (pt-BR) |
| --- | --- | --- |
| `pentacles-01-ace` | Ace of Pentacles | Ás de Ouros |
| `pentacles-02-two` | Two of Pentacles | Dois de Ouros |
| `pentacles-03-three` | Three of Pentacles | Três de Ouros |
| `pentacles-04-four` | Four of Pentacles | Quatro de Ouros |
| `pentacles-05-five` | Five of Pentacles | Cinco de Ouros |
| `pentacles-06-six` | Six of Pentacles | Seis de Ouros |
| `pentacles-07-seven` | Seven of Pentacles | Sete de Ouros |
| `pentacles-08-eight` | Eight of Pentacles | Oito de Ouros |
| `pentacles-09-nine` | Nine of Pentacles | Nove de Ouros |
| `pentacles-10-ten` | Ten of Pentacles | Dez de Ouros |
| `pentacles-11-page` | Page of Pentacles | Valete de Ouros |
| `pentacles-12-knight` | Knight of Pentacles | Cavaleiro de Ouros |
| `pentacles-13-queen` | Queen of Pentacles | Rainha de Ouros |
| `pentacles-14-king` | King of Pentacles | Rei de Ouros |

## Implementation notes (M3)

- **Deck data** lives in `ios/TarotApp/Resources/deck.json` (78 cards: `id`, `name_en`, `name_pt`, `arcana`, `suit`, `rank`, `number`), generated from this catalogue by `scripts/generate_deck.py` (re-run and commit whenever this list changes). The app loads it at launch via `Deck` (`Core/Models/Deck.swift`) and asserts validity in DEBUG builds.
- **Localized card names** use the `name_en` / `name_pt` fields (resolved by the app language), not the String Catalog.
- **Draw logic** (`Deck.draw`) shuffles the 78-card deck without replacement using the system RNG and assigns independent random orientations when reversals are enabled.
- **Backend sync (M4):** keep the server's deck validation list in sync with this file; the backend rejects unknown IDs and duplicates.

## Adding real card art (replace the placeholder)

The app renders a built-in **placeholder** (card name + suit symbol on a themed face) until real art is provided. To swap in artist artwork, drop images into the asset catalog and it's picked up automatically — no code changes.

**Naming convention** — one image set per card, named by the card's `id`:

| Card | Asset catalog image set name |
| --- | --- |
| The Fool | `card_major-00-fool` |
| The Tower | `card_major-16-tower` |
| Ace of Wands | `card_wands-01-ace` |
| King of Pentacles | `card_pentacles-14-king` |

**Where to put it:** `ios/TarotApp/Resources/Assets.xcassets/` — add image sets named exactly `card_<id>` (e.g. `card_major-00-fool.imageset` with `Contents.json` + `card_major-00-fool@2x.png` / `@3x.png`). Provide a single `Universal` (or 1x/2x/3x) image; landscape vs portrait is not needed for V1.

**Orientation (reversals):** the upright image is rotated 180° at render time for reversed cards — you do **not** need a separate reversed asset. (If a card needs distinct reversed artwork later, `TarotCardFace` can be extended to look up `card_<id>_reversed` first.)

**Guidelines for the artist:**
- Portrait ratio ~0.68 (e.g. 1000×1470 px), full-bleed art; the app clips to a 12 pt rounded-corner frame with a thin gold border.
- Keep the art self-contained (no embedded text) — the app overlays card names/accessibility separately, and the name shown follows the user's language (English / Português).
- Only include art you are licensed to distribute in the App Store (see `product.md` §4.1 licensing note).
- To check coverage, look for the placeholder vs real art: any card without a matching `card_<id>` image set shows the placeholder.
