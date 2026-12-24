// Who may use this server, and how much. Used by the coach and the scanner
// (the same file lives in coach/src and scanner/src; scanner/test checks the
// two copies are identical, so change both).
//
// 1. Version: the apps send X-App-Version and X-App-Platform. Below MIN_VERSION
//    the answer is 426 "update_required" with a line the apps show.
// 2. App check: the request must come from the real app.
//    - iPhone: App Attest. The app makes a key, asks POST /app/challenge, has
//      Apple attest the key and sends that to POST /app/attest. After that it
//      signs every request (X-App-Key, X-App-Assertion).
//    - Android: Play Integrity. The app asks POST /app/challenge, gets a token
//      from Google Play for it and sends that to POST /app/attest, which
//      answers a pass for 24 hours (X-App-Install, X-App-Session).
//    - Test builds and CI send X-App-Debug with the APP_CHECK_DEBUG_TOKEN secret.
//    APP_CHECK says how strict: "off" (not looked at), "log" (looked at and
//    logged, nobody refused: the default) or "enforce" (refused with 401).
// 3. Premium: the app sends its store proof in X-App-Premium (iPhone: the App
//    Store's signed transaction; Android: the Play purchase token). PREMIUM_CHECK
//    is "off", "log" (default: an unproven caller still gets Premium's caps) or
//    "enforce" (an unproven caller gets the free caps).
// 4. Caps: each checked phone has its own allowance (Premium a day, free a
//    week), and each address has a daily one, so one stranger can't use up the
//    allowance everyone shares.
//
// Logs hold codes only: never a key, a token or an address.

import {
  CheckFailure,
  b64decode,
  b64url,
  checkIntegrity,
  concat,
  decodeIntegrity,
  hex,
  playSubscription,
  sameBytes,
  serviceAccount,
  sha256,
  utf8,
  verifyAssertion,
  verifyAttestation,
  verifyTransaction,
} from "./appcheck.js";

const BUNDLE_ID = "com.chessgamekiller.app";
const IOS_PRODUCTS = ["com.chessgamekiller.app.premium.yearly", "com.chessgamekiller.app.premium.monthly"];
const ANDROID_PRODUCTS = ["premium"];
const MAX_ATTEST_BODY = 32 * 1024;
const CHALLENGE_LIFE_MS = 5 * 60 * 1000;
const SESSION_LIFE_MS = 24 * 60 * 60 * 1000;
/** A proof that checked out isn't checked again for this long (or until it runs out). */
const PROOF_MEMORY_MS = 6 * 60 * 60 * 1000;

/**
 * The caps when no setting names one. Premium's are the app's own (50 talks,
 * 30 scans, 20 deep reviews a day). The free ones are twice the app's 3 a
 * week: the app's week starts on the phone's own first weekday and in its own
 * time zone, the server's on Monday UTC, so a player can fairly use two app
 * weeks inside one server week. An address gets twice a Premium phone a day.
 */
const DEFAULT_CAPS = {
  talk: { premium: 50, free: 6, address: 100 },
  scan: { premium: 30, free: 6, address: 60 },
  review: { premium: 20, free: 0, address: 40 },
};

/** What the apps show for each refusal. */
const MESSAGES = {
  update_required: "Please update Beauty of Chess to the newest version to keep using this.",
  app_check_failed: "This copy of Beauty of Chess couldn't be checked. Please update it from the store and try again.",
  device_limit: "That's today's limit on this phone. It opens again tomorrow.",
  free_limit: "That's this week's free ones on this phone. More on Monday, or far more with Premium.",
  premium_required: "This comes with Premium.",
  network_limit: "Too many requests from this network today. Please try again tomorrow.",
  rate_limited: "That was a lot at once. Wait a minute and try again.",
  daily_limit: "It's been a very busy day and today's allowance is used up. It opens again tomorrow.",
};

/** The line the apps show for an error code, or undefined. */
export function messageFor(code) {
  return MESSAGES[code];
}

function json(body, status = 200, headers = {}) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "content-type": "application/json", "cache-control": "no-store", ...headers },
  });
}

/** An error answer with the line the apps show. */
export function refusal(code, status, extra = {}, headers = {}) {
  return json({ error: code, message: MESSAGES[code], ...extra }, status, headers);
}

function modeOf(value) {
  const mode = String(value || "").trim().toLowerCase();
  return mode === "off" || mode === "enforce" ? mode : "log";
}

