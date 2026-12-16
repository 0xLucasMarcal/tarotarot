import { SignJWT, importPKCS8 } from "npm:jose@5";

interface SiwaConfig {
  keyId: string;
  teamId: string;
  clientId: string;
  privateKey: string;
}

function config(): SiwaConfig {
  const cfg: SiwaConfig = {
    keyId: Deno.env.get("APPLE_SIWA_KEY_ID") ?? "",
    teamId: Deno.env.get("APPLE_SIWA_TEAM_ID") ?? "",
    clientId: Deno.env.get("APPLE_SIWA_CLIENT_ID") ?? "",
    privateKey: Deno.env.get("APPLE_SIWA_PRIVATE_KEY") ?? "",
  };
  if (!cfg.keyId || !cfg.teamId || !cfg.clientId || !cfg.privateKey) {
    throw new Error("Missing APPLE_SIWA_* secrets");
  }
  return cfg;
}

/** ES256 JWT used as Apple's `client_secret` for token exchange/revocation. */
export async function createClientSecret(): Promise<string> {
  const c = config();
  const key = await importPKCS8(c.privateKey, "ES256");
  const now = Math.floor(Date.now() / 1000);
  return await new SignJWT({})
    .setProtectedHeader({ alg: "ES256", kid: c.keyId })
    .setIssuer(c.teamId)
    .setIssuedAt(now)
    .setExpirationTime(now + 300) // Apple allows up to 6 months; keep short-lived
    .setAudience("https://appleid.apple.com")
    .setSubject(c.clientId)
    .sign(key);
}

/** Exchanges a Sign in with Apple authorization code for tokens. */
export async function exchangeCode(
  code: string,
): Promise<{ refresh_token: string }> {
  const body = new URLSearchParams({
    client_id: config().clientId,
    client_secret: await createClientSecret(),
    code,
    grant_type: "authorization_code",
  });
  const res = await fetch("https://appleid.apple.com/auth/token", {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body,
  });
  if (!res.ok) {
    throw new Error(`apple token exchange failed: ${res.status}`);
  }
  return await res.json();
}

/** Revokes a Sign in with Apple refresh token (required on account deletion). */
export async function revokeToken(refreshToken: string): Promise<void> {
  const body = new URLSearchParams({
    client_id: config().clientId,
    client_secret: await createClientSecret(),
    token: refreshToken,
    token_type_hint: "refresh_token",
  });
  const res = await fetch("https://appleid.apple.com/auth/revoke", {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body,
  });
  if (!res.ok) {
    throw new Error(`apple revoke failed: ${res.status}`);
  }
}
