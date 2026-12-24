// The front door of the game server. Every request that isn't for a static
// file in ./public lands here (see wrangler.toml). This file checks the
// request (address, method, game code, body, token, rate limits) and hands
// game requests to the game's own room, the GameRoom Durable Object for its
// code. It also serves the two HTML pages and the Apple app-site file.
//
// Everything is same-origin: the browser board is served from this same
// address, so no CORS headers are needed, and the app talks to it directly.

import { parseCreateInput, cleanPortrait, ACTIONS } from "./game.js";
import { parseSeekInput } from "./lobby.js";
import { parseQuery, parseUsername } from "./friends.js";
import { isDailyDay, parseDailyReport } from "./daily.js";
import { parseFcmToken, parsePhoneToken } from "./push.js";
import { renderHomePage, renderInvitePage } from "./pages.js";
import {
  errorResponse,
  hashToken,
  isToken,
  jsonResponse,
  newCode,
  newToken,
  normalizeCode,
  outdatedApp,
  readConfig,
  readJson,
  tokenFrom,
} from "./util.js";

/** The app's own link for a game. */
export const APP_LINK = "chessgamekiller://c/";
/** The app's bundle ID (project.yml), for universal links. */
export const BUNDLE_ID = "com.chessgamekiller.app";

const GAME_PATH = /^\/api\/games\/([^/]+)(?:\/([a-z_]+))?\/?$/;
const INVITE_PATH = /^\/c\/([^/]+)\/?$/;
/** Today's Move: /api/daily/{yyyy-mm-dd}. */
const DAILY_PATH = /^\/api\/daily\/([^/]+)\/?$/;
/** The addresses under /api/games/{code} and the method each takes. */
const METHOD_FOR = new Map([
  ["", "GET"],
  ["join", "POST"],
  ["move", "POST"],
  ["action", "POST"],
  ["live", "GET"],
]);

export async function handleRequest(request, env) {
  const url = new URL(request.url);
  try {
    return await route(request, env, url);
  } catch (error) {
    // Only the path and the error's message: never the query (it can hold a token) or the body.
    console.error(`${request.method} ${url.pathname} failed:`, error && error.message);
    if (url.pathname.startsWith("/api/")) {
      return errorResponse("server_error", "Something went wrong on our side. Please try again.");
    }
    return textResponse("Something went wrong. Please try again.", 500);
  }
}

async function route(request, env, url) {
  const path = url.pathname;
  const method = request.method;
  const reading = method === "GET" || method === "HEAD";

  // An app too old for this server is asked to update, with a line it shows (PROTOCOL.md, "Versions").
  if (path.startsWith("/api/") && outdatedApp(request, env)) {
    return errorResponse("update_required", "Please update Beauty of Chess to the newest version to keep playing online.");
  }

  if (path === "/api/games" || path === "/api/games/") {
    return method === "POST" ? createGame(request, env, url) : wrongMethod("POST");
  }
  if (path === "/api/lobby" || path.startsWith("/api/lobby/")) return lobbyRequest(request, env, url, path);
  if (path.startsWith("/api/friends/")) return friendsRequest(request, env, path);
  if (path === "/api/admin/reports" || path === "/api/admin/reports/") return reportsRequest(request, env, url);
  if (path === "/api/admin/stop" || path === "/api/admin/stop/") return stopRequest(request, env);
  if (path === "/api/admin/owner" || path === "/api/admin/owner/") return ownerRequest(request, env);
  const daily = DAILY_PATH.exec(path);
  if (daily) return dailyRequest(request, env, daily[1]);
  const game = GAME_PATH.exec(path);
  if (game) return gameRequest(request, env, url, game[1], game[2] ?? "");
  if (path.startsWith("/api/") || path === "/api") {
    return errorResponse("not_found", "There's nothing at this address.");
  }

  if (path === "/") {
    if (!reading) return textResponse("Not allowed", 405, { allow: "GET, HEAD" });
    return htmlResponse(renderHomePage({ origin: url.origin }), 200, "public, max-age=300");
  }
  const invite = INVITE_PATH.exec(path);
  if (invite) {
    if (!reading) return textResponse("Not allowed", 405, { allow: "GET, HEAD" });
    return invitePage(env, url, invite[1]);
  }
  if (path === "/.well-known/apple-app-site-association") {
    return appSiteAssociation(env);
  }
  // Anything else under a path that reaches the worker first may still be a file.
  if (path.startsWith("/.well-known/") && env.ASSETS) return env.ASSETS.fetch(request);
  return textResponse("Not found", 404);
}

