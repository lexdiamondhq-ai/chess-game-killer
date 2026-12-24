import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { test } from "node:test";
import { b64encode } from "../src/appcheck.js";
import { Device, addressKey, assertionData, challengeHolds, integrityHash, messageFor, newChallenge, olderThan } from "../src/guard.js";
import { TalkBudget, createHandler } from "../src/index.js";
import { appStore, authority, googleAccount, phone } from "./mint.js";

const NOW = Date.UTC(2026, 11, 18, 12);
const DAY = 24 * 60 * 60 * 1000;
const APP_ID = "TEAM123456.com.chessgamekiller.app";
const FEN = "r1bqk2r/pppp1ppp/2n2n2/2b1p3/2B1P3/3P1N2/PPP2PPP/RNBQK2R w KQkq - 1 5";
const TALK = JSON.stringify({ v: 1, fen: FEN, said: "I'll castle", voice: false });
/** A whole graded game, as the app sends it to /review. */
const REVIEW_BODY = { ...JSON.parse(readFileSync(new URL("./fixtures/review-game.json", import.meta.url), "utf8")), voice: false };
const DEBUG_TOKEN = "debug-token-for-ci-only-1234";

function memoryStorage() {
  const saved = new Map();
  return { get: async (key) => saved.get(key), put: async (key, value) => void saved.set(key, structuredClone(value)) };
}

/** A Durable Object namespace of `Class`, one object per name, each with its own memory. */
function namespace(Class) {
  const objects = new Map();
  return {
    names: () => [...objects.keys()],
    idFromName: (name) => ({ name }),
    get: ({ name }) => {
      if (!objects.has(name)) objects.set(name, new Class({ storage: memoryStorage() }));
      return { fetch: (url, init) => objects.get(name).fetch(new Request(url, init)) };
    },
  };
}

/** The coach with Claude faked, a clock that can be moved, and the guard's bindings. */
function setup(t, vars = {}, steps = {}) {
  const logs = [];
  t.mock.method(console, "log", (line) => logs.push(line));
  const clock = { now: NOW };
  const talks = [];
  const handler = createHandler({
    makeClient: () => ({}),
    describePosition: () => ({}),
    parseClaims: async () => ({ about: true, move: null, claims: [] }),
    verifyTalk: () => ({ checked: { understood: true }, spoken: {} }),
    wordAnswer: async () => {
      talks.push(1);
      return { text: "Good plan.", source: "leo" };
    },
    writeReview: async () => [{ title: "The game", text: "A fine game." }],
    now: () => clock.now,
    ...steps,
  });
  const env = {
    ANTHROPIC_API_KEY: "sk-ant-test",
    APPLE_TEAM_ID: "TEAM123456",
    BUDGET: namespace(TalkBudget),
    DEVICES: namespace(Device),
    ...vars,
  };
  const post = async (path, body, headers = {}) => {
    const response = await handler.fetch(
      new Request(`https://coach.example${path}`, {
        method: "POST",
        headers: { "content-type": "application/json", "cf-connecting-ip": "203.0.113.9", ...headers },
        body: typeof body === "string" ? body : JSON.stringify(body),
      }),
      env,
    );
    const text = await response.text();
    let json = null;
    try {
      json = JSON.parse(text.split("\n")[0]);
    } catch {
      // A stream's first line always parses; anything else is left null.
    }
    return { status: response.status, json, headers: response.headers };
  };
  return { handler, env, post, clock, talks, logs };
}

/** Attests a test iPhone with the server and returns the headers for one signed request. */
async function attestedPhone(t, world, ca = authority(NOW)) {
  const device = phone(ca);
  const { json: asked } = await world.post("/app/challenge", {});
  const { keyId, attestation } = device.attest(asked.challenge);
  const answer = await world.post("/app/attest", { platform: "ios", keyId, challenge: asked.challenge, attestation: b64encode(attestation) });
  assert.equal(answer.status, 200, JSON.stringify(answer.json));
  const sign = async (path, body, options) => ({
    "x-app-platform": "ios",
    "x-app-version": "1.0.0",
    "x-app-key": keyId,
    "x-app-assertion": b64encode(device.assert(await assertionData(path, new TextEncoder().encode(body)), options)),
  });
  return { device, keyId, sign };
}

