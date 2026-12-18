import { cardName, POSITION_LABELS } from "./deck.ts";
import { buildUserMessage, SYSTEM_PROMPT, type PromptInput } from "./prompts.ts";

export interface ModelOutput {
  title: string;
  summary: string;
  cards: { card: string; position: string; orientation: string; interpretation: string }[];
  synthesis: string;
  reflectionQuestion: string;
  closing: string;
  input_tokens?: number;
  output_tokens?: number;
}

export interface TarotModel {
  readonly name: string;
  generateReading(input: PromptInput, repairHint?: string, deadline?: number): Promise<ModelOutput>;
}

function parseJSON(text: string): unknown {
  let t = text.trim();
  const fence = t.match(/^```(?:json)?\s*\n([\s\S]*?)\n```\s*$/i);
  if (fence) t = fence[1].trim();
  return JSON.parse(t);
}

// ---------------------------------------------------------------------------
// Kimi (OpenAI-compatible) provider — server-side API key only.
// ---------------------------------------------------------------------------
export class KimiTarotModel implements TarotModel {
  readonly name = "kimi";
  private readonly apiKey: string;
  private readonly baseURL: string;
  private readonly model: string;
  private readonly reasoningEffort: string;

  constructor() {
    this.apiKey = Deno.env.get("KIMI_API_KEY") ?? "";
    this.baseURL = (Deno.env.get("KIMI_BASE_URL") ?? "https://api.moonshot.ai/v1").replace(/\/$/, "");
    this.model = Deno.env.get("KIMI_MODEL") ?? "kimi-k3";
    // K3 defaults to reasoning_effort=max (~60-90s per reading). "low" keeps
    // readings well under the client timeout.
    this.reasoningEffort = Deno.env.get("KIMI_REASONING_EFFORT") ?? "low";
  }

  async generateReading(input: PromptInput, repairHint?: string, deadline?: number): Promise<ModelOutput> {
    if (!this.apiKey) throw new Error("KIMI_API_KEY is not set");

    const content = buildUserMessage(input, repairHint);
    const deadlineMs = deadline ?? Date.now() + 135_000;
    let res: Response;
    while (true) {
      const remaining = deadlineMs - Date.now();
      if (remaining < 1000) throw new Error("kimi timed out waiting for a free slot");
      res = await fetch(`${this.baseURL}/chat/completions`, {
        method: "POST",
        headers: {
          "Content-Type": "application/json",
          Authorization: `Bearer ${this.apiKey}`,
        },
        body: JSON.stringify({
          model: this.model,
          messages: [
            { role: "system", content: SYSTEM_PROMPT },
            { role: "user", content },
          ],
          // kimi-k3 (reasoning) only accepts temperature 1 and no json_object mode.
          temperature: 1,
          reasoning_effort: this.reasoningEffort,
        }),
        signal: AbortSignal.timeout(remaining),
      });
      if (res.status !== 429) break;
      // Account concurrency limit is 1: wait for the in-flight reading instead of failing fast.
      const body = await res.text();
      if (deadlineMs - Date.now() < 2000) throw new Error(`kimi http 429: ${body.slice(0, 200)}`);
      await new Promise((r) => setTimeout(r, 2000));
    }

    if (!res.ok) {
      const text = await res.text();
      // On "model not found / permission denied", list the account's models so
      // deprecations are self-diagnosing instead of a blind retry loop.
      if (res.status === 404) {
        const models = await this.listModels();
        const suffix = models.length ? ` | available models: ${models.join(", ")}` : "";
        throw new Error(`kimi http 404: ${text.slice(0, 200)}${suffix}`);
      }
      throw new Error(`kimi http ${res.status}: ${text.slice(0, 400)}`);
    }

    const data = await res.json();
    const contentOut = data?.choices?.[0]?.message?.content;
    if (typeof contentOut !== "string") throw new Error("kimi returned no content");

    const obj = parseJSON(contentOut) as ModelOutput;
    obj.input_tokens = data?.usage?.prompt_tokens ?? undefined;
    obj.output_tokens = data?.usage?.completion_tokens ?? undefined;
    return obj;
  }

  private async listModels(): Promise<string[]> {
    try {
      const res = await fetch(`${this.baseURL}/models`, {
        headers: { Authorization: `Bearer ${this.apiKey}` },
      });
      if (!res.ok) return [];
      const data = await res.json();
      return (data?.data ?? []).map((m: { id?: string }) => m.id).filter(Boolean) as string[];
    } catch {
      return [];
    }
  }
}

// ---------------------------------------------------------------------------
// Mock provider — deterministic, no network, no cost (local/dev + tests).
// ---------------------------------------------------------------------------
export class MockTarotModel implements TarotModel {
  readonly name = "mock";

  async generateReading(input: PromptInput, _repairHint?: string, _deadline?: number): Promise<ModelOutput> {
    await new Promise((resolve) => setTimeout(resolve, 300));
    const labels = POSITION_LABELS[input.spread][input.locale];
    const cards = input.cards.map((c, i) => ({
      card: cardName(c.card_id, input.locale),
      position: labels[i] ?? `Position ${i + 1}`,
      orientation: c.orientation,
      interpretation:
        `A gentle reflection on ${cardName(c.card_id, input.locale)} in the ` +
        `${labels[i] ?? "reading"} position (${c.orientation}). ` +
        `Let this card's imagery linger and see what it surfaces about your situation.`,
    }));
    return {
      title: input.locale === "pt-BR" ? "Uma nota para hoje" : "A note for today",
      summary:
        input.locale === "pt-BR"
          ? "Uma leitura simulada, gerada sem chamar a Kimi."
          : "A simulated reading generated without calling Kimi.",
      cards,
      synthesis:
        input.locale === "pt-BR"
          ? "Juntas, estas cartas descrevem uma passagem que vale a pena notar — um convite para escolher com mais consciência."
          : "Together these cards describe a passage worth noticing — an invitation to choose with more awareness.",
      reflectionQuestion:
        input.locale === "pt-BR"
          ? "O que mudaria se você se desse permissão para seguir no seu próprio ritmo?"
          : "What would change if you gave yourself permission to move at your own pace?",
      closing:
        input.locale === "pt-BR"
          ? "As cartas são um espelho, não uma previsão. Volte ao que pareceu verdadeiro."
          : "The cards are a mirror, not a forecast. Return to what felt true.",
    };
  }
}

export function buildTarotModel(): TarotModel {
  const provider = Deno.env.get("AI_PROVIDER") ?? "kimi";
  if (provider === "mock") return new MockTarotModel();
  return new KimiTarotModel();
}