function header(request, name) {
  return (request.headers.get(name) || "").trim();
}

// ---------------------------------------------------------------------------
// Version

/** "1.2.10" as [1, 2, 10]; anything that isn't numbers and dots is version 0. */
function versionParts(text) {
  const clean = String(text || "").trim();
  return /^\d+(\.\d+){0,3}$/.test(clean) ? clean.split(".").map(Number) : [0];
}

/** True when version `a` is older than `b`. */
export function olderThan(a, b) {
  const [x, y] = [versionParts(a), versionParts(b)];
  for (let i = 0; i < Math.max(x.length, y.length); i += 1) {
    const diff = (x[i] || 0) - (y[i] || 0);
    if (diff !== 0) return diff < 0;
  }
  return false;
}

/**
 * The 426 answer when the app is older than MIN_VERSION (or MIN_VERSION_IOS /
 * MIN_VERSION_ANDROID for one platform), else null. An app that sends no
 * version is older than any minimum. Test builds with the debug token pass.
 */
export async function versionGate(request, env) {
  const platform = header(request, "x-app-platform").toLowerCase();
  const least =
    (platform === "ios" && env.MIN_VERSION_IOS) || (platform === "android" && env.MIN_VERSION_ANDROID) || env.MIN_VERSION || "";
  if (!String(least).trim()) return null;
  if (!olderThan(header(request, "x-app-version"), least)) return null;
  if (await hasDebugToken(request, env)) return null;
  return refusal("update_required", 426, { min: String(least).trim() });
}

// ---------------------------------------------------------------------------
// The debug token

/** True when the request carries the APP_CHECK_DEBUG_TOKEN secret (16 characters or more). */
async function hasDebugToken(request, env) {
  const secret = String(env.APP_CHECK_DEBUG_TOKEN || "").trim();
  const sent = header(request, "x-app-debug");
  if (secret.length < 16 || sent === "") return false;
  return sameBytes(await sha256(utf8(sent)), await sha256(utf8(secret)));
}

// ---------------------------------------------------------------------------
// Challenges: random, short-lived, and signed by the server so none need keeping

async function challengeKey(env) {
  const secret = String(env.APP_CHECK_SECRET || env.ANTHROPIC_API_KEY || "").trim();
  if (secret === "") return null;
  const material = await sha256(utf8(`app-check-challenge:${secret}`));
  return crypto.subtle.importKey("raw", material, { name: "HMAC", hash: "SHA-256" }, false, ["sign"]);
}

async function challengeMac(key, body) {
  return new Uint8Array(await crypto.subtle.sign("HMAC", key, body)).subarray(0, 16);
}

/** A fresh challenge (text), or null when the server has no secret to sign it with. */
export async function newChallenge(env, now = Date.now()) {
  const key = await challengeKey(env);
  if (!key) return null;
  const body = new Uint8Array(24);
  new DataView(body.buffer).setFloat64(0, now + CHALLENGE_LIFE_MS);
  crypto.getRandomValues(body.subarray(8));
  return b64url(concat(body, await challengeMac(key, body)));
}

/** True when `challenge` is one of ours and hasn't run out. */
export async function challengeHolds(env, challenge, now = Date.now()) {
  const key = await challengeKey(env);
  const bytes = b64decode(challenge);
  if (!key || !bytes || bytes.length !== 40) return false;
  const body = bytes.subarray(0, 24);
  if (!sameBytes(bytes.subarray(24), await challengeMac(key, body))) return false;
  return new DataView(body.buffer, body.byteOffset, 8).getFloat64(0) > now;
}

// ---------------------------------------------------------------------------
// Settings

/**
 * Our app IDs for App Attest: IOS_APP_IDS ("TEAMID.bundle, ..."), or the Apple team ID with the bundle ID.
 * The team ID is APPLE_TEAM_ID, or the APNS_TEAM_ID secret the game server's phone alerts already use.
 */
function appIds(env) {
  const listed = String(env.IOS_APP_IDS || "").split(",").map((id) => id.trim()).filter(Boolean);
  if (listed.length > 0) return listed;
  const team = [env.APPLE_TEAM_ID, env.APNS_TEAM_ID]
    .map((id) => String(id || "").trim().toUpperCase())
    .find((id) => /^[A-Z0-9]{10}$/.test(id));
  return team ? [`${team}.${env.IOS_BUNDLE_ID || BUNDLE_ID}`] : [];
}