/** setup() whose App Attest root is the test authority's. */
function world(t, vars = {}, extra = {}) {
  const ca = authority(NOW);
  const made = setup(t, vars, { attestRoot: ca.root, ...extra });
  return { ...made, ca };
}

test("the guard's two files are the same in the coach and the scanner", () => {
  for (const file of ["appcheck.js", "guard.js"]) {
    const here = readFileSync(new URL(`../src/${file}`, import.meta.url), "utf8");
    const there = readFileSync(new URL(`../../scanner/src/${file}`, import.meta.url), "utf8");
    assert.equal(here, there, `coach/src/${file} and scanner/src/${file} differ: change both`);
  }
});

// --- Versions -------------------------------------------------------------------

test("versions compare by their numbers, not as text", () => {
  assert.equal(olderThan("1.9", "1.10"), true);
  assert.equal(olderThan("1.10", "1.9"), false);
  assert.equal(olderThan("1.0", "1.0.0"), false);
  assert.equal(olderThan("", "1.0"), true);
  assert.equal(olderThan("banana", "0.1"), true);
  assert.equal(olderThan("2", "1.9.9"), false);
});

test("an app older than MIN_VERSION is asked to update, with a line to show", async (t) => {
  const { post, talks } = setup(t, { MIN_VERSION: "1.2" });
  const old = await post("/talk", TALK, { "x-app-version": "1.1.9", "x-app-platform": "ios" });
  assert.equal(old.status, 426);
  assert.deepEqual(old.json, { error: "update_required", message: messageFor("update_required"), min: "1.2" });
  assert.match(old.json.message, /update/i);
  // An app from before versions were sent is older than any minimum.
  assert.equal((await post("/talk", TALK)).status, 426);
  assert.equal((await post("/review", "{}")).status, 426);
  assert.equal(talks.length, 0);
  assert.equal((await post("/talk", TALK, { "x-app-version": "1.2", "x-app-platform": "ios" })).status, 200);
  assert.equal((await post("/talk", TALK, { "x-app-version": "2.0.1", "x-app-platform": "android" })).status, 200);
});

test("each platform can have its own minimum, and no minimum lets everyone in", async (t) => {
  const { post } = setup(t, { MIN_VERSION_ANDROID: "1.5" });
  assert.equal((await post("/talk", TALK, { "x-app-version": "1.0", "x-app-platform": "android" })).status, 426);
  assert.equal((await post("/talk", TALK, { "x-app-version": "1.0", "x-app-platform": "ios" })).status, 200);
  assert.equal((await post("/talk", TALK)).status, 200);
});

// --- Challenges -----------------------------------------------------------------

test("a challenge is ours for five minutes and can't be made up", async () => {
  const env = { ANTHROPIC_API_KEY: "sk-ant-test" };
  const challenge = await newChallenge(env, NOW);
  assert.equal(await challengeHolds(env, challenge, NOW + 60_000), true);
  assert.equal(await challengeHolds(env, challenge, NOW + 6 * 60_000), false);
  assert.equal(await challengeHolds({ ANTHROPIC_API_KEY: "another" }, challenge, NOW), false);
  const forged = challenge.slice(0, -2) + (challenge.endsWith("AA") ? "BB" : "AA");
  assert.equal(await challengeHolds(env, forged, NOW), false);
  assert.equal(await challengeHolds(env, "", NOW), false);
  assert.equal(await challengeHolds(env, undefined, NOW), false);
  assert.notEqual(await newChallenge(env, NOW), challenge);
  assert.equal(await newChallenge({}, NOW), null);
});

