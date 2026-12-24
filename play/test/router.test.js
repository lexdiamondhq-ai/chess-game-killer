import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { test } from "node:test";
import { createGame, view } from "../src/game.js";
import { BUNDLE_ID, handleRequest } from "../src/router.js";

const ORIGIN = "https://play.example";
const TOKEN = "0123456789abcdef0123456789abcdef";

/** A GameState like the rooms send, for the page renderer. */
function sampleGame(code = "7KQ2XM") {
  const game = createGame({ code, name: "Alex", side: "white", clock: { initial: 600, increment: 0 }, tokenHash: "a".repeat(64), now: 1 });
  return view(game, 2);
}

/**
 * A stand-in for Cloudflare: GAMES hands out fake rooms that record each
 * call, and the limiters say yes unless told otherwise.
 */
function fakeEnv({ rooms = {}, limits = {}, vars = {} } = {}) {
  const calls = [];
  const limiter = (name) => ({
    async limit({ key }) {
      calls.push(["limit", name, key]);
      const rule = limits[name];
      if (rule === "throw") throw new Error("limiter down");
      return { success: rule !== false };
    },
  });
  const room = (code) => {
    const answer = (method, fallback) =>
      async (input) => {
        calls.push([method, code, input]);
        const handler = rooms[method];
        return handler ? handler(code, input) : fallback(code, input);
      };
    return {
      create: answer("create", (c, input) => ({ seat: input.side === "black" ? "black" : "white", game: sampleGame(c) })),
      read: answer("read", () => ({ status: 404, body: { error: "not_found", message: "No game" } })),
      join: answer("join", () => ({ status: 200, body: { seat: "black", token: TOKEN, game: {} } })),
      move: answer("move", () => ({ status: 200, body: { game: {} } })),
      action: answer("action", () => ({ status: 200, body: { game: {} } })),
      fetch: async (request) => {
        calls.push(["fetch", code, request.url]);
        return rooms.fetch ? rooms.fetch(code, request) : new Response("upgraded");
      },
    };
  };
  const env = {
    GAMES: { idFromName: (name) => ({ name }), get: (id) => room(id.name) },
    CREATE_LIMITER: limiter("create"),
    JOIN_LIMITER: limiter("join"),
    MOVE_LIMITER: limiter("move"),
    MIN_CLOCK_SECONDS: "60",
    ...vars,
  };
  return { env, calls, called: (method) => calls.filter((call) => call[0] === method) };
}

function request(method, path, { body, headers = {} } = {}) {
  return new Request(ORIGIN + path, {
    method,
    headers: { "cf-connecting-ip": "203.0.113.7", ...headers },
    body: body === undefined ? undefined : typeof body === "string" ? body : JSON.stringify(body),
  });
}

async function send(env, method, path, options) {
  const response = await handleRequest(request(method, path, options), env);
  const text = await response.text();
  let json = null;
  try {
    json = JSON.parse(text);
  } catch {
    // A page.
  }
  return { status: response.status, headers: response.headers, text, json };
}

const bearer = { authorization: `Bearer ${TOKEN}` };

// ---------------------------------------------------------------------------

test("the home page is HTML", async () => {
  const { env } = fakeEnv();
  const home = await send(env, "GET", "/");
  assert.equal(home.status, 200);
  assert.equal(home.headers.get("content-type"), "text/html; charset=utf-8");
  assert.equal(home.headers.get("x-frame-options"), "DENY");
  assert.equal((await send(env, "HEAD", "/")).status, 200);
  assert.equal((await send(env, "POST", "/")).status, 405);
});