function androidPackage(env) {
  return String(env.ANDROID_PACKAGE || BUNDLE_ID).trim();
}

function capFor(env, kind, tier) {
  const name = `${tier === "premium" ? "DEVICE_DAILY" : tier === "free" ? "FREE_WEEKLY" : "IP_DAILY"}_${kind.toUpperCase()}`;
  const value = Number(env[name]);
  if (env[name] !== undefined && env[name] !== "" && Number.isFinite(value) && value >= 0) return Math.floor(value);
  return (DEFAULT_CAPS[kind] || DEFAULT_CAPS.talk)[tier];
}

/** The caller's address for the daily cap: IPv6 by its /64, since one phone or script has the whole of it. */
export function addressKey(request) {
  const address = header(request, "cf-connecting-ip") || "unknown";
  if (!address.includes(":")) return address;
  const [head, tail = ""] = address.toLowerCase().split("::");
  const groups = head.split(":").filter(Boolean);
  if (address.includes("::")) {
    const rest = tail.split(":").filter(Boolean);
    while (groups.length + rest.length < 8) groups.push("0");
    groups.push(...rest);
  }
  return `${groups.slice(0, 4).map((group) => group.replace(/^0+(?=.)/, "")).join(":")}::/64`;
}

// ---------------------------------------------------------------------------
// The Device objects (one per checked phone, one per address)

function deviceStub(env, name) {
  return env.DEVICES.get(env.DEVICES.idFromName(name));
}

async function ask(env, name, path, body) {
  const answer = await deviceStub(env, name).fetch(`https://device${path}`, {
    method: "POST",
    headers: { "content-type": "application/json" },
    body: JSON.stringify(body),
  });
  return answer.json();
}

function utcDay(now) {
  return new Date(now).toISOString().slice(0, 10);
}

/** The Monday (UTC) of the week that holds `now`, as a date. */
function utcWeek(now) {
  const date = new Date(now);
  const sinceMonday = (date.getUTCDay() + 6) % 7;
  return utcDay(Date.UTC(date.getUTCFullYear(), date.getUTCMonth(), date.getUTCDate() - sinceMonday));
}

/**
 * One checked phone (its App Attest key and counter, or its Android pass) and
 * what it has used today and this week; or one address and what it has used
 * today. Only the worker can reach it.
 */
export class Device {
  constructor(ctx) {
    this.ctx = ctx;
  }

  async fetch(request) {
    const path = new URL(request.url).pathname;
    let body;
    try {
      body = await request.json();
    } catch {
      return json({ error: "bad_request" }, 400);
    }
    if (path === "/register") return json(await this.register(body));
    if (path === "/session") return json(await this.session(body));
    if (path === "/enter") return json(await this.enter(body));
    if (path === "/take") return json(await this.take(body));
    if (path === "/refund") return json(await this.refund(body));
    return json({ error: "not_found" }, 404);
  }

  /** Keeps a newly attested iPhone key. A key already kept keeps its counter. */
  async register({ publicKey, environment }) {
    const kept = await this.ctx.storage.get("key");
    if (!kept || kept.publicKey !== publicKey) await this.ctx.storage.put("key", { publicKey, environment, counter: 0 });
    return { ok: true };
  }

  /** Keeps an Android phone's pass (its hash) until it runs out. */
  async session({ hash, until }) {
    await this.ctx.storage.put("session", { hash, until });
    return { ok: true };
  }

  /**
   * Checks one request: an iPhone's assertion against the kept key (and moves
   * the counter on), or an Android pass against the kept one. status is "ok",
   * "unknown" (no key or pass here: the app should attest again), "expired" or
   * "failed" (with why).
   */
  async enter({ assertion, clientData, appIds: ids, sessionHash, now = Date.now() }) {
    if (typeof sessionHash === "string") {
      const session = await this.ctx.storage.get("session");
      if (!session) return { status: "unknown" };
      if (session.until <= now) return { status: "expired" };
      return session.hash === sessionHash ? { status: "ok" } : { status: "failed", why: "bad_session" };
    }
    const key = await this.ctx.storage.get("key");
    if (!key) return { status: "unknown" };
    try {
      const bytes = b64decode(assertion);
      if (!bytes) throw new CheckFailure("bad_assertion");
      const { counter } = await verifyAssertion({
        assertion: bytes,
        clientData: utf8(String(clientData)),
        publicKey: key.publicKey,
        appIds: Array.isArray(ids) ? ids : [],
        counter: key.counter,
      });
      await this.ctx.storage.put("key", { ...key, counter });
      return { status: "ok", environment: key.environment };
    } catch (error) {
      return { status: "failed", why: error instanceof CheckFailure ? error.code : "error" };
    }
  }