// --- iPhone: App Attest through the server ----------------------------------------

test("log (the default): today's app, which proves nothing, still talks", async (t) => {
  const { post, logs } = setup(t);
  const answer = await post("/talk", TALK);
  assert.equal(answer.status, 200);
  assert.equal(answer.headers.get("x-app-check"), "none");
  assert.ok(logs.some((line) => /"app_check":"none"/.test(line) && /"mode":"log"/.test(line)));
});

test("enforce: without proof the answer is 401 with a line to show, and Claude isn't asked", async (t) => {
  const { post, talks } = setup(t, { APP_CHECK: "enforce" });
  const answer = await post("/talk", TALK);
  assert.equal(answer.status, 401);
  assert.equal(answer.json.error, "app_check_failed");
  assert.equal(answer.json.message, messageFor("app_check_failed"));
  assert.equal(answer.headers.get("x-app-check"), "none");
  assert.equal((await post("/review", "{}")).status, 400, "a bad body is still a bad body first");
  assert.equal(talks.length, 0);
});

test("enforce: an attested iPhone talks, each request signed once", async (t) => {
  const w = world(t, { APP_CHECK: "enforce" });
  const iphone = await attestedPhone(t, w, w.ca);
  const first = await w.post("/talk", TALK, await iphone.sign("/talk", TALK));
  assert.equal(first.status, 200);
  assert.equal(first.headers.get("x-app-check"), "ok");
  assert.equal((await w.post("/talk", TALK, await iphone.sign("/talk", TALK))).status, 200);
  assert.equal(w.talks.length, 2);
});

test("enforce: a signature can't be used twice, for another body or for another address", async (t) => {
  const w = world(t, { APP_CHECK: "enforce" });
  const iphone = await attestedPhone(t, w, w.ca);
  const headers = await iphone.sign("/talk", TALK);
  assert.equal((await w.post("/talk", TALK, headers)).status, 200);
  const again = await w.post("/talk", TALK, headers);
  assert.equal(again.status, 401);
  assert.equal(again.headers.get("x-app-check"), "failed");
  const other = TALK.replace("castle", "resign");
  assert.equal((await w.post("/talk", other, await iphone.sign("/talk", TALK))).status, 401);
  assert.equal((await w.post("/talk", TALK, await iphone.sign("/review", TALK))).status, 401);
  assert.equal(w.talks.length, 1);
});

test("enforce: a key the server never attested is told so, so the app attests again", async (t) => {
  const w = world(t, { APP_CHECK: "enforce" });
  const stranger = phone(w.ca);
  const answer = await w.post("/talk", TALK, {
    "x-app-key": stranger.keyId,
    "x-app-assertion": b64encode(stranger.assert(await assertionData("/talk", new TextEncoder().encode(TALK)))),
  });
  assert.equal(answer.status, 401);
  assert.equal(answer.json.check, "unknown");
  assert.equal(answer.headers.get("x-app-check"), "unknown");
});

test("attesting needs our challenge, Apple's chain and our app", async (t) => {
  const w = world(t);
  const device = phone(w.ca);
  const made = device.attest("made-up-challenge");
  const body = { platform: "ios", keyId: made.keyId, attestation: b64encode(made.attestation) };
  assert.equal((await w.post("/app/attest", { ...body, challenge: "made-up-challenge" })).json.error, "bad_challenge");

  const { json: asked } = await w.post("/app/challenge", {});
  // Attested under some other authority: not Apple's.
  const forged = phone(authority(NOW)).attest(asked.challenge);
  const refused = await w.post("/app/attest", { platform: "ios", keyId: forged.keyId, challenge: asked.challenge, attestation: b64encode(forged.attestation) });
  assert.equal(refused.status, 401);
  assert.deepEqual([refused.json.error, refused.json.why], ["app_check_failed", "bad_chain"]);
  // Another team's app.
  const theirs = phone(w.ca, { appId: "OTHERTEAM1.com.chessgamekiller.app" }).attest(asked.challenge);
  const wrongApp = await w.post("/app/attest", { platform: "ios", keyId: theirs.keyId, challenge: asked.challenge, attestation: b64encode(theirs.attestation) });
  assert.equal(wrongApp.json.why, "wrong_app");
  assert.deepEqual(w.env.DEVICES.names(), [], "nothing is kept for a refused phone");
  assert.equal((await w.post("/app/attest", "not json")).status, 400);
});