test("an invite link shows the game, and the same page with a 404 when there's none", async () => {
  const { env, called } = fakeEnv({
    rooms: { read: (code) => (code === "7KQ2XM" ? { status: 200, body: { game: sampleGame(code) } } : { status: 404, body: { error: "not_found" } }) },
  });
  const found = await send(env, "GET", "/c/7kq2xm");
  assert.equal(found.status, 200);
  assert.equal(found.headers.get("content-type"), "text/html; charset=utf-8");
  assert.equal(found.headers.get("cache-control"), "no-store");
  assert.deepEqual(called("read").map((call) => call[1]), ["7KQ2XM"]);

  const missing = await send(env, "GET", "/c/ZZZZZZ");
  assert.equal(missing.status, 404);
  assert.equal(missing.headers.get("content-type"), "text/html; charset=utf-8");

  // Not a code at all: no game is asked, and the path never reaches the page as it came.
  const junk = await send(env, "GET", "/c/%3Cscript%3Ealert(1)%3C%2Fscript%3E");
  assert.equal(junk.status, 404);
  assert.ok(!junk.text.includes("<script>alert"));
  assert.equal(called("read").length, 2);
});

test("making a game returns its links and a token; the room gets only the token's hash", async () => {
  const { env, called } = fakeEnv();
  const made = await send(env, "POST", "/api/games", { body: { name: "  Alex\n", side: "black", clock: { initial: 180, increment: 2 } } });
  assert.equal(made.status, 201);
  const { code, url, appUrl, seat, token, game } = made.json;
  assert.match(code, /^[23456789ABCDEFGHJKMNPQRSTUVWXYZ]{6}$/);
  assert.equal(url, `${ORIGIN}/c/${code}`);
  assert.equal(appUrl, `chessgamekiller://c/${code}`);
  assert.equal(seat, "black");
  assert.match(token, /^[0-9a-f]{32}$/);
  assert.equal(game.code, code);
  const [[, roomCode, input]] = called("create");
  assert.equal(roomCode, code);
  assert.deepEqual(input, {
    code,
    name: "Alex",
    side: "black",
    clock: { initial: 180, increment: 2 },
    days: null,
    look: null,
    portrait: null,
    tokenHash: createHash("sha256").update(token).digest("hex"),
    playerHash: null,
  });
  assert.equal(made.headers.get("cache-control"), "no-store");
});

test("a code that already has a game is drawn again", async () => {
  let first = true;
  const { env, called } = fakeEnv({
    rooms: {
      create: (code) => {
        if (first) {
          first = false;
          return { inUse: true };
        }
        return { seat: "white", game: sampleGame(code) };
      },
    },
  });
  const made = await send(env, "POST", "/api/games", { body: {} });
  assert.equal(made.status, 201);
  const codes = called("create").map((call) => call[1]);
  assert.equal(codes.length, 2);
  assert.equal(made.json.code, codes[1]);
});

test("a request to make a game is checked first", async () => {
  const { env, called } = fakeEnv();
  for (const body of ["{oops", "[]", { side: "red" }, { name: 5 }, { clock: { initial: 30 } }, { clock: { initial: 600, increment: 90 } }]) {
    const answer = await send(env, "POST", "/api/games", { body });
    assert.equal(answer.status, 400, JSON.stringify(body));
    assert.equal(answer.json.error, "bad_request");
    assert.equal(typeof answer.json.message, "string");
  }
  assert.equal(called("create").length, 0);
  const wrong = await send(env, "GET", "/api/games");
  assert.equal(wrong.status, 405);
  assert.equal(wrong.headers.get("allow"), "POST");
  // Tests run with shorter clocks allowed.
  const short = fakeEnv({ vars: { MIN_CLOCK_SECONDS: "1" } });
  assert.equal((await send(short.env, "POST", "/api/games", { body: { clock: { initial: 1 } } })).status, 201);
});

test("too many requests from one address are turned away", async () => {
  const { env, called } = fakeEnv({ limits: { create: false, join: false, move: false } });
  const made = await send(env, "POST", "/api/games", { body: {} });
  assert.equal(made.status, 429);
  assert.equal(made.json.error, "rate_limited");
  assert.equal(made.headers.get("retry-after"), "60");
  assert.equal((await send(env, "POST", "/api/games/7KQ2XM/join", { body: {} })).status, 429);
  assert.equal((await send(env, "POST", "/api/games/7KQ2XM/move", { body: { uci: "e2e4", ply: 0 }, headers: bearer })).status, 429);
  assert.equal((await send(env, "POST", "/api/games/7KQ2XM/action", { body: { type: "resign" }, headers: bearer })).status, 429);
  assert.equal(called("create").length + called("join").length + called("move").length + called("action").length, 0);
  // Limits are per address.
  assert.ok(called("limit").every((call) => call[2] === "203.0.113.7"));
});