  /** Takes one `kind` from this day's or this week's allowance, if it is still under `limit`. */
  async take({ kind, limit, period = "day", now = Date.now() }) {
    const stamp = period === "week" ? utcWeek(now) : utcDay(now);
    const name = `use:${period}`;
    const saved = await this.ctx.storage.get(name);
    const used = saved && saved.stamp === stamp ? saved : { stamp, counts: {} };
    const count = Number(used.counts[kind]) || 0;
    if (count >= limit) return { ok: false, used: count };
    await this.ctx.storage.put(name, { stamp, counts: { ...used.counts, [kind]: count + 1 } });
    return { ok: true, used: count + 1 };
  }

  /** Hands one back, because what it was taken for never started. */
  async refund({ kind, period = "day", now = Date.now() }) {
    const stamp = period === "week" ? utcWeek(now) : utcDay(now);
    const name = `use:${period}`;
    const saved = await this.ctx.storage.get(name);
    const count = saved && saved.stamp === stamp ? Number(saved.counts[kind]) || 0 : 0;
    if (count > 0) await this.ctx.storage.put(name, { stamp, counts: { ...saved.counts, [kind]: count - 1 } });
    return { ok: true };
  }
}

// ---------------------------------------------------------------------------
// POST /app/challenge and POST /app/attest

async function overLimit(limiter, request) {
  if (!limiter) return false;
  try {
    const { success } = await limiter.limit({ key: header(request, "cf-connecting-ip") || "unknown" });
    return !success;
  } catch {
    return false;
  }
}

async function readJson(request) {
  if (Number(request.headers.get("content-length") || 0) > MAX_ATTEST_BODY) return null;
  try {
    const text = await request.text();
    if (text.length > MAX_ATTEST_BODY) return null;
    const value = JSON.parse(text);
    return value !== null && typeof value === "object" && !Array.isArray(value) ? value : null;
  } catch {
    return null;
  }
}

const KEY_ID = /^[A-Za-z0-9+/]{20,64}={0,2}$/;
const INSTALL_ID = /^[A-Za-z0-9_-]{16,64}$/;

/**
 * Answers the app-check addresses, or null when the request is for something
 * else. `deps` may swap { fetch, now, attestRoot } in tests.
 */
export async function appCheckRoutes(request, env, url, deps = {}) {
  if (url.pathname !== "/app/challenge" && url.pathname !== "/app/attest") return null;
  if (request.method !== "POST") return json({ error: "method_not_allowed" }, 405, { allow: "POST" });
  if (await overLimit(env.ATTEST_LIMITER, request)) return refusal("rate_limited", 429, {}, { "retry-after": "60" });
  const now = deps.now ? deps.now() : Date.now();

  if (url.pathname === "/app/challenge") {
    // No team ID: an iPhone could never pass, so it isn't sent through a handshake for nothing.
    if (header(request, "x-app-platform").toLowerCase() === "ios" && appIds(env).length === 0) {
      return json({ error: "not_configured" }, 503);
    }
    const challenge = await newChallenge(env, now);
    if (!challenge) return json({ error: "not_configured" }, 503);
    return json({ challenge, expires: now + CHALLENGE_LIFE_MS });
  }

  if (!env.DEVICES) return json({ error: "not_configured" }, 503);
  const body = await readJson(request);
  if (!body) return json({ error: "bad_request" }, 400);
  if (!(await challengeHolds(env, body.challenge, now))) return json({ error: "bad_challenge" }, 400);
  try {
    if (body.platform === "ios") return await attestIPhone(body, env, deps, now);
    if (body.platform === "android") return await attestAndroid(body, env, deps, now);
  } catch (error) {
    const why = error instanceof CheckFailure ? error.code : "error";
    console.log(JSON.stringify({ app_attest: "refused", platform: body.platform, why }));
    // Google couldn't be asked: the app may simply try again later.
    if (why === "google_failed" || why === "google_auth") return json({ error: "upstream" }, 502);
    return refusal("app_check_failed", 401, { why });
  }
  return json({ error: "bad_request" }, 400);
}