test("without the team ID the server says it isn't set up, rather than trusting anyone", async (t) => {
  const w = world(t, { APPLE_TEAM_ID: "" });
  const { json: asked } = await w.post("/app/challenge", {});
  const made = phone(w.ca).attest(asked.challenge);
  const answer = await w.post("/app/attest", { platform: "ios", keyId: made.keyId, challenge: asked.challenge, attestation: b64encode(made.attestation) });
  assert.equal(answer.status, 503);
});

// --- The debug token --------------------------------------------------------------

test("the team ID the phone alerts use is enough for an iPhone to pass", async (t) => {
  const w = world(t, { APPLE_TEAM_ID: "", APNS_TEAM_ID: "TEAM123456", APP_CHECK: "enforce" });
  const { sign } = await attestedPhone(t, w, w.ca);
  assert.equal((await w.post("/talk", TALK, await sign("/talk", TALK))).status, 200);
  assert.equal((await w.post("/talk", TALK)).status, 401);
});

test("without a team ID an iPhone is told at once, before it makes a key", async (t) => {
  const w = world(t, { APPLE_TEAM_ID: "" });
  const asked = await w.post("/app/challenge", {}, { "x-app-platform": "ios" });
  assert.equal(asked.status, 503);
  assert.equal(asked.json.error, "not_configured");
  // Android doesn't need Apple's team ID.
  assert.equal((await w.post("/app/challenge", {}, { "x-app-platform": "android" })).status, 200);
});

test("test builds and CI pass with the debug token, and only with the right one", async (t) => {
  const { post } = setup(t, { APP_CHECK: "enforce", APP_CHECK_DEBUG_TOKEN: DEBUG_TOKEN, MIN_VERSION: "9.0" });
  const ok = await post("/talk", TALK, { "x-app-debug": DEBUG_TOKEN });
  assert.equal(ok.status, 200);
  assert.equal(ok.headers.get("x-app-check"), "debug");
  assert.equal((await post("/talk", TALK, { "x-app-debug": "debug-token-for-ci-only-0000", "x-app-version": "9.0" })).status, 401);
});

test("a short or missing debug secret opens nothing", async (t) => {
  for (const secret of [undefined, "", "short"]) {
    const { post } = setup(t, { APP_CHECK: "enforce", APP_CHECK_DEBUG_TOKEN: secret });
    assert.equal((await post("/talk", TALK, { "x-app-debug": secret || "" })).status, 401);
  }
});

// --- Android: Play Integrity through the server -------------------------------------

function fakeGoogle(verdictFor) {
  return async (url, init = {}) => {
    if (String(url).includes("oauth2")) return Response.json({ access_token: "google-access", expires_in: 3600 });
    if (String(url).includes("playintegrity")) {
      const verdict = await verdictFor(JSON.parse(init.body).integrity_token);
      return verdict ? Response.json({ tokenPayloadExternal: verdict }) : new Response("{}", { status: 400 });
    }
    return Response.json({ subscriptionState: "SUBSCRIPTION_STATE_ACTIVE", lineItems: [{ productId: "premium", expiryTime: new Date(NOW + DAY).toISOString() }] });
  };
}

const INSTALL = "install-0123456789abcdef";

