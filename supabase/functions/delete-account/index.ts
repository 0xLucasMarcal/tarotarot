import { requireUser, json, error, handleOptions, adminClient } from "../_shared/helpers.ts";
import { revokeToken } from "../_shared/apple.ts";

Deno.serve(async (req) => {
  const pre = handleOptions(req);
  if (pre) return pre;

  const auth = await requireUser(req);
  if ("error" in auth) return auth.error;

  let body: { confirm?: string };
  try {
    body = await req.json();
  } catch {
    return error("validation_error", "Invalid JSON body", 400);
  }
  if (body.confirm !== "DELETE") {
    return error("validation_error", "Type DELETE to confirm", 400);
  }

  const admin = adminClient();

  // 1. Revoke Sign in with Apple credentials if we stored them.
  const { data: cred, error: credError } = await admin
    .from("apple_credentials")
    .select("refresh_token")
    .eq("user_id", auth.user.id)
    .maybeSingle();
  if (credError) {
    return error("internal_error", "Failed to read Apple credential", 500);
  }
  if (cred?.refresh_token) {
    try {
      await revokeToken(cred.refresh_token);
    } catch {
      return error("apple_revocation_failed", "Could not revoke Apple credentials", 503);
    }
  }

  // 2. Hard-delete the auth user. Cascades to profiles, readings, ledger,
  //    purchases, device_tokens, referrals, apple_credentials, etc.
  const { error: deleteError } = await admin.auth.admin.deleteUser(auth.user.id);
  if (deleteError) {
    return error("internal_error", "Failed to delete account", 500);
  }

  return json({ deleted: true });
});