async function attestIPhone(body, env, deps, now) {
  const ids = appIds(env);
  if (ids.length === 0) return json({ error: "not_configured" }, 503);
  const attestation = b64decode(body.attestation);
  if (typeof body.keyId !== "string" || !KEY_ID.test(body.keyId) || !attestation) return json({ error: "bad_request" }, 400);
  const key = await verifyAttestation({
    attestation,
    clientData: utf8(body.challenge),
    keyId: body.keyId,
    appIds: ids,
    root: deps.attestRoot,
    now,
  });
  await ask(env, `i:${body.keyId}`, "/register", key);
  console.log(JSON.stringify({ app_attest: "ok", platform: "ios", environment: key.environment }));
  return json({ ok: true });
}

async function attestAndroid(body, env, deps, now) {
  const account = serviceAccount(env);
  if (!account) return json({ error: "not_configured" }, 503);
  if (typeof body.install !== "string" || !INSTALL_ID.test(body.install) || typeof body.token !== "string" || body.token.length < 20) {
    return json({ error: "bad_request" }, 400);
  }
  const packageName = androidPackage(env);
  const verdict = await decodeIntegrity({ token: body.token, packageName, account, fetch: deps.fetch, now });
  checkIntegrity(verdict, { packageName, requestHash: await integrityHash(body.install, body.challenge), now });
  const pass = new Uint8Array(32);
  crypto.getRandomValues(pass);
  const session = b64url(pass);
  const until = now + SESSION_LIFE_MS;
  await ask(env, `a:${body.install}`, "/session", { hash: hex(await sha256(utf8(session))), until });
  console.log(JSON.stringify({ app_attest: "ok", platform: "android" }));
  return json({ ok: true, session, expires: until });
}

/** What the Android app asks Google Play to sign: its install id and our challenge, hashed. */
export async function integrityHash(install, challenge) {
  return hex(await sha256(utf8(`${install}\n${challenge}`)));
}

/** What an iPhone's assertion signs for a request: the path and the body's hash. */
export async function assertionData(path, body) {
  return `${path}\n${hex(await sha256(body))}`;
}

// ---------------------------------------------------------------------------
// Admitting one request

/** Proofs of Premium that checked out, by their hash, while this worker is awake. */
const provenPremium = new Map();

/**
 * Whether the request's X-App-Premium proves Premium. "proven", "unproven"
 * (none sent, or it can't be checked here) or "invalid".
 */
async function premiumProof(request, env, deps, now) {
  const proof = header(request, "x-app-premium");
  if (proof === "") return "unproven";
  const name = hex(await sha256(utf8(proof)));
  const kept = provenPremium.get(name);
  if (kept && kept > now) return "proven";
  const android = header(request, "x-app-platform").toLowerCase() === "android";
  try {
    let expires;
    if (android) {
      const account = serviceAccount(env);
      if (!account) return "unproven";
      const products = String(env.ANDROID_PRODUCTS || "").split(",").map((id) => id.trim()).filter(Boolean);
      ({ expires } = await playSubscription({
        token: proof,
        packageName: androidPackage(env),
        products: products.length > 0 ? products : ANDROID_PRODUCTS,
        account,
        fetch: deps.fetch,
        now,
      }));
    } else {
      ({ expires } = await verifyTransaction({
        jws: proof,
        bundleId: env.IOS_BUNDLE_ID || BUNDLE_ID,
        products: IOS_PRODUCTS,
        root: deps.storeRoot,
        now,
      }));
    }
    if (provenPremium.size > 2000) provenPremium.clear();
    provenPremium.set(name, Math.min(expires, now + PROOF_MEMORY_MS));
    return "proven";
  } catch (error) {
    const why = error instanceof CheckFailure ? error.code : "error";
    // Google being down mustn't turn a paying player into a free one.
    return why === "google_failed" || why === "google_auth" ? "unproven" : "invalid";
  }
}

