#!/usr/bin/env python3
"""Generate the 78-card tarot deck catalogue as a versioned JSON resource.

Single source of truth for card IDs + localized names (en / pt-BR). Card art is
separate and keyed by the same stable `id` (see docs/deck.md "Adding real art").

Run from the repo root:
    python3 scripts/generate_deck.py
"""

import json
import os

MAJORS = [
    ("major-00-fool", "The Fool", "O Louco"),
    ("major-01-magician", "The Magician", "O Mago"),
    ("major-02-high-priestess", "The High Priestess", "A Sacerdotisa"),
    ("major-03-empress", "The Empress", "A Imperatriz"),
    ("major-04-emperor", "The Emperor", "O Imperador"),
    ("major-05-hierophant", "The Hierophant", "O Hierofante"),
    ("major-06-lovers", "The Lovers", "Os Enamorados"),
    ("major-07-chariot", "The Chariot", "O Carro"),
    ("major-08-strength", "Strength", "A Força"),
    ("major-09-hermit", "The Hermit", "O Eremita"),
    ("major-10-wheel-of-fortune", "Wheel of Fortune", "A Roda da Fortuna"),
    ("major-11-justice", "Justice", "A Justiça"),
    ("major-12-hanged-man", "The Hanged Man", "O Pendurado"),
    ("major-13-death", "Death", "A Morte"),
    ("major-14-temperance", "Temperance", "A Temperança"),
    ("major-15-devil", "The Devil", "O Diabo"),
    ("major-16-tower", "The Tower", "A Torre"),
    ("major-17-star", "The Star", "A Estrela"),
    ("major-18-moon", "The Moon", "A Lua"),
    ("major-19-sun", "The Sun", "O Sol"),
    ("major-20-judgement", "Judgement", "O Julgamento"),
    ("major-21-world", "The World", "O Mundo"),
]

SUITS = {
    "wands": "Paus",
    "cups": "Copas",
    "swords": "Espadas",
    "pentacles": "Ouros",
}

RANKS = [
    ("01", "ace", "Ace", "Ás"),
    ("02", "two", "Two", "Dois"),
    ("03", "three", "Three", "Três"),
    ("04", "four", "Four", "Quatro"),
    ("05", "five", "Five", "Cinco"),
    ("06", "six", "Six", "Seis"),
    ("07", "seven", "Seven", "Sete"),
    ("08", "eight", "Eight", "Oito"),
    ("09", "nine", "Nine", "Nove"),
    ("10", "ten", "Ten", "Dez"),
    ("11", "page", "Page", "Valete"),
    ("12", "knight", "Knight", "Cavaleiro"),
    ("13", "queen", "Queen", "Rainha"),
    ("14", "king", "King", "Rei"),
]


def build() -> list[dict]:
    cards: list[dict] = []
    for number, (cid, en, pt) in enumerate(MAJORS):
        cards.append(
            {"id": cid, "name_en": en, "name_pt": pt, "arcana": "major", "number": number}
        )
    for suit, suit_pt in SUITS.items():
        for num, rank, en_rank, pt_rank in RANKS:
            cards.append(
                {
                    "id": f"{suit}-{num}-{rank}",
                    "name_en": f"{en_rank} of {suit.title()}",
                    "name_pt": f"{pt_rank} de {suit_pt}",
                    "arcana": "minor",
                    "suit": suit,
                    "rank": rank,
                }
            )
    return cards


def validate(cards: list[dict]) -> list[str]:
    issues: list[str] = []
    if len(cards) != 78:
        issues.append(f"expected 78 cards, got {len(cards)}")
    ids = [c["id"] for c in cards]
    if len(set(ids)) != len(ids):
        issues.append("duplicate card ids")
    if sum(1 for c in cards if c["arcana"] == "major") != 22:
        issues.append("expected 22 major arcana")
    if sum(1 for c in cards if c["arcana"] == "minor") != 56:
        issues.append("expected 56 minor arcana")
    for suit in SUITS:
        if sum(1 for c in cards if c.get("suit") == suit) != 14:
            issues.append(f"expected 14 {suit} cards")
    for c in cards:
        if not c.get("name_en") or not c.get("name_pt"):
            issues.append(f"missing name for {c['id']}")
    return issues


def main() -> None:
    cards = build()
    issues = validate(cards)
    if issues:
        raise SystemExit("deck invalid:\n" + "\n".join(f"  - {i}" for i in issues))

    out_dir = "ios/TarotApp/Resources"
    os.makedirs(out_dir, exist_ok=True)
    path = os.path.join(out_dir, "deck.json")
    with open(path, "w", encoding="utf-8") as f:
        json.dump({"version": 1, "cards": cards}, f, ensure_ascii=False, indent=2)
        f.write("\n")

    # Also emit a copy for the Edge Function (server-side card validation +
    # localized name lookup). Keep these two in sync by re-running this script.
    server_dir = "supabase/functions/_shared"
    os.makedirs(server_dir, exist_ok=True)
    server_path = os.path.join(server_dir, "deck.json")
    with open(server_path, "w", encoding="utf-8") as f:
        json.dump({"version": 1, "cards": cards}, f, ensure_ascii=False, indent=2)
        f.write("\n")

    majors = sum(1 for c in cards if c["arcana"] == "major")
    minors = sum(1 for c in cards if c["arcana"] == "minor")
    print(f"Wrote {path} and {server_path}: {len(cards)} cards ({majors} major, {minors} minor) — valid ✓")


if __name__ == "__main__":
    main()