/** Google answering as it would for a real phone running the store's app: the token names the hash it was asked for. */
function realPhoneVerdict(token) {
  return {
    requestDetails: { requestPackageName: "com.chessgamekiller.app", requestHash: token.replace("integrity:", ""), timestampMillis: String(NOW) },
    appIntegrity: { appRecognitionVerdict: "PLAY_RECOGNIZED" },
    deviceIntegrity: { deviceRecognitionVerdict: ["MEETS_DEVICE_INTEGRITY"] },
  };
}

async function androidPass(w) {
  const { json: asked } = await w.post("/app/challenge", {});
  const token = `integrity:${await integrityHash(INSTALL, asked.challenge)}`;
  return w.post("/app/attest", { platform: "android", install: INSTALL, challenge: asked.challenge, token });
}

test("enforce: an Android phone Google vouches for gets a day's pass and talks with it", async (t) => {
  const w = setup(t, { APP_CHECK: "enforce", GOOGLE_SERVICE_ACCOUNT_JSON: googleAccount() }, { fetch: fakeGoogle(realPhoneVerdict) });
  const pass = await androidPass(w);
  assert.equal(pass.status, 200, JSON.stringify(pass.json));
  assert.equal(pass.json.expires, NOW + DAY);
  const headers = { "x-app-platform": "android", "x-app-install": INSTALL, "x-app-session": pass.json.session };
  const answer = await w.post("/talk", TALK, headers);
  assert.equal(answer.status, 200);
  assert.equal(answer.headers.get("x-app-check"), "ok");
  assert.equal((await w.post("/talk", TALK, { ...headers, "x-app-session": "made-up-session-value" })).status, 401);
  // A day later the pass has run out: the app is told, and asks Google again.
  w.clock.now = NOW + DAY + 1;
  const late = await w.post("/talk", TALK, headers);
  assert.equal(late.status, 401);
  assert.equal(late.json.check, "expired");
});

test("an Android pass is refused for a token made for another request, a changed app or a rooted phone", async (t) => {
  const verdicts = [
    (token) => ({ ...realPhoneVerdict(token), requestDetails: { ...realPhoneVerdict(token).requestDetails, requestHash: "someone-elses" } }),
    (token) => ({ ...realPhoneVerdict(token), appIntegrity: { appRecognitionVerdict: "UNRECOGNIZED_VERSION" } }),
    (token) => ({ ...realPhoneVerdict(token), deviceIntegrity: { deviceRecognitionVerdict: [] } }),
    () => null,
  ];
  for (const verdict of verdicts) {
    const w = setup(t, { GOOGLE_SERVICE_ACCOUNT_JSON: googleAccount() }, { fetch: fakeGoogle(verdict) });
    const pass = await androidPass(w);
    assert.equal(pass.status, 401);
    assert.equal(pass.json.error, "app_check_failed");
    assert.deepEqual(w.env.DEVICES.names(), []);
  }
  // Without the service account the server can't ask Google at all.
  const bare = setup(t, {}, { fetch: fakeGoogle(realPhoneVerdict) });
  assert.equal((await androidPass(bare)).status, 503);
});

// --- Caps ---------------------------------------------------------------------------

test("a checked phone has its own day: past it only that phone is refused", async (t) => {
  const w = world(t, { DEVICE_DAILY_TALK: "2", IP_DAILY_TALK: "50" });
  const mine = await attestedPhone(t, w, w.ca);
  const yours = await attestedPhone(t, w, w.ca);
  assert.equal((await w.post("/talk", TALK, await mine.sign("/talk", TALK))).status, 200);
  assert.equal((await w.post("/talk", TALK, await mine.sign("/talk", TALK))).status, 200);
  const third = await w.post("/talk", TALK, await mine.sign("/talk", TALK));
  assert.equal(third.status, 429);
  assert.deepEqual(third.json, { error: "device_limit", message: messageFor("device_limit") });
  assert.equal((await w.post("/talk", TALK, await yours.sign("/talk", TALK))).status, 200);
  // Tomorrow (UTC) it opens again.
  w.clock.now = NOW + DAY;
  assert.equal((await w.post("/talk", TALK, await mine.sign("/talk", TALK))).status, 200);
  assert.equal(w.talks.length, 4);
});