/** Who is asking: { status, device } where device names the checked phone, or null. */
async function identify(request, env, path, body, now) {
  if (await hasDebugToken(request, env)) return { status: "debug", device: null };
  const keyId = header(request, "x-app-key");
  const assertion = header(request, "x-app-assertion");
  if (keyId !== "" || assertion !== "") {
    const ids = appIds(env);
    if (!KEY_ID.test(keyId) || assertion === "" || assertion.length > 4096 || ids.length === 0) {
      return { status: "failed", why: ids.length === 0 ? "not_configured" : "bad_assertion", device: null };
    }
    const name = `i:${keyId}`;
    const answer = await ask(env, name, "/enter", { assertion, clientData: await assertionData(path, body), appIds: ids, now });
    return { status: answer.status, why: answer.why, device: answer.status === "ok" ? name : null };
  }
  const install = header(request, "x-app-install");
  const session = header(request, "x-app-session");
  if (install !== "" && session !== "") {
    if (!INSTALL_ID.test(install) || session.length > 200) return { status: "failed", why: "bad_session", device: null };
    const name = `a:${install}`;
    const answer = await ask(env, name, "/enter", { sessionHash: hex(await sha256(utf8(session))), now });
    return { status: answer.status, why: answer.why, device: answer.status === "ok" ? name : null };
  }
  return { status: "none", device: null };
}

/**
 * Decides whether one talk, scan or review may go ahead, and counts it.
 * `kind` is "talk", "scan" or "review"; `body` the request's bytes (an
 * iPhone signs their hash). Returns { refuse } with the answer to send, or
 * { status, refund } to go on: `status` goes back in the X-App-Check header
 * ("ok", "debug", "none", "unknown", "expired", "failed", "off"), and
 * `refund()` hands the counts back if the shared daily allowance then says no.
 * Without the DEVICES binding nothing is checked or counted.
 */
export async function admit(request, env, { kind, path, body }, deps = {}) {
  const none = { status: "off", refund: async () => {} };
  if (!env.DEVICES) return none;
  const now = deps.now ? deps.now() : Date.now();
  const mode = modeOf(env.APP_CHECK);
  const premiumMode = modeOf(env.PREMIUM_CHECK);
  const platform = header(request, "x-app-platform").toLowerCase() || "none";

  let who = { status: "off", device: null };
  if (mode !== "off") {
    try {
      who = await identify(request, env, path, body, now);
    } catch {
      who = { status: "failed", why: "error", device: null };
    }
  }
  const log = { app_check: who.status, mode, kind, platform: ["ios", "android"].includes(platform) ? platform : "none" };
  if (who.why) log.why = who.why;
  const refuse = (response, outcome) => {
    console.log(JSON.stringify({ ...log, outcome }));
    response.headers.set("x-app-check", who.status);
    return { refuse: response };
  };
  if (mode === "enforce" && !who.device && who.status !== "debug") {
    return refuse(refusal("app_check_failed", 401, { check: who.status }), "refused");
  }
  // Test builds and CI: let in, and only the shared daily allowance counts.
  if (who.status === "debug") {
    console.log(JSON.stringify({ ...log, outcome: "ok" }));
    return { status: "debug", refund: async () => {} };
  }

  let tier = "premium";
  if (premiumMode !== "off") {
    const proof = await premiumProof(request, env, deps, now);
    log.premium = proof;
    if (proof !== "proven" && premiumMode === "enforce") tier = "free";
  }

  // The address's own day first, then the phone's (or, with no checked phone, the address's free week).
  const address = `ip:${addressKey(request)}`;
  const steps = [{ name: address, period: "day", limit: capFor(env, kind, "address"), code: "network_limit" }];
  if (tier === "free") {
    steps.push({ name: who.device || address, period: "week", limit: capFor(env, kind, "free"), code: "free_limit" });
  } else if (who.device) {
    steps.push({ name: who.device, period: "day", limit: capFor(env, kind, "premium"), code: "device_limit" });
  }
  const taken = [];
  const refund = async () => {
    for (const step of taken.splice(0)) {
      await ask(env, step.name, "/refund", { kind, period: step.period, now }).catch(() => {});
    }
  };
  for (const step of steps) {
    let answer;
    try {
      answer = await ask(env, step.name, "/take", { kind, limit: step.limit, period: step.period, now });
    } catch {
      // A counter that can't be reached mustn't stop the player; the shared daily allowance still holds.
      log.counter = "failed";
      continue;
    }
    if (!answer.ok) {
      await refund();
      const code = step.code === "free_limit" && step.limit === 0 ? "premium_required" : step.code;
      return refuse(refusal(code, code === "premium_required" ? 403 : 429), code);
    }
    taken.push(step);
  }
  console.log(JSON.stringify({ ...log, tier, outcome: "ok" }));
  return { status: who.status, refund };
}