test("a phone's whole IPv6 block counts as one address", async () => {
  const { env, called } = fakeEnv();
  const from = async (address) => {
    await send(env, "POST", "/api/games", { body: {}, headers: { "cf-connecting-ip": address } });
    return called("limit").at(-1)[2];
  };
  assert.equal(await from("2001:db8:1:2::5"), "2001:db8:1:2::/64");
  assert.equal(await from("2001:0DB8:0001:0002:aaaa:bbbb:cccc:dddd"), "2001:db8:1:2::/64");
  assert.equal(await from("2001:db8:1:3::5"), "2001:db8:1:3::/64", "the neighbor's");
  assert.equal(await from("2001:db8::5"), "2001:db8:0:0::/64");
});

test("a rematch also counts as a new game", async () => {
  const { env, called } = fakeEnv({ limits: { create: false } });
  const asked = await send(env, "POST", "/api/games/7KQ2XM/action", { body: { type: "rematch" }, headers: bearer });
  assert.equal(asked.status, 429);
  assert.equal(called("action").length, 0);
  const resign = await send(env, "POST", "/api/games/7KQ2XM/action", { body: { type: "resign" }, headers: bearer });
  assert.equal(resign.status, 200);
});

test("a limiter that fails doesn't stop anyone playing", async () => {
  const { env } = fakeEnv({ limits: { create: "throw" } });
  assert.equal((await send(env, "POST", "/api/games", { body: {} })).status, 201);
});

test("game addresses are checked before any game is asked", async () => {
  const { env, called } = fakeEnv();
  assert.equal((await send(env, "GET", "/api/games/0OOOOO")).json.error, "not_found");
  assert.equal((await send(env, "GET", "/api/games/7KQ2X")).status, 404);
  assert.equal((await send(env, "GET", "/api/games/7KQ2XM/somewhere")).status, 404);
  for (const part of ["constructor", "__proto__", "tostring"]) {
    const answer = await send(env, "GET", `/api/games/7KQ2XM/${part}`);
    assert.equal(answer.status, 404, part);
    assert.equal(answer.json.error, "not_found", part);
  }
  assert.equal((await send(env, "POST", "/api/games/7KQ2XM")).status, 405);
  assert.equal((await send(env, "GET", "/api/games/7KQ2XM/move")).status, 405);
  assert.equal((await send(env, "GET", "/api/elsewhere")).json.error, "not_found");
  assert.equal(called("read").length, 0);
  await send(env, "GET", "/api/games/7kq2xm");
  assert.deepEqual(called("read").map((call) => call[1]), ["7KQ2XM"]);
});

test("moves and actions need a seat's token, from the header or the body", async () => {
  const { env, called } = fakeEnv();
  const none = await send(env, "POST", "/api/games/7KQ2XM/move", { body: { uci: "e2e4", ply: 0 } });
  assert.equal(none.status, 401);
  assert.equal(none.json.error, "unauthorized");
  assert.equal((await send(env, "POST", "/api/games/7KQ2XM/move", { body: { uci: "e2e4", ply: 0 }, headers: { authorization: "Bearer nope" } })).status, 401);
  assert.equal((await send(env, "POST", "/api/games/7KQ2XM/action", { body: { type: "away", token: "short" } })).status, 401);
  assert.equal(called("move").length + called("action").length, 0);

  assert.equal((await send(env, "POST", "/api/games/7KQ2XM/move", { body: { uci: "e2e4", ply: 0 }, headers: bearer })).status, 200);
  assert.deepEqual(called("move")[0][2], { token: TOKEN, uci: "e2e4", ply: 0 });

  // navigator.sendBeacon: text/plain, token in the body.
  const beacon = await send(env, "POST", "/api/games/7KQ2XM/action", {
    body: JSON.stringify({ type: "away", token: TOKEN.toUpperCase() }),
    headers: { "content-type": "text/plain;charset=UTF-8" },
  });
  assert.equal(beacon.status, 200);
  assert.deepEqual(called("action")[0][2], { token: TOKEN, type: "away" });
});

