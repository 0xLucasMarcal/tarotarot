import { createClient, type SupabaseClient } from "jsr:@supabase/supabase-js@2";
import { handleOptions, json, error, requireUser } from "../_shared/helpers.ts";
import { SPREADS, cardName, type SpreadId } from "../_shared/deck.ts";
import { validateRequest, validateOutput, ValidationError, type ReadingRequest } from "../_shared/validate.ts";
import { buildTarotModel } from "../_shared/models.ts";

const PROMPT_VERSION = "tarot-v1";

function admin(): SupabaseClient {
  const url = Deno.env.get("SUPABASE_URL")!;
  const key = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
  return createClient(url, key, { auth: { autoRefreshToken: false, persistSession: false } });
}

Deno.serve(async (req) => {
  const pre = handleOptions(req);
  if (pre) return pre;

  const auth = await requireUser(req);
  if ("error" in auth) return auth.error;
  const userId = auth.user.id;

  let body: unknown;
  try {
    body = await req.json();
  } catch {
    return error("validation_error", "Invalid JSON body", 400);
  }

  let request: ReadingRequest;
  try {
    request = validateRequest(body);
  } catch (e) {
    return error("validation_error", e instanceof ValidationError ? e.message : "invalid request", 400);
  }

  const provider = Deno.env.get("AI_PROVIDER") ?? "kimi";
  if (provider === "kimi" && !Deno.env.get("KIMI_API_KEY")) {
    return error("ai_not_configured", "KIMI_API_KEY is not set for this environment", 503);
  }

  const client = admin();
  const spread = request.spread;
  const cost = SPREADS[spread].cost;
  const source = spread === "one_card" ? "one_card_read" : spread === "three_card" ? "three_card_read" : null;
  const model = buildTarotModel();

  // 1. Reserve credits + create the pending reading (exactly-once, idempotent).
  const { data: reservation, error: rpcError } = await client.rpc("create_reading_reservation", {
    p_user_id: userId,
    p_request_id: request.request_id,
    p_spread: spread,
    p_question: request.question,
    p_locale: request.locale,
    p_cost: cost,
    p_source: source,
    p_prompt_version: PROMPT_VERSION,
    p_model: model.name,
  });

  if (rpcError) {
    return error("internal_error", `reservation failed: ${rpcError.message}`, 500);
  }

  const replay = reservation?.replay as string | undefined;
  if (replay) {
    if (replay === "pending") return error("request_in_progress", "Reading already in progress", 409, { retry_after: 5 });
    if (replay === "failed") return error("request_failed", "This request previously failed; use a new request_id", 409);
    if (replay === "daily_conflict") return error("daily_already_claimed", "Today's daily card is already drawn", 409);
    if (replay === "insufficient_credits") {
      return error("insufficient_credits", "Not enough credits for this reading", 402, {
        required: reservation.required,
        balance: reservation.balance,
      });
    }
    if (replay === "completed") {
      const result = await fetchReading(client, userId, reservation.reading_id);
      if ("error" in result) return error("internal_error", `completed reading: ${result.error}`, 500);
      const balance = await fetchBalance(client, userId);
      return json({ reading: result.reading, balance, replayed: true });
    }
    return error("internal_error", `unknown reservation result: ${replay}`, 500);
  }

  const readingId = reservation?.reading_id as string | undefined;
  if (!readingId) return error("internal_error", "no reading id returned", 500);

  // 2. Generate + validate (one repair retry on schema/cross-check failure).
  //    Budget below the 150s Free-plan wall clock so a slow Kimi call fails
  //    cleanly (refund via fail_reading) instead of the worker being killed.
  const promptInput = { spread, question: request.question, locale: request.locale, cards: request.cards };
  const deadline = Date.now() + 135_000;

  let output;
  try {
    const raw = await model.generateReading(promptInput, undefined, deadline);
    try {
      output = validateOutput(raw, request);
    } catch (e) {
      if (!(e instanceof ValidationError)) throw e;
      const raw2 = await model.generateReading(promptInput, e.message, deadline);
      output = validateOutput(raw2, request);
    }
  } catch (e) {
    await client.rpc("fail_reading", {
      p_user_id: userId,
      p_reading_id: readingId,
      p_error_code: "ai_generation_failed",
    });
    const reason = (e as Error).message;
    console.error("generation failed:", reason);
    return error("ai_generation_failed", "AI generation failed", 502, { retryable: true, reason });
  }

  // 3. Finalize (save reading + per-card interpretations).
  const cardsJson = output.cards.map((c, i) => ({
    position: i,
    position_label: c.position,
    card_id: request.cards[i].card_id,
    orientation: c.orientation,
    interpretation: c.interpretation,
  }));

  const { error: finErr } = await client.rpc("finalize_reading", {
    p_user_id: userId,
    p_reading_id: readingId,
    p_title: output.title,
    p_summary: output.summary,
    p_synthesis: output.synthesis,
    p_reflection_question: output.reflectionQuestion,
    p_closing: output.closing,
    p_cards: cardsJson,
    p_input_tokens: output.input_tokens ?? null,
    p_output_tokens: output.output_tokens ?? null,
    p_estimated_cost_usd: null,
  });

  if (finErr) {
    console.error("finalize failed:", finErr.message);
    return error("internal_error", "failed to save reading", 500);
  }

  // 4. Build the response from the validated output — the reading is already
  //    persisted by finalize_reading, so no re-fetch is needed here.
  const reading = {
    id: readingId,
    spread,
    question: request.question,
    locale: request.locale,
    title: output.title,
    summary: output.summary,
    synthesis: output.synthesis,
    reflection_question: output.reflectionQuestion,
    closing: output.closing,
    credits_charged: cost,
    created_at: new Date().toISOString(),
    cards: output.cards.map((c, i) => ({
      position: i,
      position_label: c.position,
      card_id: request.cards[i].card_id,
      card: cardName(request.cards[i].card_id, request.locale),
      orientation: c.orientation,
      interpretation: c.interpretation,
    })),
  };
  return json({ reading, balance: reservation.balance, replayed: false });
});

async function fetchReading(client: SupabaseClient, userId: string, readingId: string): Promise<{ reading: any } | { error: string }> {
  const { data: reading, error: rError } = await client
    .from("readings")
    .select("id, spread, question, locale, title, summary, synthesis, reflection_question, closing, credits_charged, created_at")
    .eq("id", readingId)
    .eq("user_id", userId)
    .single();
  if (rError) return { error: `readings: ${rError.message}` };
  if (!reading) return { error: "readings: no row" };

  const { data: cards, error: cError } = await client
    .from("reading_cards")
    .select("position, position_label, card_id, orientation, interpretation")
    .eq("reading_id", readingId)
    .order("position");
  if (cError) return { error: `cards: ${cError.message}` };

  const cardList = (cards ?? []).map((c) => ({
    position: c.position,
    position_label: c.position_label,
    card_id: c.card_id,
    card: cardName(c.card_id, reading.locale),
    orientation: c.orientation,
    interpretation: c.interpretation,
  }));

  return { reading: { ...reading, cards: cardList } };
}

async function fetchBalance(client: SupabaseClient, userId: string): Promise<number> {
  const { data } = await client
    .from("credit_balances")
    .select("balance")
    .eq("user_id", userId)
    .single();
  return data?.balance ?? 0;
}
