import { CARD_IDS, POSITION_LABELS, SPREADS, type Orientation, type SpreadId } from "./deck.ts";

export interface CardInput {
  position: number;
  card_id: string;
  orientation: Orientation;
}

export interface ReadingRequest {
  request_id: string;
  spread: SpreadId;
  question: string | null;
  locale: "en" | "pt-BR";
  cards: CardInput[];
}

export interface CardOutput {
  card: string;
  position: string;
  orientation: Orientation;
  interpretation: string;
}

export interface ReadingOutput {
  title: string;
  summary: string;
  cards: CardOutput[];
  synthesis: string;
  reflectionQuestion: string;
  closing: string;
}

export class ValidationError extends Error {}

const UUID_RE = /^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$/;

export function validateRequest(body: unknown): ReadingRequest {
  if (!body || typeof body !== "object") throw new ValidationError("request body must be an object");
  const b = body as Record<string, unknown>;

  const request_id = b.request_id;
  if (typeof request_id !== "string" || !UUID_RE.test(request_id)) {
    throw new ValidationError("request_id must be a UUID string");
  }

  const spread = b.spread as SpreadId;
  if (spread !== "daily" && spread !== "one_card" && spread !== "three_card") {
    throw new ValidationError("unknown spread");
  }

  const locale = b.locale;
  if (locale !== "en" && locale !== "pt-BR") {
    throw new ValidationError("locale must be 'en' or 'pt-BR'");
  }

  let question: string | null = null;
  if (b.question != null) {
    if (typeof b.question !== "string") throw new ValidationError("question must be a string or null");
    question = b.question.trim().slice(0, 500);
    if (spread === "daily" && question.length > 0) {
      throw new ValidationError("daily spread does not accept a question");
    }
  }

  if (!Array.isArray(b.cards)) throw new ValidationError("cards must be an array");
  const expected = SPREADS[spread].count;
  if (b.cards.length !== expected) throw new ValidationError(`expected ${expected} cards for ${spread}`);

  const seen = new Set<string>();
  const cards: CardInput[] = b.cards.map((raw: unknown, i: number) => {
    const c = (raw ?? {}) as Record<string, unknown>;
    if (c.position !== i) throw new ValidationError(`cards must be ordered with positions 0..${expected - 1}`);
    const card_id = c.card_id;
    if (typeof card_id !== "string" || !CARD_IDS.has(card_id)) throw new ValidationError(`unknown card_id: ${card_id}`);
    if (seen.has(card_id)) throw new ValidationError(`duplicate card_id: ${card_id}`);
    seen.add(card_id);
    const orientation = c.orientation;
    if (orientation !== "upright" && orientation !== "reversed") throw new ValidationError("invalid orientation");
    return { position: i, card_id, orientation };
  });

  return { request_id, spread, question, locale, cards };
}

const MAX = { title: 80, summary: 500, interpretation: 1800, synthesis: 2200, reflectionQuestion: 400, closing: 600 };

function str(v: unknown, name: string, max: number): string {
  if (typeof v !== "string" || v.trim().length === 0) throw new ValidationError(`${name} must be a non-empty string`);
  if (v.length > max) throw new ValidationError(`${name} exceeds ${max} chars`);
  return v.trim();
}

export function validateOutput(raw: unknown, request: ReadingRequest): ReadingOutput {
  if (!raw || typeof raw !== "object") throw new ValidationError("output must be a JSON object");
  const o = raw as Record<string, unknown>;

  for (const key of ["title", "summary", "cards", "synthesis", "reflectionQuestion", "closing"]) {
    if (!(key in o)) throw new ValidationError(`missing field: ${key}`);
  }

  const title = str(o.title, "title", MAX.title);
  const summary = str(o.summary, "summary", MAX.summary);
  const synthesis = str(o.synthesis, "synthesis", MAX.synthesis);
  const reflectionQuestion = str(o.reflectionQuestion, "reflectionQuestion", MAX.reflectionQuestion);
  const closing = str(o.closing, "closing", MAX.closing);

  if (!Array.isArray(o.cards)) throw new ValidationError("cards must be an array");
  if (o.cards.length !== request.cards.length) {
    throw new ValidationError(`expected ${request.cards.length} cards in output`);
  }

  const labels = POSITION_LABELS[request.spread][request.locale];
  const cards: CardOutput[] = o.cards.map((rawCard: unknown, i: number) => {
    const c = (rawCard ?? {}) as Record<string, unknown>;
    const interpretation = str(c.interpretation, "interpretation", MAX.interpretation);

    const orientation = c.orientation;
    if (orientation !== "upright" && orientation !== "reversed") throw new ValidationError("invalid card orientation");
    if (orientation !== request.cards[i].orientation) throw new ValidationError(`card ${i} orientation mismatch`);

    const position = typeof c.position === "string" ? c.position.trim() : "";
    if (position !== labels[i]) throw new ValidationError(`card ${i} position mismatch`);

    // The `card` name is display-only (the authoritative card_id comes from the
    // request); require non-empty but do not exact-match to avoid false retries.
    const card = str(c.card, "card", 120);

    return { card, position, orientation, interpretation };
  });

  return { title, summary, cards, synthesis, reflectionQuestion, closing };
}