test("only the listed actions reach a game", async () => {
  const { env, called } = fakeEnv();
  for (const type of ["explode", "", 3, undefined]) {
    const answer = await send(env, "POST", "/api/games/7KQ2XM/action", { body: { type }, headers: bearer });
    assert.equal(answer.status, 400, String(type));
  }
  assert.equal(called("action").length, 0);
});

test("joining, with or without a token", async () => {
  const { env, called } = fakeEnv();
  assert.equal((await send(env, "POST", "/api/games/7KQ2XM/join")).status, 200);
  assert.deepEqual(called("join")[0][2], { token: null, name: null, playerHash: null });
  await send(env, "POST", "/api/games/7KQ2XM/join", { body: { name: "Sam", player: TOKEN }, headers: bearer });
  // The player key is kept only as its hash, for phone alerts.
  assert.deepEqual(called("join")[1][2], { token: TOKEN, name: "Sam", playerHash: createHash("sha256").update(TOKEN).digest("hex") });
  assert.equal((await send(env, "POST", "/api/games/7KQ2XM/join", { body: {}, headers: { authorization: "Basic x" } })).status, 401);
  assert.equal((await send(env, "POST", "/api/games/7KQ2XM/join", { body: { name: ["Sam"] } })).status, 400);
  assert.equal(called("join").length, 2);
  // A Vault portrait goes along by name; anything else becomes null (no portrait).
  await send(env, "POST", "/api/games/7KQ2XM/join", { body: { name: "Sam", portrait: "wolf" } });
  assert.equal(called("join")[2][2].portrait, "wolf");
  await send(env, "POST", "/api/games/7KQ2XM/join", { body: { name: "Sam", portrait: "https://x.example/me.jpg" } });
  assert.equal(called("join")[3][2].portrait, null);
});

test("the live address takes only WebSockets", async () => {
  const { env, called } = fakeEnv();
  assert.equal((await send(env, "GET", "/api/games/7KQ2XM/live")).status, 426);
  const upgrade = { upgrade: "websocket" };
  assert.equal((await send(env, "GET", "/api/games/7KQ2XM/live?token=nope", { headers: upgrade })).status, 401);
  assert.equal((await send(env, "GET", `/api/games/7kq2xm/live?token=${TOKEN}`, { headers: upgrade })).text, "upgraded");
  assert.equal((await send(env, "GET", "/api/games/7KQ2XM/live", { headers: upgrade })).text, "upgraded");
  assert.deepEqual(called("fetch").map((call) => call[1]), ["7KQ2XM", "7KQ2XM"]);
});

test("the app-site file for universal links needs a team ID", async () => {
  const off = fakeEnv();
  assert.equal((await send(off.env, "GET", "/.well-known/apple-app-site-association")).status, 404);
  const on = fakeEnv({ vars: { APPLE_TEAM_ID: "abcde12345" } });
  const file = await send(on.env, "GET", "/.well-known/apple-app-site-association");
  assert.equal(file.status, 200);
  assert.equal(file.headers.get("content-type"), "application/json; charset=utf-8");
  assert.deepEqual(file.json.applinks.details[0].appIDs, ["ABCDE12345.com.chessgamekiller.app"]);
  assert.deepEqual(file.json.applinks.details[0].components[0]["/"], "/c/*");
});

test("the app-site file is the one iOS reads: served to anyone, as JSON, for invite links only", async () => {
  const { env } = fakeEnv({ vars: { APPLE_TEAM_ID: " abcde12345 " } });
  // Apple's servers fetch it with no headers of ours, and without following a redirect.
  const file = await send(env, "GET", "/.well-known/apple-app-site-association");
  assert.equal(file.status, 200);
  assert.match(file.headers.get("content-type"), /^application\/json/);
  assert.deepEqual(file.json, {
    applinks: {
      details: [{ appIDs: ["ABCDE12345.com.chessgamekiller.app"], components: [{ "/": "/c/*", comment: "Challenge links" }] }],
    },
  });
  // The app ID is the team, a dot, and the bundle ID the app is built with (project.yml).
  assert.equal(BUNDLE_ID, "com.chessgamekiller.app");
});

