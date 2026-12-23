import { SignJWT, decodeJwt, importPKCS8 } from "npm:jose@5";
import { adminClient } from "./helpers.ts";

export const BUNDLE_ID = "com.TaroTarot";

/** Credits per product. The client never sends an amount. */
const PACKS: Record<string, number> = {
  "credits.small": 10,
  "credits.medium": 30,
  "credits.large": 100,
};

export interface AppleTransaction {
  transactionId: string;
  originalTransactionId: string;
  bundleId: string;
  productId: string;
  environment: "Sandbox" | "Production";
  quantity?: number;
  appAccountToken?: string;
  revocationDate?: number;
}

export function isTransactionId(value: unknown): value is string {
  return typeof value === "string" && /^\d{1,32}$/.test(value);
}

/** Short-lived ES256 JWT for the App Store Server API. */
async function apiToken(): Promise<string> {
  const issuer = Deno.env.get("APPLE_ISSUER_ID");
  const keyId = Deno.env.get("APPLE_KEY_ID");
  const privateKey = Deno.env.get("APPLE_PRIVATE_KEY");
  if (!issuer || !keyId || !privateKey) {
    throw new Error("Missing APPLE_ISSUER_ID / APPLE_KEY_ID / APPLE_PRIVATE_KEY secrets");
  }
  const now = Math.floor(Date.now() / 1000);
  return await new SignJWT({ bid: BUNDLE_ID })
    .setProtectedHeader({ alg: "ES256", kid: keyId, typ: "JWT" })
    .setIssuer(issuer)
    .setIssuedAt(now)
    .setExpirationTime(now + 300)
    .setAudience("appstoreconnect-v1")
    .sign(await importPKCS8(privateKey, "ES256"));
}

/**
 * Asks Apple for the current state of a transaction; null if Apple doesn't know
 * it. The answer comes straight from Apple over TLS, so its signature needs no
 * second check, and anything a client or webhook caller claims is ignored.
 *
 * Sandbox purchases count too: TestFlight and App Review can only buy there.
 */
export async function fetchTransaction(id: string): Promise<AppleTransaction | null> {
  const headers = { Authorization: `Bearer ${await apiToken()}` };
  for (const host of ["api.storekit.apple.com", "api.storekit-sandbox.apple.com"]) {
    const res = await fetch(`https://${host}/inApps/v1/transactions/${id}`, {
      headers,
      signal: AbortSignal.timeout(15_000),
    });
    if (res.ok) {
      const { signedTransactionInfo } = await res.json();
      return decodeJwt(signedTransactionInfo) as unknown as AppleTransaction;
    }
    // Production can answer 401 for an app that isn't on the App Store yet.
    const tryNext = res.status === 404 || (res.status === 401 && host === "api.storekit.apple.com");
    if (!tryNext) throw new Error(`App Store Server API: ${res.status}`);
  }
  return null;
}

export type SyncResult = { balance: number; credits_granted: number } | { error: string };

/** Makes the user's credits match the transaction. Safe to repeat. */
export async function syncPurchase(userId: string, tx: AppleTransaction): Promise<SyncResult> {
  if (!Object.hasOwn(PACKS, tx.productId)) return { error: "product_unknown" };
  const { data, error } = await adminClient().rpc("sync_purchase", {
    p_user_id: userId,
    p_transaction_id: tx.transactionId,
    p_original_transaction_id: tx.originalTransactionId,
    p_product_id: tx.productId,
    p_environment: tx.environment,
    p_credits: PACKS[tx.productId] * (tx.quantity ?? 1),
    p_revoked_at: tx.revocationDate ? new Date(tx.revocationDate).toISOString() : null,
  });
  if (error) throw new Error(`sync_purchase: ${error.message}`);
  return data as SyncResult;
}
