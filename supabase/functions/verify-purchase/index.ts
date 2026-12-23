import { requireUser, json, error, handleOptions } from "../_shared/helpers.ts";
import { BUNDLE_ID, fetchTransaction, isTransactionId, syncPurchase, type AppleTransaction } from "../_shared/appstore.ts";

Deno.serve(async (req) => {
  const pre = handleOptions(req);
  if (pre) return pre;

  const auth = await requireUser(req);
  if ("error" in auth) return auth.error;
  const userId = auth.user.id;

  let body: { transaction_id?: unknown } | null;
  try {
    body = await req.json();
  } catch {
    return error("validation_error", "Invalid JSON body", 400);
  }
  const id = body?.transaction_id;
  if (!isTransactionId(id)) {
    return error("validation_error", "transaction_id is required", 400);
  }

  let tx: AppleTransaction | null;
  try {
    tx = await fetchTransaction(id);
  } catch (e) {
    console.error("apple lookup failed:", (e as Error).message);
    return error("apple_verification_failed", "Could not check this purchase with Apple", 503);
  }
  if (!tx) return error("transaction_not_found", "Apple does not know this transaction", 404);
  if (tx.bundleId !== BUNDLE_ID || tx.appAccountToken?.toLowerCase() !== userId) {
    return error("transaction_mismatch", "This purchase belongs to another account", 422);
  }

  try {
    const result = await syncPurchase(userId, tx);
    if ("error" in result) {
      console.error("purchase rejected:", result.error, tx.transactionId);
      return error(result.error, "This purchase could not be added", result.error === "product_unknown" ? 422 : 409);
    }
    return json({ transaction_id: tx.transactionId, ...result });
  } catch (e) {
    console.error((e as Error).message);
    return error("internal_error", "Failed to add credits", 500);
  }
});
