import { requireUser, json, error, handleOptions, adminClient } from "../_shared/helpers.ts";
import { exchangeCode } from "../_shared/apple.ts";

Deno.serve(async (req) => {
  const pre = handleOptions(req);
  if (pre) return pre;

  const auth = await requireUser(req);
  if ("error" in auth) return auth.error;

  let body: { authorization_code?: string };
  try {
    body = await req.json();
  } catch {
    return error("validation_error", "Invalid JSON body", 400);
  }
  if (!body.authorization_code) {
    return error("validation_error", "authorization_code is required", 400);
  }

  try {
    const { refresh_token } = await exchangeCode(body.authorization_code);
    const { error: upsertError } = await adminClient()
      .from("apple_credentials")
      .upsert({ user_id: auth.user.id, refresh_token });
    if (upsertError) {
      return error("internal_error", "Failed to store Apple credential", 500);
    }
    return json({ stored: true });
  } catch {
    return error("apple_exchange_failed", "Failed to exchange Apple credential", 502);
  }
});
