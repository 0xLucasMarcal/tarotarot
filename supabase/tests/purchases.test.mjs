// Runs the purchase functions against the real migrations (PGlite) and a fake Apple.
// From any folder with the two packages installed:
//   npm install @electric-sql/pglite jose@5 && node --test <repo>/supabase/tests/purchases.test.mjs
import { test } from "node:test";
import assert from "node:assert/strict";
import { createRequire, registerHooks } from "node:module";
import { generateKeyPairSync } from "node:crypto";
import { readFileSync, readdirSync } from "node:fs";
import { join } from "node:path";
import { pathToFileURL } from "node:url";

const fromCwd = createRequire(join(process.cwd(), "x.js"));
const load = (name) => import(pathToFileURL(fromCwd.resolve(name)).href);
const { PGlite } = await load("@electric-sql/pglite");
const { pgcrypto } = await load("@electric-sql/pglite/contrib/pgcrypto");
const { SignJWT, jwtVerify } = await load("jose");

const ALICE = "aaaaaaaa-0000-4000-8000-000000000001";
const BOB = "bbbbbbbb-0000-4000-8000-000000000002";

// --- Database: the real migrations on top of the few things Supabase provides.
const db = new PGlite({ extensions: { pgcrypto } });
await db.exec(`
  create role anon; create role authenticated; create role service_role;
  create schema auth;
  create table auth.users (id uuid primary key, raw_user_meta_data jsonb default '{}');
  create function auth.uid() returns uuid language sql as 'select null::uuid';
`);
const migrations = new URL("../migrations/", import.meta.url);
for (const file of readdirSync(migrations).sort()) await db.exec(readFileSync(new URL(file, migrations), "utf8"));
await db.query("insert into auth.users (id) values ($1), ($2)", [ALICE, BOB]);

// --- Supabase client stub: `rpc` runs the real SQL, tokens are user ids.
globalThis.testClient = {
  auth: { getUser: async (token) => ({ data: { user: token === "bad" ? null : { id: token } }, error: null }) },
  rpc: async (name, args) => {
    const keys = Object.keys(args);
    try {
      const sql = `select public.${name}(${keys.map((k, i) => `${k} => $${i + 1}`)}) as data`;
      return { data: (await db.query(sql, Object.values(args))).rows[0].data, error: null };
    } catch (e) {
      return { data: null, error: e };
    }
  },
};

registerHooks({
  resolve(specifier, context, next) {
    if (specifier.startsWith("npm:jose")) return { url: pathToFileURL(fromCwd.resolve("jose")).href, shortCircuit: true };
    if (specifier.startsWith("jsr:@supabase")) {
      return { url: "data:text/javascript,export const createClient = () => globalThis.testClient", shortCircuit: true };
    }
    return next(specifier, context);
  },
});

const { privateKey, publicKey } = generateKeyPairSync("ec", { namedCurve: "P-256" });
const env = {
  SUPABASE_URL: "http://test", SUPABASE_SERVICE_ROLE_KEY: "test",
  APPLE_ISSUER_ID: "issuer", APPLE_KEY_ID: "KEY1",
  APPLE_PRIVATE_KEY: privateKey.export({ type: "pkcs8", format: "pem" }),
};
let handler;
globalThis.Deno = { env: { get: (k) => env[k] }, serve: (h) => (handler = h) };
console.error = () => {};
await import("../functions/verify-purchase/index.ts");
const verify = handler;
await import("../functions/apple-webhook/index.ts");
const webhook = handler;

// --- Fake Apple: checks our token, knows only the transactions in `apple`.
const apple = new Map();
let appleDown = false;
const sign = (payload) => new SignJWT(payload).setProtectedHeader({ alg: "ES256" }).sign(privateKey);
globalThis.fetch = async (url, { headers }) => {
  const { payload, protectedHeader } = await jwtVerify(headers.Authorization.slice(7), publicKey, { audience: "appstoreconnect-v1", issuer: "issuer" });
  assert.equal(payload.bid, "com.TaroTarot");
  assert.equal(protectedHeader.kid, "KEY1");
  if (appleDown) return new Response("", { status: 500 });
  const { host, pathname } = new URL(url);
  if (host === "api.storekit.apple.com") return new Response("", { status: 401 }); // not released yet
  const tx = apple.get(pathname.split("/").pop());
  return tx ? Response.json({ signedTransactionInfo: await sign(tx) }) : new Response("", { status: 404 });
};

const sell = (id, user, extra = {}) =>
  apple.set(id, { transactionId: id, originalTransactionId: id, bundleId: "com.TaroTarot", productId: "credits.medium",
    environment: "Sandbox", quantity: 1, appAccountToken: user, ...extra });
const buy = async (user, transaction_id) => {
  const res = await verify(new Request("http://x", { method: "POST", headers: { Authorization: `Bearer ${user}` }, body: JSON.stringify({ transaction_id }) }));
  const body = await res.json();
  return { status: res.status, code: body.error?.code, ...body };
};
const notify = async (id, claims = {}) =>
  (await webhook(new Request("http://x", { method: "POST", body: JSON.stringify({
    signedPayload: await sign({ notificationType: "REFUND", data: { signedTransactionInfo: await sign({ transactionId: id, ...claims }) } }) }) }))).status;
