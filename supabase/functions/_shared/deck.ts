import deckData from "./deck.json" with { type: "json" };

export interface DeckCard {
  id: string;
  name_en: string;
  name_pt: string;
  arcana: "major" | "minor";
  suit?: string;
  rank?: string;
  number?: number;
}

export type SpreadId = "daily" | "one_card" | "three_card";
export type Orientation = "upright" | "reversed";

export const DECK: DeckCard[] = deckData.cards as DeckCard[];
export const CARD_IDS: Set<string> = new Set(DECK.map((c) => c.id));

export const SPREADS: Record<SpreadId, { count: number; cost: number }> = {
  daily: { count: 1, cost: 0 },
  one_card: { count: 1, cost: 1 },
  three_card: { count: 3, cost: 2 },
};

export const POSITION_LABELS: Record<SpreadId, Record<"en" | "pt-BR", string[]>> = {
  daily: { en: ["Today"], "pt-BR": ["Hoje"] },
  one_card: { en: ["Guidance"], "pt-BR": ["Orientação"] },
  three_card: { en: ["Past", "Present", "Future"], "pt-BR": ["Passado", "Presente", "Futuro"] },
};

export function cardName(id: string, locale: string): string {
  const card = DECK.find((c) => c.id === id);
  if (!card) return id;
  return locale === "pt-BR" ? card.name_pt : card.name_en;
}