test("the app-site file falls back to the phone alerts' team ID, the same team", async () => {
  // The deploy hands the worker APNS_TEAM_ID (a secret) for alerts: links then open the app with nothing more to set.
  const alerts = fakeEnv({ vars: { APNS_TEAM_ID: "team123456" } });
  const file = await send(alerts.env, "GET", "/.well-known/apple-app-site-association");
  assert.equal(file.status, 200);
  assert.deepEqual(file.json.applinks.details[0].appIDs, ["TEAM123456.com.chessgamekiller.app"]);
  // APPLE_TEAM_ID wins when both are set; one that isn't a team ID is passed over.
  const both = fakeEnv({ vars: { APPLE_TEAM_ID: "ABCDE12345", APNS_TEAM_ID: "TEAM123456" } });
  assert.deepEqual((await send(both.env, "GET", "/.well-known/apple-app-site-association")).json.applinks.details[0].appIDs,
    ["ABCDE12345.com.chessgamekiller.app"]);
  const blank = fakeEnv({ vars: { APPLE_TEAM_ID: "", APNS_TEAM_ID: "TEAM123456" } });
  assert.equal((await send(blank.env, "GET", "/.well-known/apple-app-site-association")).status, 200);
  for (const bad of ["short", "ABCDE1234!", "ABCDE123456"]) {
    const env = fakeEnv({ vars: { APPLE_TEAM_ID: bad } }).env;
    assert.equal((await send(env, "GET", "/.well-known/apple-app-site-association")).status, 404, bad);
  }
});

test("anything else is a plain 404", async () => {
  const { env } = fakeEnv();
  const answer = await send(env, "GET", "/nothing/here");
  assert.equal(answer.status, 404);
  assert.match(answer.headers.get("content-type"), /^text\/plain/);
});

test("a failure inside a game is a 500 that gives nothing away", async () => {
  const { env } = fakeEnv({
    rooms: {
      read: () => {
        throw new Error("storage on fire");
      },
      fetch: () => {
        throw new Error("socket trouble");
      },
    },
  });
  const original = console.error;
  const logged = [];
  console.error = (...args) => logged.push(args.join(" "));
  try {
    const api = await send(env, "GET", "/api/games/7KQ2XM");
    assert.equal(api.status, 500);
    assert.equal(api.json.error, "server_error");
    assert.ok(!api.text.includes("storage on fire"));
    const page = await send(env, "GET", "/c/7KQ2XM");
    assert.equal(page.status, 500);
    // The live address's token is in the query, which is never logged.
    const live = await send(env, "GET", `/api/games/7KQ2XM/live?token=${TOKEN}`, { headers: { upgrade: "websocket" } });
    assert.equal(live.status, 500);
  } finally {
    console.error = original;
  }
  assert.equal(logged.length, 3);
  assert.ok(logged.every((line) => !line.includes(TOKEN)));
});

test("an Android phone hands over its Firebase token for alerts", async () => {
  const { env } = fakeEnv();
  const seen = [];
  env.DIRECTORY = {
    idFromName: (name) => ({ name }),
    get: () => ({ phone: async (input) => { seen.push(input); return { status: 200, body: { phone: true } }; } }),
  };
  const player = "c".repeat(32);
  const fcm = "dK3x:APA91b" + "Z".repeat(120);
  const ok = await send(env, "POST", "/api/friends/phone", { body: { player, phone: fcm, platform: "android" } });
  assert.equal(ok.status, 200);
  assert.equal(seen[0].platform, "android");
  assert.equal(seen[0].token, fcm);
  const bad = await send(env, "POST", "/api/friends/phone", { body: { player, phone: "nope", platform: "android" } });
  assert.equal(bad.status, 400);
  // An iPhone's token is still checked as Apple's.
  const apple = await send(env, "POST", "/api/friends/phone", { body: { player, phone: fcm } });
  assert.equal(apple.status, 400);
});