const balance = async (user) => (await db.query("select balance from credit_balances where user_id = $1", [user])).rows[0]?.balance;
const ledgerSum = async (user) => Number((await db.query("select sum(delta) s from credit_ledger where user_id = $1", [user])).rows[0].s);

test("a purchase adds its credits once, however often it is sent", async () => {
  sell("100", ALICE);
  const first = await buy(ALICE, "100");
  assert.deepEqual([first.status, first.credits_granted, first.balance], [200, 30, 32]);
  const again = await buy(ALICE, "100");
  assert.deepEqual([again.status, again.credits_granted, again.balance], [200, 0, 32]);
  const many = await Promise.all([1, 2, 3].map(() => buy(ALICE, "100")));
  assert.ok(many.every((r) => r.balance === 32));
});

test("refund, repeat refund, reversed refund and second refund", async () => {
  const refund = { revocationDate: Date.now() };
  sell("100", ALICE, refund);
  assert.equal(await notify("100"), 200);
  assert.equal(await balance(ALICE), 2);
  assert.equal(await notify("100"), 200);
  assert.equal(await balance(ALICE), 2);
  sell("100", ALICE);
  await notify("100");
  assert.equal(await balance(ALICE), 32);
  sell("100", ALICE, refund);
  await notify("100");
  assert.equal(await balance(ALICE), 2);
  assert.equal((await db.query("select status from purchases where transaction_id = '100'")).rows[0].status, "refunded");
});

test("a refund after spending leaves a negative balance", async () => {
  sell("101", BOB, { productId: "credits.small" });
  await buy(BOB, "101");
  await db.query("update credit_balances set balance = balance - 5 where user_id = $1", [BOB]);
  sell("101", BOB, { productId: "credits.small", revocationDate: Date.now() });
  await notify("101");
  assert.equal(await balance(BOB), -3);
  await db.query("update credit_balances set balance = balance + 5 where user_id = $1", [BOB]);
});

test("a purchase refunded before we saw it never adds credits", async () => {
  sell("102", ALICE, { revocationDate: Date.now() });
  assert.equal((await buy(ALICE, "102")).credits_granted, 0);
  assert.equal(await balance(ALICE), 2);
});

test("the webhook adds a purchase the app never reported", async () => {
  sell("103", BOB, { productId: "credits.large" });
  assert.equal(await notify("103"), 200);
  assert.equal(await balance(BOB), 102);
});

test("rejects purchases that are not the caller's to claim", async () => {
  sell("104", BOB);
  sell("105", ALICE, { bundleId: "com.other" });
  sell("106", ALICE, { productId: "constructor" });
  sell("107", undefined);
  for (const [id, status, code] of [
    ["104", 422, "transaction_mismatch"], ["105", 422, "transaction_mismatch"], ["106", 422, "product_unknown"],
    ["107", 422, "transaction_mismatch"], ["999", 404, "transaction_not_found"], ["../1", 400, "validation_error"],
    [100, 400, "validation_error"], [undefined, 400, "validation_error"],
  ]) {
    const res = await buy(ALICE, id);
    assert.deepEqual([res.status, res.code], [status, code], String(id));
  }
  sell("103", ALICE); // already recorded for Bob
  assert.equal((await buy(ALICE, "103")).code, "transaction_bound_to_other_account");
  assert.equal((await buy("bad", "100")).status, 401);
  assert.equal(await balance(ALICE), 2);
});

test("a forged notification changes nothing", async () => {
  sell("108", ALICE);
  await buy(ALICE, "108");
  assert.equal(await notify("108", { revocationDate: 1, appAccountToken: BOB }), 200);
  assert.equal(await balance(ALICE), 32);
  assert.equal(await notify("999"), 404);
  const junk = await webhook(new Request("http://x", { method: "POST", body: "{}" }));
  assert.equal(junk.status, 400);
});

test("Apple being down fails safely and can be retried", async () => {
  sell("109", ALICE);
  appleDown = true;
  assert.equal((await buy(ALICE, "109")).status, 503);
  assert.equal(await notify("109"), 500);
  appleDown = false;
  assert.equal((await buy(ALICE, "109")).balance, 62);
});

test("notifications for a deleted account are ignored", async () => {
  sell("110", "cccccccc-0000-4000-8000-000000000003");
  assert.equal(await notify("110"), 200);
});

test("balances match the ledger and app users cannot call sync_purchase", async () => {
  for (const user of [ALICE, BOB]) assert.equal(await balance(user), await ledgerSum(user));
  const { rows } = await db.query(`select r, has_function_privilege(r, 'public.sync_purchase(uuid,text,text,text,text,integer,timestamptz)', 'execute') ok
    from unnest(array['anon','authenticated','service_role']) r`);
  assert.deepEqual(rows.map((r) => r.ok), [false, false, true]);
});
