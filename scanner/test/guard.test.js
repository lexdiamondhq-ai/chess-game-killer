// The scanner behind the guard (src/guard.js): versions, the app check and the
// caps. The proofs themselves (Apple's chains, Google's answers) are tested in
// coach/test, which holds the same two files.

import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { afterEach, test } from "node:test";
import { authority, phone } from "../../coach/test/mint.js";
import { b64encode } from "../src/appcheck.js";
import { assertionData, messageFor } from "../src/guard.js";
import * as entry from "../src/index.js";
import { Device, ScanBudget, createHandler } from "../src/index.js";

const NOW = Date.UTC(2026, 11, 18, 12);
const ROWS = ["r.bqkbnr", "pppp.ppp", "..n.....", "....p...", "....P...", ".....N..", "PPPP.PPP", "RNBQKB.R"];
const PHOTO = new Uint8Array([0xff, 0xd8, 1, 2, 3]);

const realFetch = globalThis.fetch;
afterEach(() => {
  globalThis.fetch = realFetch;
});

function memoryStorage() {
  const saved = new Map();
  return { get: async (key) => saved.get(key), put: async (key, value) => void saved.set(key, structuredClone(value)) };
}

function namespace(Class) {
  const objects = new Map();
  return {
    idFromName: (name) => ({ name }),
    get: ({ name }) => {
      if (!objects.has(name)) objects.set(name, new Class({ storage: memoryStorage() }));
      return { fetch: (url, init) => objects.get(name).fetch(new Request(url, init)) };
    },
  };
}

/** The scanner with Claude faked (counting how often it is asked) and the guard's bindings. */
function setup(t, vars = {}, deps = {}) {
  t.mock.method(console, "log", () => {});
  const world = { scans: 0, clock: NOW };
  globalThis.fetch = async () => {
    world.scans += 1;
    const answer = { found: true, rows: ROWS.map((row) => [...row]), white_side: "bottom", side_to_move: "unknown", confidence: "high" };
    return Response.json({ content: [{ type: "text", text: JSON.stringify(answer) }], stop_reason: "end_turn" });
  };
  const handler = createHandler({ now: () => world.clock, ...deps });
  const env = {
    ANTHROPIC_API_KEY: "test-key",
    MODEL: "claude-test",
    APPLE_TEAM_ID: "TEAM123456",
    BUDGET: namespace(ScanBudget),
    DEVICES: namespace(Device),
    ...vars,
  };
  world.send = async (path, body, headers = {}) => {
    const response = await handler.fetch(
      new Request(`https://scanner.example${path}`, {
        method: "POST",
        headers: { "content-type": path === "/read" ? "image/jpeg" : "application/json", "cf-connecting-ip": "203.0.113.9", ...headers },
        body: body instanceof Uint8Array ? body : JSON.stringify(body),
      }),
      env,
    );
    return { status: response.status, json: await response.json(), headers: response.headers };
  };
  world.scan = (headers) => world.send("/read", PHOTO, headers);
  return world;
}

test("the guard's two files are the same in the coach and the scanner", () => {
  for (const file of ["appcheck.js", "guard.js"]) {
    const here = readFileSync(new URL(`../src/${file}`, import.meta.url), "utf8");
    const there = readFileSync(new URL(`../../coach/src/${file}`, import.meta.url), "utf8");
    assert.equal(here, there, `scanner/src/${file} and coach/src/${file} differ: change both`);
  }
});

test("the worker file exports only handlers, functions and classes, as the Workers runtime requires", () => {
  for (const [name, value] of Object.entries(entry)) {
    assert.ok(typeof value === "function" || name === "default" || name === "SCHEMA", `${name} is a ${typeof value}`);
  }
});

test("an app older than MIN_VERSION is asked to update, and no scan is spent", async (t) => {
  const w = setup(t, { MIN_VERSION: "1.2" });
  const old = await w.scan({ "x-app-version": "1.1", "x-app-platform": "android" });
  assert.equal(old.status, 426);
  assert.deepEqual(old.json, { error: "update_required", message: messageFor("update_required"), min: "1.2" });
  assert.equal((await w.scan()).status, 426);
  assert.equal(w.scans, 0);
  const current = await w.scan({ "x-app-version": "1.2.0", "x-app-platform": "android" });
  assert.equal(current.status, 200);
  assert.equal(current.json.found, true);
});

test("log (the default): today's app still scans; enforce: it is refused before Claude is asked", async (t) => {
  const open = setup(t);
  const answer = await open.scan();
  assert.equal(answer.status, 200);
  assert.equal(answer.headers.get("x-app-check"), "none");

  const strict = setup(t, { APP_CHECK: "enforce" });
  const refused = await strict.scan();
  assert.equal(refused.status, 401);
  assert.deepEqual(refused.json, { error: "app_check_failed", message: messageFor("app_check_failed"), check: "none" });
  assert.equal(strict.scans, 0);
});

test("enforce: an attested iPhone scans, and its signature covers this very photo", async (t) => {
  const ca = authority(NOW);
  const w = setup(t, { APP_CHECK: "enforce" }, { attestRoot: ca.root });
  const device = phone(ca);
  const { json: asked } = await w.send("/app/challenge", {});
  const { keyId, attestation } = device.attest(asked.challenge);
  assert.equal((await w.send("/app/attest", { platform: "ios", keyId, challenge: asked.challenge, attestation: b64encode(attestation) })).status, 200);
  const signed = async (photo) => ({ "x-app-key": keyId, "x-app-assertion": b64encode(device.assert(await assertionData("/read", photo))) });

  const answer = await w.scan(await signed(PHOTO));
  assert.equal(answer.status, 200);
  assert.equal(answer.headers.get("x-app-check"), "ok");
  // Signed for another photo.
  assert.equal((await w.scan(await signed(new Uint8Array([9, 9, 9])))).status, 401);
  assert.equal(w.scans, 1);
});

test("enforce: test builds and CI scan with the debug token", async (t) => {
  const w = setup(t, { APP_CHECK: "enforce", APP_CHECK_DEBUG_TOKEN: "debug-token-for-ci-only-1234" });
  assert.equal((await w.scan({ "x-app-debug": "debug-token-for-ci-only-1234" })).status, 200);
  assert.equal((await w.scan({ "x-app-debug": "debug-token-for-ci-only-9999" })).status, 401);
});

test("one address can't use up everyone's scans, and a refused scan costs nobody anything", async (t) => {
  const w = setup(t, { IP_DAILY_SCAN: "2", DAILY_LIMIT: "300" });
  assert.equal((await w.scan()).status, 200);
  assert.equal((await w.scan()).status, 200);
  const third = await w.scan();
  assert.equal(third.status, 429);
  assert.deepEqual(third.json, { error: "network_limit", message: messageFor("network_limit") });
  assert.equal((await w.scan({ "cf-connecting-ip": "198.51.100.7" })).status, 200);
  assert.equal(w.scans, 3);

  // The shared day is spent: the address's own count is handed back each time.
  const spent = setup(t, { IP_DAILY_SCAN: "2", DAILY_LIMIT: "1" });
  assert.equal((await spent.scan()).status, 200);
  for (let i = 0; i < 3; i += 1) assert.equal((await spent.scan()).json.error, "daily_limit");
});

test("enforce Premium: an unproven caller gets the free week", async (t) => {
  const w = setup(t, { PREMIUM_CHECK: "enforce", FREE_WEEKLY_SCAN: "1" });
  assert.equal((await w.scan()).status, 200);
  const second = await w.scan();
  assert.equal(second.status, 429);
  assert.deepEqual(second.json, { error: "free_limit", message: messageFor("free_limit") });
});