test("delete my account clears the directory and the lobby", async () => {
  const { env } = fakeEnv();
  const seen = [];
  env.DIRECTORY = {
    idFromName: (name) => ({ name }),
    get: () => ({ forget: async (input) => { seen.push(["directory", input]); return { status: 200, body: { deleted: true } }; } }),
  };
  env.LOBBY = {
    idFromName: (name) => ({ name }),
    get: () => ({ forget: async (input) => { seen.push(["lobby", input]); return { status: 200, body: { deleted: true } }; } }),
  };
  const player = "c".repeat(32);
  const ok = await send(env, "POST", "/api/friends/forget", { body: { player } });
  assert.equal(ok.status, 200);
  assert.deepEqual(ok.json, { deleted: true });
  assert.deepEqual(seen.map((call) => call[0]), ["directory", "lobby"]);
  // Only the hash of the key reaches storage, the same one for both.
  assert.match(seen[0][1].playerHash, /^[0-9a-f]{64}$/);
  assert.equal(seen[0][1].playerHash, seen[1][1].playerHash);
  // No key, no delete.
  const bad = await send(env, "POST", "/api/friends/forget", { body: { player: "nope" } });
  assert.equal(bad.status, 400);
  assert.equal(seen.length, 2);
  assert.equal((await send(env, "GET", "/api/friends/forget")).status, 405);
});

test("block, unblock and a chat report are game actions", async () => {
  const { env, called } = fakeEnv();
  for (const type of ["block", "unblock", "report_chat"]) {
    const response = await send(env, "POST", "/api/games/7KQ2XM/action", { body: { type }, headers: bearer });
    assert.equal(response.status, 200, type);
  }
  assert.deepEqual(called("action").map((call) => call[2].type), ["block", "unblock", "report_chat"]);
});

test("the owner's report list needs the owner's key", async () => {
  const key = "k".repeat(32);
  const reports = [{ id: "abc", code: "7KQ2XM", reason: "chat" }];
  const directory = {
    idFromName: (name) => ({ name }),
    get: () => ({ reports: async () => ({ status: 200, body: { reports } }) }),
  };
  // With no key set, the address doesn't exist.
  const off = fakeEnv();
  off.env.DIRECTORY = directory;
  assert.equal((await send(off.env, "GET", "/api/admin/reports", { headers: { authorization: `Bearer ${key}` } })).status, 404);
  // A short key is as good as none.
  const weak = fakeEnv({ vars: { ADMIN_KEY: "short" } });
  weak.env.DIRECTORY = directory;
  assert.equal((await send(weak.env, "GET", "/api/admin/reports", { headers: { authorization: "Bearer short" } })).status, 404);
  const on = fakeEnv({ vars: { ADMIN_KEY: key } });
  on.env.DIRECTORY = directory;
  assert.equal((await send(on.env, "GET", "/api/admin/reports")).status, 401);
  assert.equal((await send(on.env, "GET", "/api/admin/reports", { headers: { authorization: "Bearer wrong" } })).status, 401);
  const ok = await send(on.env, "GET", "/api/admin/reports", { headers: { authorization: `Bearer ${key}` } });
  assert.equal(ok.status, 200);
  assert.deepEqual(ok.json, { reports });
  assert.equal((await send(on.env, "POST", "/api/admin/reports", { headers: { authorization: `Bearer ${key}` } })).status, 405);
});