test("one address can't use up everyone's day, whatever it claims to be", async (t) => {
  const w = setup(t, { IP_DAILY_TALK: "3", DAILY_TALKS: "400" });
  for (let i = 0; i < 3; i += 1) assert.equal((await w.post("/talk", TALK)).status, 200);
  const fourth = await w.post("/talk", TALK, { "x-app-install": "made-up-install-0001", "x-app-platform": "android" });
  assert.equal(fourth.status, 429);
  assert.deepEqual(fourth.json, { error: "network_limit", message: messageFor("network_limit") });
  // Someone else, somewhere else, is not affected.
  assert.equal((await w.post("/talk", TALK, { "cf-connecting-ip": "198.51.100.7" })).status, 200);
  assert.equal(w.talks.length, 4);
});

test("an IPv6 caller is counted by its /64, which is one phone or one script", () => {
  const key = (address) => addressKey(new Request("https://x.example", { headers: { "cf-connecting-ip": address } }));
  assert.equal(key("2001:db8:12:34:aaaa:bbbb:cccc:dddd"), key("2001:0db8:0012:0034::1"));
  assert.notEqual(key("2001:db8:12:34::1"), key("2001:db8:12:35::1"));
  assert.equal(key("2001:db8::1"), "2001:db8:0:0::/64");
  assert.equal(key("203.0.113.9"), "203.0.113.9");
});

test("when the shared day is used up, the caller's own count is handed back", async (t) => {
  const w = setup(t, { DAILY_TALKS: "1", IP_DAILY_TALK: "2" });
  assert.equal((await w.post("/talk", TALK)).status, 200);
  for (let i = 0; i < 4; i += 1) {
    const answer = await w.post("/talk", TALK);
    assert.equal(answer.status, 429);
    assert.equal(answer.json.error, "daily_limit", "never network_limit: the refused tries weren't counted");
    assert.match(answer.json.message, /tomorrow/);
  }
});

test("a request that is refused for its body costs nothing", async (t) => {
  const w = setup(t, { IP_DAILY_TALK: "1" });
  assert.equal((await w.post("/talk", "{}")).status, 400);
  assert.equal((await w.post("/talk", TALK)).status, 200);
});

// --- Premium ------------------------------------------------------------------------

const PURCHASE = {
  bundleId: "com.chessgamekiller.app",
  productId: "com.chessgamekiller.app.premium.monthly",
  expiresDate: NOW + 20 * DAY,
  signedDate: NOW - 1000,
};

test("log (the default): a caller who proves nothing still gets Premium's caps", async (t) => {
  const w = setup(t, { FREE_WEEKLY_TALK: "1" });
  assert.equal((await w.post("/talk", TALK)).status, 200);
  assert.equal((await w.post("/talk", TALK)).status, 200);
  assert.ok(w.logs.some((line) => /"premium":"unproven"/.test(line)));
});

