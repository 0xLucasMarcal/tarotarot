import { decodeJwt } from "npm:jose@5";
import { json, error } from "../_shared/helpers.ts";
import { BUNDLE_ID, fetchTransaction, isTransactionId, syncPurchase } from "../_shared/appstore.ts";

/**
 * App Store Server Notifications V2. The payload is only a hint to look a
 * transaction up: credits follow what Apple's API answers, so a forged
 * notification can do nothing beyond triggering a harmless sync.
 */
Deno.serve(async (req) => {
  let id: unknown;
  try {
    const { signedPayload } = await req.json();
    const data = decodeJwt(signedPayload).data as { signedTransactionInfo?: string } | undefined;
    // Test notifications and other kinds carry no transaction.
    if (!data?.signedTransactionInfo) return json({ ok: true });
    id = decodeJwt(data.signedTransactionInfo).transactionId;
  } catch {
    return error("validation_error", "Invalid notification", 400);
  }
  if (!isTransactionId(id)) return error("validation_error", "Invalid notification", 400);

  try {
    const tx = await fetchTransaction(id);
    if (!tx) return error("transaction_not_found", "Apple does not know this transaction", 404);
    if (tx.bundleId === BUNDLE_ID && tx.appAccountToken) {
      const result = await syncPurchase(tx.appAccountToken.toLowerCase(), tx);
      if ("error" in result) console.error("notification ignored:", result.error, id);
    }
    return json({ ok: true });
  } catch (e) {
    console.error("notification failed:", (e as Error).message);
    return error("internal_error", "Try again later", 500); // Apple retries
  }
});