test("only the owner's key stops a player or picks whose phone rings", async () => {
  const key = "k".repeat(32);
  const owner = { authorization: `Bearer ${key}` };
  const asked = [];
  const directory = {
    idFromName: (name) => ({ name }),
    get: () => ({
      stop: async (input) => { asked.push(["stop", input]); return { status: 200, body: { stopped: input.on } }; },
      setOwner: async (input) => { asked.push(["owner", input]); return { status: 200, body: { owner: null } }; },
    }),
  };
  const report = "0123456789ab";
  const off = fakeEnv();
  off.env.DIRECTORY = directory;
  const { env } = fakeEnv({ vars: { ADMIN_KEY: key, DIRECTORY: directory } });
  for (const [path, body] of [["/api/admin/stop", { report }], ["/api/admin/owner", { username: "alex" }]]) {
    assert.equal((await send(off.env, "POST", path, { body, headers: owner })).status, 404, "with no key set, the address doesn't exist");
    assert.equal((await send(env, "POST", path, { body })).status, 401);
    assert.equal((await send(env, "POST", path, { body, headers: { authorization: "Bearer wrong" } })).status, 401);
    assert.equal((await send(env, "GET", path, { headers: owner })).status, 405);
  }
  assert.deepEqual(asked, []);

  assert.deepEqual((await send(env, "POST", "/api/admin/stop", { body: { report }, headers: owner })).json, { stopped: true });
  assert.deepEqual((await send(env, "POST", "/api/admin/stop", { body: { report, on: false }, headers: owner })).json, { stopped: false });
  assert.equal((await send(env, "POST", "/api/admin/owner", { body: { username: " @Alex_K " }, headers: owner })).status, 200);
  assert.equal((await send(env, "POST", "/api/admin/owner", { body: { username: null }, headers: owner })).status, 200);
  assert.deepEqual(asked, [
    ["stop", { report, on: true }], ["stop", { report, on: false }],
    ["owner", { username: "alex_k" }], ["owner", { username: null }],
  ]);
  for (const body of [{}, { report: "nope" }, { report: 7 }]) {
    assert.equal((await send(env, "POST", "/api/admin/stop", { body, headers: owner })).status, 400);
  }
  for (const body of [{}, { username: "a" }, { username: 7 }]) {
    assert.equal((await send(env, "POST", "/api/admin/owner", { body, headers: owner })).status, 400);
  }
  assert.equal(asked.length, 4);
});

test("a stopped player can't make a game, take a seat, wait in the lobby or take someone there", async () => {
  const player = "c".repeat(32);
  const stopped = createHash("sha256").update(player).digest("hex");
  const message = "Online play is closed for you after reports from other players.";
  const directory = {
    idFromName: (name) => ({ name }),
    get: () => ({
      refusal: async ({ playerHash }) => (playerHash === stopped ? { status: 403, body: { error: "stopped", message } } : null),
    }),
  };
  const lobbyCalls = [];
  const lobby = {
    idFromName: (name) => ({ name }),
    get: () => ({
      seek: async () => { lobbyCalls.push("seek"); return { status: 200, body: {} }; },
      take: async () => { lobbyCalls.push("take"); return { status: 200, body: {} }; },
    }),
  };
  const { env, called } = fakeEnv({ vars: { DIRECTORY: directory, LOBBY: lobby } });
  const clock = { initial: 600, increment: 0 };
  const tries = (key) => [
    ["/api/games", { name: "Eli", side: "white", clock, player: key }],
    ["/api/games/7KQ2XM/join", { name: "Eli", player: key }],
    ["/api/lobby/seeks", { name: "Eli", clock, player: key }],
    ["/api/lobby/seeks/0123456789ab/play", { name: "Eli", player: key }],
  ];
  for (const [path, body] of tries(player)) {
    const answer = await send(env, "POST", path, { body });
    assert.deepEqual([path, answer.status, answer.json], [path, 403, { error: "stopped", message }]);
  }
  assert.equal(called("create").length + called("join").length + lobbyCalls.length, 0, "nothing was asked of a game or the lobby");
  // The seat they already hold still opens, so a game under way can be played out.
  assert.equal((await send(env, "POST", "/api/games/7KQ2XM/join", { body: { name: "Eli", player }, headers: bearer })).status, 200);
  // Everyone else plays, and a Directory that can't answer stops nobody.
  for (const [path, body] of tries("d".repeat(32))) assert.ok((await send(env, "POST", path, { body })).status < 300, path);
  env.DIRECTORY = { idFromName: (name) => ({ name }), get: () => ({ refusal: async () => { throw new Error("down"); } }) };
  const original = console.error;
  console.error = () => {};
  try {
    assert.equal((await send(env, "POST", "/api/games", { body: { name: "Eli", side: "white", clock, player } })).status, 201);
  } finally {
    console.error = original;
  }
});