test("enforce: without the store's proof a phone gets the free week, with it Premium's day", async (t) => {
  const store = appStore(NOW);
  const w = world(t, { APP_CHECK: "enforce", PREMIUM_CHECK: "enforce", FREE_WEEKLY_TALK: "2", DEVICE_DAILY_TALK: "5" }, { storeRoot: store.root });
  const free = await attestedPhone(t, w, w.ca);
  assert.equal((await w.post("/talk", TALK, await free.sign("/talk", TALK))).status, 200);
  assert.equal((await w.post("/talk", TALK, await free.sign("/talk", TALK))).status, 200);
  const third = await w.post("/talk", TALK, await free.sign("/talk", TALK));
  assert.equal(third.status, 429);
  assert.deepEqual(third.json, { error: "free_limit", message: messageFor("free_limit") });
  // Still refused two days on, in the same week (NOW is a Friday); open again next Monday.
  w.clock.now = NOW + 2 * DAY;
  assert.equal((await w.post("/talk", TALK, await free.sign("/talk", TALK))).status, 429);
  w.clock.now = NOW + 3 * DAY;
  assert.equal((await w.post("/talk", TALK, await free.sign("/talk", TALK))).status, 200);
  w.clock.now = NOW;

  const paying = await attestedPhone(t, w, w.ca);
  const proof = { "x-app-premium": store.transaction(PURCHASE) };
  for (let i = 0; i < 5; i += 1) {
    assert.equal((await w.post("/talk", TALK, { ...(await paying.sign("/talk", TALK)), ...proof })).status, 200);
  }
  const sixth = await w.post("/talk", TALK, { ...(await paying.sign("/talk", TALK)), ...proof });
  assert.equal(sixth.json.error, "device_limit");
});

test("enforce: a made-up or run-out proof is a free player; deep reviews then need Premium", async (t) => {
  const store = appStore(NOW);
  const w = world(t, { APP_CHECK: "enforce", PREMIUM_CHECK: "enforce" }, { storeRoot: store.root });
  const iphone = await attestedPhone(t, w, w.ca);
  const review = JSON.stringify(REVIEW_BODY);
  const send = async (proof) => w.post("/review", review, { ...(await iphone.sign("/review", review)), ...(proof ? { "x-app-premium": proof } : {}) });
  for (const proof of [null, "a.b.c", appStore(NOW).transaction(PURCHASE), store.transaction({ ...PURCHASE, expiresDate: NOW - 1 })]) {
    const answer = await send(proof);
    assert.equal(answer.status, 403);
    assert.deepEqual(answer.json, { error: "premium_required", message: messageFor("premium_required") });
  }
  assert.equal((await send(store.transaction(PURCHASE))).status, 200);
});

test("enforce on Android: Google Play is asked about the purchase token", async (t) => {
  const asked = [];
  const google = fakeGoogle(realPhoneVerdict);
  const fetch = async (url, init) => {
    if (String(url).includes("androidpublisher")) asked.push(String(url));
    return google(url, init);
  };
  const w = setup(t, { APP_CHECK: "enforce", PREMIUM_CHECK: "enforce", FREE_WEEKLY_TALK: "0", GOOGLE_SERVICE_ACCOUNT_JSON: googleAccount() }, { fetch });
  const pass = await androidPass(w);
  const headers = { "x-app-platform": "android", "x-app-install": INSTALL, "x-app-session": pass.json.session };
  assert.equal((await w.post("/talk", TALK, headers)).json.error, "premium_required");
  const token = "play-purchase-token-".padEnd(80, "x");
  assert.equal((await w.post("/talk", TALK, { ...headers, "x-app-premium": token })).status, 200);
  assert.equal((await w.post("/talk", TALK, { ...headers, "x-app-premium": token })).status, 200);
  assert.equal(asked.length, 1, "a proof that checked out is remembered for a while");
  assert.match(asked[0], /applications\/com\.chessgamekiller\.app\/purchases\/subscriptionsv2\/tokens\/play-purchase-token-/);
});

test("the logs hold codes, never a key, a pass, a proof or an address", async (t) => {
  const store = appStore(NOW);
  const w = world(t, {}, { storeRoot: store.root });
  const iphone = await attestedPhone(t, w, w.ca);
  const proof = store.transaction(PURCHASE);
  await w.post("/talk", TALK, { ...(await iphone.sign("/talk", TALK)), "x-app-premium": proof });
  const all = w.logs.join("\n");
  assert.match(all, /"app_check":"ok"/);
  assert.match(all, /"premium":"proven"/);
  for (const secret of [iphone.keyId, proof.slice(0, 40), "203.0.113.9"]) assert.equal(all.includes(secret), false);
});