// ---------------------------------------------------------------------------
// API

function roomFor(env, code) {
  return env.GAMES.get(env.GAMES.idFromName(code));
}

/** Turns a room's { status, body } into a response. */
function fromRoom(answer) {
  return jsonResponse(answer.body, answer.status);
}

function wrongMethod(allowed) {
  return jsonResponse(
    { error: "bad_request", message: `Use ${allowed} for this address.` },
    405,
    { allow: allowed === "GET" ? "GET, HEAD" : allowed },
  );
}

function badRequest(message) {
  return errorResponse("bad_request", message);
}

function unauthorized() {
  return errorResponse("unauthorized", "Send your seat's token as \"Authorization: Bearer {token}\".");
}

/** The caller's address for a limit: IPv6 by its /64, since one phone or script has the whole of it (as in coach/src/guard.js). */
function addressKey(request) {
  const address = request.headers.get("cf-connecting-ip") || "unknown";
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

/** True when this address has used up its allowance on this limiter. */
async function overLimit(limiter, request) {
  if (!limiter) return false;
  const key = addressKey(request);
  try {
    const { success } = await limiter.limit({ key });
    return !success;
  } catch (error) {
    // A limiter hiccup shouldn't stop people playing.
    console.error("rate limiter failed:", error && error.message);
    return false;
  }
}

function rateLimited() {
  return errorResponse("rate_limited", "That's a lot of requests. Wait a moment and try again.", undefined, {
    "retry-after": "60",
  });
}

/**
 * The hash of the app's player key, when a create or join sends one ("player"):
 * the game keeps it so it can send that seat phone alerts. Optional; a
 * browser player sends none.
 */
async function alertHash(body) {
  return isToken(body.player) ? hashToken(body.player) : null;
}

/** The answer for a player the owner stopped from playing online; null for everyone else, and when the Directory can't be asked. */
async function stopped(env, playerHash) {
  if (!playerHash || !env.DIRECTORY) return null;
  try {
    const refusal = await directory(env).refusal({ playerHash });
    return refusal ? fromRoom(refusal) : null;
  } catch (error) {
    console.error("directory refusal failed:", error && error.message);
    return null;
  }
}

/** POST /api/games: a new game with its creator seated. */
async function createGame(request, env, url) {
  if (await overLimit(env.CREATE_LIMITER, request)) return rateLimited();
  const body = await readJson(request);
  if (!body.ok) return badRequest(body.message);
  const input = parseCreateInput(body.value, readConfig(env));
  if (!input.ok) return badRequest(input.message);

  const token = newToken();
  const tokenHash = await hashToken(token);
  const playerHash = await alertHash(body.value);
  const refusal = await stopped(env, playerHash);
  if (refusal) return refusal;
  // A code that already has a game is drawn again. With 887 million codes
  // this almost never happens, but it must never mix two games.
  for (let attempt = 0; attempt < 5; attempt += 1) {
    const code = newCode();
    const made = await roomFor(env, code).create({ code, ...input.value, tokenHash, playerHash });
    if (made.inUse) continue;
    return jsonResponse(
      { code, url: `${url.origin}/c/${code}`, appUrl: `${APP_LINK}${code}`, seat: made.seat, token, game: made.game },
      201,
    );
  }
  throw new Error("no free game code after 5 tries");
}

/** Everything under /api/games/{code}. */
async function gameRequest(request, env, url, rawCode, part) {
  const allowed = METHOD_FOR.get(part);
  if (!allowed) return errorResponse("not_found", "There's nothing at this address.");
  const method = request.method;
  if (method !== allowed && !(allowed === "GET" && method === "HEAD")) return wrongMethod(allowed);
  const code = normalizeCode(rawCode);
  if (!code) return errorResponse("not_found", "There's no game with that code.");
  const room = roomFor(env, code);

  if (part === "") {
    if (await overLimit(env.READ_LIMITER, request)) return rateLimited();
    // With a seat's token ("Authorization: Bearer ...") the game comes with its chat; without, or
    // with a token that isn't for this game, it comes without. Never refused: watching needs no token.
    const reader = tokenFrom(request, null);
    return fromRoom(await room.read({ token: isToken(reader) ? reader : null }));
  }

  if (part === "live") {
    if ((request.headers.get("upgrade") || "").toLowerCase() !== "websocket") {
      return jsonResponse({ error: "bad_request", message: "Connect to this address with a WebSocket." }, 426);
    }
    const token = url.searchParams.get("token");
    if (token && !isToken(token)) return unauthorized();
    // The room takes the WebSocket itself.
    return room.fetch(request);
  }

  const limiter = part === "join" ? env.JOIN_LIMITER : env.MOVE_LIMITER;
  if (await overLimit(limiter, request)) return rateLimited();
  const body = await readJson(request);
  if (!body.ok) return badRequest(body.message);
  const token = tokenFrom(request, body.value);

  if (part === "join") {
    if (token !== null && !isToken(token)) return unauthorized();
    const name = body.value.name ?? null;
    if (name !== null && typeof name !== "string") return badRequest('"name" must be text.');
    // A Vault portrait's name, or undefined from an older app (which leaves the seat's as it is).
    const portrait = body.value.portrait === undefined ? undefined : cleanPortrait(body.value.portrait);
    const seat = { token, name, playerHash: await alertHash(body.value) };
    // A seat taken before the stop can still be played out; a new one can't be taken.
    const refusal = token === null ? await stopped(env, seat.playerHash) : null;
    if (refusal) return refusal;
    if (portrait !== undefined) seat.portrait = portrait;
    return fromRoom(await room.join(seat));
  }

  if (!isToken(token)) return unauthorized();
  if (part === "move") {
    return fromRoom(await room.move({ token, uci: body.value.uci, ply: body.value.ply }));
  }

  const type = body.value.type;
  if (typeof type !== "string" || !ACTIONS.includes(type)) {
    return badRequest(`"type" must be one of: ${ACTIONS.join(", ")}.`);
  }
  // A rematch can start a new game, so it also counts against the new-game limit.
  if (type === "rematch" && (await overLimit(env.CREATE_LIMITER, request))) return rateLimited();
  const text = body.value.text;
  if (type === "chat" && typeof text !== "string") return badRequest('"text" must be text.');
  return fromRoom(await room.action(type === "chat" ? { token, type, text } : { token, type }));
}

// ---------------------------------------------------------------------------
// Play online: the lobby (PROTOCOL.md, "Play online")

const SEEK_PATH = /^\/api\/lobby\/seeks\/([0-9a-f]{12})(?:\/(cancel))?\/?$/;
const TAKE_PATH = /^\/api\/lobby\/seeks\/([0-9a-f]{12})\/play\/?$/;

function lobbyRoom(env) {
  return env.LOBBY.get(env.LOBBY.idFromName("lobby"));
}

/** POST /api/daily/{day}: counts a player's try at Today's Move once and answers the day's tally. */
async function dailyRequest(request, env, day) {
  if (request.method !== "POST") return wrongMethod("POST");
  if (!isDailyDay(day)) return badRequest('The day must be a date like "2026-10-29", within two days of today.');
  if (await overLimit(env.MOVE_LIMITER, request)) return rateLimited();
  const body = await readJson(request);
  if (!body.ok) return badRequest(body.message);
  const input = parseDailyReport(body.value, { isKey: isToken });
  if (!input.ok) return badRequest(input.message);
  const { player, puzzle, found } = input.value;
  return fromRoom(await lobbyRoom(env).dailyReport({ day, puzzle, found, playerHash: await hashToken(player) }));
}

async function lobbyRequest(request, env, url, path) {
  const method = request.method;
  const lobby = lobbyRoom(env);
  if (path === "/api/lobby" || path === "/api/lobby/") {
    if (method !== "GET" && method !== "HEAD") return wrongMethod("GET");
    if (await overLimit(env.READ_LIMITER, request)) return rateLimited();
    return fromRoom(await lobby.list({ untimed: url.searchParams.get("untimed") === "1", daily: url.searchParams.get("daily") === "1" }));
  }
  if (path === "/api/lobby/me" || path === "/api/lobby/me/") {
    if (method !== "POST") return wrongMethod("POST");
    if (await overLimit(env.READ_LIMITER, request)) return rateLimited();
    const body = await readJson(request);
    if (!body.ok) return badRequest(body.message);
    if (!isToken(body.value.player)) return badRequest('"player" must be the app\'s player key.');
    return fromRoom(await lobby.me({ playerHash: await hashToken(body.value.player) }));
  }
  if (path === "/api/lobby/seeks" || path === "/api/lobby/seeks/") {
    if (method !== "POST") return wrongMethod("POST");
    if (await overLimit(env.CREATE_LIMITER, request)) return rateLimited();
    const body = await readJson(request);
    if (!body.ok) return badRequest(body.message);
    const input = parseSeekInput(body.value, { minClockSeconds: readConfig(env).minClockSeconds, isKey: isToken });
    if (!input.ok) return badRequest(input.message);
    const token = newToken();
    const playerHash = await hashToken(input.value.player);
    const refusal = await stopped(env, playerHash);
    if (refusal) return refusal;
    const answer = await lobby.seek({
      tokenHash: await hashToken(token),
      playerHash,
      name: input.value.name,
      clock: input.value.clock,
      days: input.value.days,
      look: input.value.look,
      portrait: input.value.portrait,
      pair: body.value.pair !== false,
      from: (await hashToken(addressKey(request))).slice(0, 16),
    });
    // A seek's own token comes back only to the player who made it.
    if (answer.status === 201) answer.body.token = token;
    return fromRoom(answer);
  }
  const take = TAKE_PATH.exec(path);
  if (take) {
    if (method !== "POST") return wrongMethod("POST");
    if (await overLimit(env.CREATE_LIMITER, request)) return rateLimited();
    const body = await readJson(request);
    if (!body.ok) return badRequest(body.message);
    const input = parseSeekInput(body.value, { needsClock: false, isKey: isToken });
    if (!input.ok) return badRequest(input.message);
    const playerHash = await hashToken(input.value.player);
    const refusal = await stopped(env, playerHash);
    if (refusal) return refusal;
    return fromRoom(
      await lobby.take({
        id: take[1], playerHash, name: input.value.name, look: input.value.look,
        portrait: input.value.portrait,
      }),
    );
  }
  const seek = SEEK_PATH.exec(path);
  if (seek) {
    if (method !== "POST") return wrongMethod("POST");
    if (await overLimit(env.MOVE_LIMITER, request)) return rateLimited();
    const body = await readJson(request);
    if (!body.ok) return badRequest(body.message);
    const token = tokenFrom(request, body.value);
    if (!isToken(token)) return unauthorized();
    const tokenHash = await hashToken(token);
    return fromRoom(seek[2] === "cancel" ? await lobby.cancel({ id: seek[1], tokenHash }) : await lobby.check({ id: seek[1], tokenHash }));
  }
  return errorResponse("not_found", "There's nothing at this address.");
}

// ---------------------------------------------------------------------------
// Friends by @username (PROTOCOL.md, "Friends by username")

const FRIENDS_PATH = /^\/api\/friends\/(me|claim|search|people|invite|inbox|dismiss|phone|forget)\/?$/;

function directory(env) {
  return env.DIRECTORY.get(env.DIRECTORY.idFromName("directory"));
}

async function friendsRequest(request, env, path) {
  const match = FRIENDS_PATH.exec(path);
  if (!match) return errorResponse("not_found", "There's nothing at this address.");
  if (request.method !== "POST") return wrongMethod("POST");
  const part = match[1];
  if (await overLimit(env.MOVE_LIMITER, request)) return rateLimited();
  const body = await readJson(request);
  if (!body.ok) return badRequest(body.message);
  const input = body.value;
  if (!isToken(input.player)) return badRequest('"player" must be the app\'s player key.');
  const playerHash = await hashToken(input.player);
  const dir = directory(env);
  if (input.name !== undefined && typeof input.name !== "string") return badRequest('"name" must be text.');

  switch (part) {
    case "me":
      return fromRoom(await dir.me({ playerHash, name: input.name }));
    case "claim": {
      const username = parseUsername(input.username);
      if (!username.ok) return badRequest(username.message);
      return fromRoom(await dir.claim({ playerHash, username: username.value, name: input.name }));
    }
    case "search": {
      const q = parseQuery(input.q);
      if (!q) return jsonResponse({ players: [] }, 200);
      return fromRoom(await dir.search({ playerHash, q }));
    }
    case "people":
      return fromRoom(await dir.people({ playerHash }));
    case "forget": {
      // Delete my account: the username, friends, challenges, phone and blocks, then the rating and lobby place.
      const gone = await dir.forget({ playerHash });
      if (gone.status !== 200) return fromRoom(gone);
      if (env.LOBBY) await lobbyRoom(env).forget({ playerHash });
      return jsonResponse({ deleted: true }, 200);
    }
    case "inbox":
      return fromRoom(await dir.inbox({ playerHash }));
    case "dismiss":
      if (typeof input.id !== "string" || !/^[0-9a-f]{12}$/.test(input.id)) return badRequest('"id" must be an invite\'s id.');
      return fromRoom(await dir.dismiss({ playerHash, id: input.id }));
    case "phone": {
      // { player, phone: Apple's device token or null to stop alerts, sandbox: a build from Xcode }
      if (input.phone === null) return fromRoom(await dir.phone({ playerHash, token: null }));
      // An Android phone sends its Firebase token, with { platform: "android" }.
      if (input.platform === "android") {
        const fcm = parseFcmToken(input.phone);
        if (!fcm) return badRequest('"phone" must be the phone\'s push token, or null.');
        return fromRoom(await dir.phone({ playerHash, token: fcm, sandbox: false, platform: "android" }));
      }
      const token = parsePhoneToken(input.phone);
      if (!token) return badRequest('"phone" must be the phone\'s push token, or null.');
      return fromRoom(await dir.phone({ playerHash, token, sandbox: input.sandbox === true }));
    }
    case "invite": {
      const to = parseUsername(input.to);
      if (!to.ok) return badRequest("That isn't a username.");
      const code = normalizeCode(input.code);
      if (!code) return badRequest('"code" must be a game code.');
      const read = await roomFor(env, code).read();
      if (read.status !== 200) return errorResponse("not_found", "There's no game with that code.");
      return fromRoom(await dir.invite({ playerHash, to: to.value, game: read.body.game }));
    }
  }
  return errorResponse("not_found", "There's nothing at this address.");
}

// ---------------------------------------------------------------------------
// The owner's view of player reports

/** True when two strings are equal, taking the same time whatever differs. */
function sameSecret(a, b) {
  if (a.length !== b.length) return false;
  let diff = 0;
  for (let i = 0; i < a.length; i += 1) diff |= a.charCodeAt(i) ^ b.charCodeAt(i);
  return diff === 0;
}

/**
 * GET /api/admin/reports: the reports players sent in the last 90 days (game code, who, why, the
 * recent chat), newest first. Only with "Authorization: Bearer {ADMIN_KEY}", a secret the owner sets
 * (`wrangler secret put ADMIN_KEY`, at least 24 characters). Without the secret the address doesn't exist.
 */
async function reportsRequest(request, env, url) {
  const refusal = await ownerOnly(request, env, "GET");
  if (refusal) return refusal;
  const limit = Number.parseInt(url.searchParams.get("limit") ?? "", 10);
  const answer = await directory(env).reports({ limit: Number.isFinite(limit) ? limit : undefined });
  return jsonResponse(answer.body, answer.status, { "cache-control": "no-store" });
}

/** Null when the request comes with the owner's key (ADMIN_KEY) and the right method, else the answer to give. */
async function ownerOnly(request, env, method) {
  const secret = typeof env.ADMIN_KEY === "string" ? env.ADMIN_KEY.trim() : "";
  if (secret.length < 24 || !env.DIRECTORY) return errorResponse("not_found", "There's nothing at this address.");
  if (request.method !== method) return wrongMethod(method);
  if (await overLimit(env.JOIN_LIMITER, request)) return rateLimited();
  const given = (request.headers.get("authorization") || "").replace(/^Bearer\s+/i, "");
  if (!sameSecret(given, secret)) return errorResponse("unauthorized", "Send the owner's key as \"Authorization: Bearer {key}\".");
  return null;
}

/**
 * POST /api/admin/stop { "report": "{id}", "on": true }: the player that report is about can't play
 * online any more, and their name and @username go; "on": false lets them back. The id is in
 * GET /api/admin/reports, and the key is the same.
 */
async function stopRequest(request, env) {
  const refusal = await ownerOnly(request, env, "POST");
  if (refusal) return refusal;
  const body = await readJson(request);
  if (!body.ok) return badRequest(body.message);
  const { report, on } = body.value;
  if (typeof report !== "string" || !/^[0-9a-f]{12}$/.test(report)) return badRequest('"report" must be a report\'s id.');
  return fromRoom(await directory(env).stop({ report, on: on !== false }));
}

/**
 * POST /api/admin/owner { "username": "alex" }: that player's phone rings when someone is reported,
 * and once right away. { "username": null } switches it off. The key is the same.
 */
async function ownerRequest(request, env) {
  const refusal = await ownerOnly(request, env, "POST");
  if (refusal) return refusal;
  const body = await readJson(request);
  if (!body.ok) return badRequest(body.message);
  if (body.value.username === null) return fromRoom(await directory(env).setOwner({ username: null }));
  const username = parseUsername(body.value.username);
  if (!username.ok) return badRequest("That isn't a username.");
  return fromRoom(await directory(env).setOwner({ username: username.value }));
}

// ---------------------------------------------------------------------------
// Pages

function htmlResponse(html, status, cacheControl) {
  return new Response(html, {
    status,
    headers: {
      "content-type": "text/html; charset=utf-8",
      "cache-control": cacheControl,
      "x-content-type-options": "nosniff",
      "x-frame-options": "DENY",
    },
  });
}

function textResponse(text, status, headers = {}) {
  return new Response(text, {
    status,
    headers: { "content-type": "text/plain; charset=utf-8", "x-content-type-options": "nosniff", ...headers },
  });
}

/** GET /c/{code}: the invite page, or the same page saying there's no such game (404). */
async function invitePage(env, url, rawCode) {
  const code = normalizeCode(rawCode);
  let game = null;
  if (code) {
    const answer = await roomFor(env, code).read();
    if (answer.status === 200) game = answer.body.game;
  }
  // An unknown code is shown back only as the letters and digits it holds.
  const shown = code ?? safeCode(rawCode);
  return htmlResponse(renderInvitePage({ game, origin: url.origin, code: shown }), game ? 200 : 404, "no-store");
}

function safeCode(raw) {
  let text = raw;
  try {
    text = decodeURIComponent(raw);
  } catch {
    // Not valid percent-encoding: use it as it came.
  }
  return text.toUpperCase().replace(/[^A-Z0-9]/g, "").slice(0, 12);
}

/**
 * /.well-known/apple-app-site-association lets iOS open invite links in the
 * app (universal links). It needs the Apple team ID, which is not a secret
 * (it is printed in every app's signature): APPLE_TEAM_ID in wrangler.toml's
 * [vars], or the APNS_TEAM_ID the phone alerts already use (the same team).
 * Without either there is no file, and links open the web page.
 */
function appSiteAssociation(env) {
  const team = [env.APPLE_TEAM_ID, env.APNS_TEAM_ID]
    .map((id) => String(id || "").trim().toUpperCase())
    .find((id) => /^[A-Z0-9]{10}$/.test(id));
  if (!team) return textResponse("Not found", 404);
  return jsonResponse(
    { applinks: { details: [{ appIDs: [`${team}.${BUNDLE_ID}`], components: [{ "/": "/c/*", comment: "Challenge links" }] }] } },
    200,
    { "cache-control": "public, max-age=3600" },
  );
}