// ---------------------------------------------------------------------------
// Chat for the two players only, versions, and the limit on reads

test("reading a game passes on a seat's token, and never refuses a reader without one", async () => {
  const { env, called } = fakeEnv({ rooms: { read: () => ({ status: 200, body: { game: {} } }) } });
  assert.equal((await send(env, "GET", "/api/games/7KQ2XM", { headers: bearer })).status, 200);
  assert.equal((await send(env, "GET", "/api/games/7KQ2XM")).status, 200);
  // A token that isn't one reads as a watcher does: the game, without its chat.
  assert.equal((await send(env, "GET", "/api/games/7KQ2XM", { headers: { authorization: "Bearer nonsense" } })).status, 200);
  assert.deepEqual(called("read").map((call) => call[2]), [{ token: TOKEN }, { token: null }, { token: null }]);
});

test("an app older than MIN_VERSION is asked to update; the browser board never is", async () => {
  const { env, called } = fakeEnv({ vars: { MIN_VERSION: "1.2" }, rooms: { read: () => ({ status: 200, body: { game: {} } }) } });
  const app = (version, platform = "ios") => ({ "x-app-platform": platform, "x-app-version": version });
  const old = await send(env, "GET", "/api/games/7KQ2XM", { headers: app("1.1.9") });
  assert.equal(old.status, 426);
  assert.equal(old.json.error, "update_required");
  assert.match(old.json.message, /update/i);
  assert.equal((await send(env, "POST", "/api/games", { body: { name: "Alex" }, headers: app("1.0", "android") })).status, 426);
  // An app that names its platform but no version is older than any minimum.
  assert.equal((await send(env, "GET", "/api/lobby", { headers: { "x-app-platform": "android" } })).status, 426);
  assert.equal(called("read").length, 0);
  assert.equal((await send(env, "GET", "/api/games/7KQ2XM", { headers: app("1.2") })).status, 200);
  assert.equal((await send(env, "GET", "/api/games/7KQ2XM", { headers: app("1.10.0") })).status, 200);
  assert.equal((await send(env, "GET", "/api/games/7KQ2XM")).status, 200);
  assert.equal((await send(env, "GET", "/")).status, 200);
});

test("each platform can have its own minimum, and none lets everyone in", async () => {
  const rooms = { read: () => ({ status: 200, body: { game: {} } }) };
  const android = fakeEnv({ vars: { MIN_VERSION_ANDROID: "2.0" }, rooms });
  assert.equal((await send(android.env, "GET", "/api/games/7KQ2XM", { headers: { "x-app-platform": "android", "x-app-version": "1.9" } })).status, 426);
  assert.equal((await send(android.env, "GET", "/api/games/7KQ2XM", { headers: { "x-app-platform": "ios", "x-app-version": "1.0" } })).status, 200);
  const open = fakeEnv({ rooms });
  assert.equal((await send(open.env, "GET", "/api/games/7KQ2XM", { headers: { "x-app-platform": "ios", "x-app-version": "0.0.1" } })).status, 200);
});

test("reads have their own limit per address, with a line to show", async () => {
  const { env, called } = fakeEnv({ rooms: { read: () => ({ status: 200, body: { game: {} } }) } });
  env.READ_LIMITER = { limit: async () => ({ success: false }) };
  env.LOBBY = { idFromName: () => ({}), get: () => ({}) };
  for (const [method, path, body] of [["GET", "/api/games/7KQ2XM"], ["GET", "/api/lobby"], ["POST", "/api/lobby/me", { player: TOKEN }]]) {
    const answer = await send(env, method, path, { body });
    assert.equal(answer.status, 429, path);
    assert.equal(answer.json.error, "rate_limited");
    assert.match(answer.json.message, /Wait a moment/);
    assert.equal(answer.headers.get("retry-after"), "60");
  }
  assert.equal(called("read").length, 0);
});
