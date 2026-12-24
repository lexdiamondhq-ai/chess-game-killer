// Runs the game server with `wrangler dev` (Durable Objects, alarms, rate
// limits and all, on this machine) and plays real games against it over HTTP
// and WebSockets. Short settings make the timed parts quick: clocks as
// short as 1 second, and finished games deleted
// after 4 seconds instead of 30 days.
//
//   npm run test:integration
//
// Exits with 1 if anything fails, printing the server's log.

import assert from "node:assert/strict";
import { spawn } from "node:child_process";
import { cpSync, mkdtempSync, rmSync } from "node:fs";
import { createServer } from "node:net";
import { tmpdir } from "node:os";
import { dirname, join as joinPath } from "node:path";
import { fileURLToPath } from "node:url";
import { LiveSocket, api } from "./client.mjs";

const ROOT = joinPath(dirname(fileURLToPath(import.meta.url)), "..");
const KEEP_FINISHED_MS = 4000;
/** The owner's key for reading player reports, as a deployed server has in its secrets. */
const ADMIN_KEY = "integration-admin-key-0123456789";

function freePort() {
  return new Promise((resolve, reject) => {
    const server = createServer();
    server.unref();
    server.on("error", reject);
    server.listen(0, "127.0.0.1", () => {
      const { port } = server.address();
      server.close(() => resolve(port));
    });
  });
}

const pause = (ms) => new Promise((resolve) => setTimeout(resolve, ms));

async function startServer() {
  const port = await freePort();
  const inspectorPort = await freePort();
  const work = mkdtempSync(joinPath(tmpdir(), "play-integration-"));
  // wrangler dev restarts the server whenever one of its files changes, which
  // cuts every socket in the middle of a scenario. So it runs from a copy of
  // the server: editing the project while the tests run can't upset them.
  const app = joinPath(work, "app");
  for (const part of ["src", "public", "wrangler.toml", "package.json"]) {
    cpSync(joinPath(ROOT, part), joinPath(app, part), { recursive: true });
  }
  const state = joinPath(work, "state");
  const log = [];
  const child = spawn(
    process.execPath,
    [
      joinPath(ROOT, "node_modules", "wrangler", "bin", "wrangler.js"),
      "dev",
      "--port", String(port),
      "--ip", "127.0.0.1",
      "--inspector-port", String(inspectorPort),
      "--persist-to", state,
      "--var", "MIN_CLOCK_SECONDS:1",
      "--var", `KEEP_FINISHED_MS:${KEEP_FINISHED_MS}`,
      "--var", `ADMIN_KEY:${ADMIN_KEY}`,
      "--show-interactive-dev-session=false",
    ],
    {
      cwd: app,
      env: { ...process.env, WRANGLER_SEND_METRICS: "false", NO_COLOR: "1", FORCE_COLOR: "0" },
      // Its own process group, so stopping it also stops the workerd it starts.
      detached: true,
      stdio: ["ignore", "pipe", "pipe"],
    },
  );
  const keep = (chunk) => {
    log.push(...String(chunk).split("\n"));
    if (log.length > 400) log.splice(0, log.length - 400);
  };
  child.stdout.on("data", keep);
  child.stderr.on("data", keep);
  let exited = null;
  child.on("exit", (code) => {
    exited = code;
  });

  const base = `http://127.0.0.1:${port}`;
  const stop = () => {
    try {
      process.kill(-child.pid, "SIGTERM");
    } catch {
      // Already gone.
    }
    rmSync(work, { recursive: true, force: true });
  };
  const deadline = Date.now() + 90000;
  for (;;) {
    if (exited !== null) {
      stop();
      throw new Error(`wrangler dev exited (${exited}):\n${log.join("\n")}`);
    }
    try {
      const response = await fetch(`${base}/`, { signal: AbortSignal.timeout(3000) });
      if (response.status === 200) break;
    } catch {
      // Not up yet.
    }
    if (Date.now() > deadline) {
      stop();
      throw new Error(`wrangler dev didn't start in 90 s:\n${log.join("\n")}`);
    }
    await pause(500);
  }
  return { base, log, stop };
}

// ---------------------------------------------------------------------------

const server = await startServer();
const { base } = server;
const sockets = [];
let failures = 0;

function live(code, token) {
  const socket = new LiveSocket(base, code, token);
  sockets.push(socket);
  return socket;
}

async function create(body) {
  const answer = await api(base, "POST", "/api/games", { body });
  assert.equal(answer.status, 201, answer.text);
  return answer.json;
}

async function join(code, name, token) {
  const answer = await api(base, "POST", `/api/games/${code}/join`, { body: { name }, token });
  assert.equal(answer.status, 200, answer.text);
  return answer.json;
}

/** A game with both players seated: { code, white, black } with each side's token. */
async function newGame(clock = null) {
  const made = await create({ name: "Alex", side: "white", clock });
  const joined = await join(made.code, "Sam");
  assert.equal(joined.seat, "black");
  return { code: made.code, white: made.token, black: joined.token, made };
}

async function move(code, token, uci, ply) {
  return api(base, "POST", `/api/games/${code}/move`, { body: { uci, ply }, token });
}

async function act(code, token, type) {
  return api(base, "POST", `/api/games/${code}/action`, { body: { type }, token });
}

async function scenario(name, run) {
  const started = Date.now();
  try {
    await run();
    console.log(`ok - ${name} (${Date.now() - started} ms)`);
  } catch (error) {
    failures += 1;
    console.log(`not ok - ${name}\n  ${String(error && error.stack ? error.stack : error).replace(/\n/g, "\n  ")}`);
  }
}

try {
  await scenario("the home page and invite pages are HTML, and an unknown code is a 404", async () => {
    const home = await api(base, "GET", "/");
    assert.equal(home.status, 200);
    assert.match(home.headers.get("content-type"), /^text\/html/);

    const made = await create({ name: "Alex <img src=x onerror=alert(1)>", side: "white", clock: null });
    const page = await api(base, "GET", `/c/${made.code.toLowerCase()}`);
    assert.equal(page.status, 200);
    assert.match(page.headers.get("content-type"), /^text\/html/);
    assert.ok(!page.text.includes("<img src=x"), "the challenger's name must be escaped on the page");

    const unknown = await api(base, "GET", "/c/ZZZZZZ");
    assert.equal(unknown.status, 404);
    assert.match(unknown.headers.get("content-type"), /^text\/html/);
    assert.equal((await api(base, "GET", "/c/not-a-code")).status, 404);
    assert.equal((await api(base, "GET", "/api/games/ZZZZZZ")).json.error, "not_found");
    assert.equal((await api(base, "GET", "/.well-known/apple-app-site-association")).status, 404);
    const vendor = await api(base, "GET", "/vendor/chess.js");
    assert.equal(vendor.status, 200);
    assert.match(vendor.text, /Jeff Hlywa/);
  });

  await scenario("fool's mate, with both players watching over WebSockets", async () => {
    const made = await create({ name: "Alex", side: "white", clock: null });
    assert.match(made.code, /^[23456789ABCDEFGHJKMNPQRSTUVWXYZ]{6}$/);
    assert.equal(made.url, `${base}/c/${made.code}`);
    assert.equal(made.appUrl, `chessgamekiller://c/${made.code}`);
    assert.match(made.token, /^[0-9a-f]{32}$/);
    assert.equal(made.seat, "white");
    assert.ok(!JSON.stringify(made.game).includes(made.token));

    const white = live(made.code, made.token);
    await white.opened;
    await white.state((g) => g.white.online === true, "White online");
    white.send("ping");
    await white.waitFor((m) => m === "pong", "pong");

    const joined = await join(made.code, "Sam");
    assert.equal(joined.seat, "black");
    assert.equal(joined.game.status, "active");
    await white.notice("joined", "black");
    // Joining again with the token is harmless and returns the same seat.
    const again = await join(made.code, "Someone else", joined.token);
    assert.equal(again.seat, "black");
    assert.equal(again.token, joined.token);
    assert.equal(again.game.black.name, "Sam");

    const black = live(made.code, joined.token);
    await black.opened;
    await white.state((g) => g.black.online === true, "Black online");

    const screenshot = await act(made.code, made.token, "screenshot");
    assert.equal(screenshot.status, 200);
    assert.equal(screenshot.json.game.white.screenshots, 1);
    await black.notice("screenshot", "white");

    // Refusals come with the game so the client can catch up.
    const early = await move(made.code, joined.token, "e7e5", 0);
    assert.equal(early.status, 409);
    assert.equal(early.json.error, "not_your_turn");
    const illegal = await move(made.code, made.token, "e2e5", 0);
    assert.equal(illegal.status, 422);
    assert.equal(illegal.json.error, "illegal_move");
    assert.equal(illegal.json.game.code, made.code);
    const noToken = await move(made.code, null, "e2e4", 0);
    assert.equal(noToken.status, 401);
    const wrongToken = await move(made.code, "0".repeat(32), "e2e4", 0);
    assert.equal(wrongToken.status, 401);

    const plies = [
      [made.token, "f2f3"],
      [joined.token, "e7e5"],
      [made.token, "g2g4"],
      [joined.token, "d8h4"],
    ];
    let last;
    for (const [index, [token, uci]] of plies.entries()) {
      last = await move(made.code, token, uci, index);
      assert.equal(last.status, 200, last.text);
    }
    const stale = await move(made.code, joined.token, "d8h4", 3);
    assert.equal(stale.status, 409);
    assert.ok(["stale", "game_over"].includes(stale.json.error));

    assert.deepEqual(last.json.game.result, { winner: "black", reason: "checkmate" });
    assert.deepEqual(last.json.game.san, ["f3", "e5", "g4", "Qh4#"]);
    for (const socket of [white, black]) {
      const final = await socket.state((g) => g.result && g.result.reason === "checkmate", "the checkmate");
      assert.equal(final.result.winner, "black");
      assert.equal(final.status, "over");
      assert.deepEqual(final.moves, ["f2f3", "e7e5", "g2g4", "d8h4"]);
    }
    const after = await move(made.code, made.token, "e2e4", 4);
    assert.equal(after.json.error, "game_over");
  });

  await scenario("resigning", async () => {
    const game = await newGame();
    assert.equal((await move(game.code, game.white, "e2e4", 0)).status, 200);
    assert.equal((await move(game.code, game.black, "c7c5", 1)).status, 200);
    const resigned = await act(game.code, game.white, "resign");
    assert.equal(resigned.status, 200);
    assert.deepEqual(resigned.json.game.result, { winner: "black", reason: "resign" });
  });

  let drawn;
  await scenario("a draw by agreement, and presence reported by a beacon", async () => {
    drawn = await newGame({ initial: 300, increment: 0 });
    const white = live(drawn.code, drawn.white);
    const black = live(drawn.code, drawn.black);
    await Promise.all([white.opened, black.opened]);
    await white.state((g) => g.black.online && g.white.online, "both online");

    // navigator.sendBeacon sends text/plain with the token in the body.
    const away = await api(base, "POST", `/api/games/${drawn.code}/action`, {
      body: JSON.stringify({ type: "away", token: drawn.white }),
      headers: { "content-type": "text/plain;charset=UTF-8" },
    });
    assert.equal(away.status, 200, away.text);
    assert.equal(away.json.game.white.online, false);
    await black.notice("away", "white");
    assert.equal((await act(drawn.code, drawn.white, "back")).json.game.white.online, true);
    await black.notice("back", "white");

    const offer = await act(drawn.code, drawn.white, "offer_draw");
    assert.equal(offer.json.game.drawOffer, "white");
    await black.notice("draw_offer", "white");
    const accepted = await act(drawn.code, drawn.black, "accept_draw");
    assert.deepEqual(accepted.json.game.result, { winner: null, reason: "agreement" });
    await white.state((g) => g.result && g.result.reason === "agreement", "the draw");
    drawn.sockets = { white, black };
  });

  await scenario("a rematch swaps the colors and the same tokens keep working", async () => {
    const { white, black } = drawn.sockets;
    const asked = await act(drawn.code, drawn.white, "rematch");
    assert.equal(asked.status, 200, asked.text);
    assert.deepEqual(asked.json.game.rematch, { by: "white", code: null });
    await black.notice("rematch_offer", "white");

    const agreed = await act(drawn.code, drawn.black, "rematch");
    assert.equal(agreed.status, 200, agreed.text);
    const next = agreed.json.game.rematch.code;
    assert.match(next, /^[23456789ABCDEFGHJKMNPQRSTUVWXYZ]{6}$/);
    assert.notEqual(next, drawn.code);
    await white.state((g) => g.rematch && g.rematch.code === next, "the rematch code");
    // Asking again just returns the same rematch.
    assert.equal((await act(drawn.code, drawn.white, "rematch")).json.game.rematch.code, next);

    const fresh = await api(base, "GET", `/api/games/${next}`);
    assert.equal(fresh.status, 200);
    const game = fresh.json.game;
    assert.equal(game.status, "active");
    assert.equal(game.white.name, "Sam");
    assert.equal(game.black.name, "Alex");
    assert.deepEqual(game.clock, { initial: 300, increment: 0 });
    assert.deepEqual(game.moves, []);

    // Sam (Black before) now plays White with the same token, and Alex Black.
    assert.equal((await move(next, drawn.white, "e2e4", 0)).json.error, "not_your_turn");
    assert.equal((await move(next, drawn.black, "e2e4", 0)).status, 200);
    assert.equal((await move(next, drawn.white, "e7e5", 1)).status, 200);
    assert.equal((await join(next, "x", drawn.white)).seat, "black");
    assert.equal((await join(next, "x", drawn.black)).seat, "white");
    const crowd = await api(base, "POST", `/api/games/${next}/join`, { body: { name: "Kim" } });
    assert.equal(crowd.status, 409);
    assert.equal(crowd.json.error, "seat_taken");
  });

  await scenario("leaving a friend game never ends it and can't be claimed", async () => {
    const game = await newGame({ initial: 60, increment: 0 });
    const white = live(game.code, game.white);
    const black = live(game.code, game.black);
    await Promise.all([white.opened, black.opened]);
    assert.equal((await move(game.code, game.white, "e2e4", 0)).status, 200);
    assert.equal((await move(game.code, game.black, "e7e5", 1)).status, 200);

    const claim = () => act(game.code, game.black, "claim_win");
    white.close();
    await black.notice("away", "white");
    await pause(2300);
    const still = await api(base, "GET", `/api/games/${game.code}`);
    assert.equal(still.json.game.result, null);
    assert.equal(still.json.game.white.online, false);
    const refused = await claim();
    assert.equal(refused.status, 409, refused.text);
    assert.equal(refused.json.error, "cannot_claim");
  });

  await scenario("reporting a name hides it", async () => {
    const game = await newGame(null);
    const reported = await act(game.code, game.white, "report_name");
    assert.equal(reported.status, 200, reported.text);
    assert.equal(reported.json.game.black.name, "Player");
  });

  await scenario("a flag falls on a 1-second clock", async () => {
    const game = await newGame({ initial: 1, increment: 0 });
    const black = live(game.code, game.black);
    await black.opened;
    assert.equal((await move(game.code, game.white, "e2e4", 0)).status, 200);
    const second = await move(game.code, game.black, "e7e5", 1);
    assert.equal(second.status, 200);
    assert.equal(second.json.game.clocks.running, "white");
    assert.equal(second.json.game.clocks.white, 1000);
    const over = await black.state((g) => g.result !== null, "the flag", 10000);
    assert.deepEqual(over.result, { winner: "black", reason: "timeout" });
    assert.equal(over.clocks.white, 0);
    const late = await move(game.code, game.white, "g1f3", 2);
    assert.equal(late.status, 409);
    assert.equal(late.json.error, "game_over");
  });

  await scenario("at most 8 sockets per game, and a player can always get in", async () => {
    const game = await newGame();
    // One after the other: opened together, any of them could reach the server first and be the oldest.
    const watchers = [];
    for (let i = 0; i < 8; i += 1) {
      watchers.push(live(game.code));
      await watchers.at(-1).opened;
    }
    await Promise.all(watchers.map((socket) => socket.state((g) => g.code === game.code, "the state")));
    const ninth = live(game.code);
    await assert.rejects(ninth.opened);
    // A player takes the oldest watcher's place.
    const player = live(game.code, game.white);
    await player.opened;
    await player.state((g) => g.white.online, "White online");
    const evicted = await Promise.race(watchers.map((socket) => socket.whenClosing()));
    assert.equal(evicted, watchers[0], "the oldest watcher makes room");
    assert.equal(watchers.filter((socket) => socket.closing).length, 1);
    // A seat keeps at most 3 sockets; a 4th replaces the oldest (and takes a watcher's place too).
    const more = [];
    for (let i = 0; i < 3; i += 1) {
      const socket = live(game.code, game.white);
      await socket.opened;
      more.push(socket);
    }
    await player.whenClosing();
    assert.equal(more.filter((socket) => socket.closing).length, 0);
    const state = (await api(base, "GET", `/api/games/${game.code}`)).json.game;
    assert.equal(state.white.online, true, "White still has open sockets");
    assert.equal(state.white.away, null);
  });

  await scenario("a finished game is deleted once its time is up", async () => {
    const game = await newGame();
    const watcher = live(game.code);
    await watcher.opened;
    const ended = await act(game.code, game.white, "abort");
    assert.deepEqual(ended.json.game.result, { winner: null, reason: "aborted" });
    assert.equal((await api(base, "GET", `/api/games/${game.code}`)).status, 200);
    await watcher.whenClosing(KEEP_FINISHED_MS + 6000);
    const gone = await api(base, "GET", `/api/games/${game.code}`);
    assert.equal(gone.status, 404);
    assert.equal(gone.json.error, "not_found");
    assert.equal((await api(base, "GET", `/c/${game.code}`)).status, 404);
    assert.equal((await move(game.code, game.white, "e2e4", 0)).status, 404);
  });

  await scenario("play online: wait in the lobby, get taken on by name, play a rated game", async () => {
    const keyA = "a".repeat(32);
    const keyB = "b".repeat(32);
    const blitz = { initial: 300, increment: 0 };
    const waiting = await api(base, "POST", "/api/lobby/seeks", { body: { name: "Alex", clock: blitz, player: keyA, look: "classic" } });
    assert.equal(waiting.status, 201, waiting.text);
    assert.match(waiting.json.token, /^[0-9a-f]{32}$/);
    assert.deepEqual(waiting.json.you, { rating: 1200, games: 0, provisional: true });
    const id = waiting.json.seek.id;

    const list = await api(base, "GET", "/api/lobby");
    assert.equal(list.status, 200);
    const shown = list.json.players.find((p) => p.id === id);
    assert.equal(shown.name, "Alex");
    assert.ok(!list.text.includes(waiting.json.token) && !list.text.includes(keyA), "no tokens or keys in the list");

    // You can't take yourself on, and a check-in needs the seek's token.
    assert.equal((await api(base, "POST", `/api/lobby/seeks/${id}/play`, { body: { name: "Alex", player: keyA } })).status, 400);
    assert.equal((await api(base, "POST", `/api/lobby/seeks/${id}`, { body: {} })).status, 401);
    const still = await api(base, "POST", `/api/lobby/seeks/${id}`, { body: {}, token: waiting.json.token });
    assert.ok(still.json.seek, still.text);

    const taken = await api(base, "POST", `/api/lobby/seeks/${id}/play`, { body: { name: "Sam", player: keyB } });
    assert.equal(taken.status, 200, taken.text);
    const match = taken.json.match;
    assert.equal(match.game.status, "active");
    assert.equal(match.game.rated, true);
    assert.equal(match.game.look, "classic");
    // Someone else is too late.
    assert.equal((await api(base, "POST", `/api/lobby/seeks/${id}/play`, { body: { name: "Kim", player: "c".repeat(32) } })).status, 404);

    const picked = await api(base, "POST", `/api/lobby/seeks/${id}`, { body: {}, token: waiting.json.token });
    assert.equal(picked.json.match.code, match.code);
    assert.notEqual(picked.json.match.seat, match.seat);
    const tokens = { [match.seat]: match.token, [picked.json.match.seat]: picked.json.match.token };

    // Fool's mate: Black wins.
    const line = ["f2f3", "e7e5", "g2g4", "d8h4"];
    for (const [ply, uci] of line.entries()) {
      const answer = await move(match.code, tokens[ply % 2 === 0 ? "white" : "black"], uci, ply);
      assert.equal(answer.status, 200, answer.text);
    }
    let game = (await api(base, "GET", `/api/games/${match.code}`)).json.game;
    for (let i = 0; i < 20 && game.ratings.black.after === null; i += 1) {
      await pause(100);
      game = (await api(base, "GET", `/api/games/${match.code}`)).json.game;
    }
    assert.deepEqual(game.result, { winner: "black", reason: "checkmate" });
    assert.equal(game.ratings.black.change, 20);
    assert.equal(game.ratings.white.change, -20);
    const blackKey = picked.json.match.seat === "black" ? keyA : keyB;
    const me = await api(base, "POST", "/api/lobby/me", { body: { player: blackKey } });
    assert.deepEqual(me.json.you, { rating: 1220, games: 1, provisional: true });
  });

  await scenario("play online: quick pairing finds the player waiting at the same clock; cancelling leaves", async () => {
    const rapid = { initial: 600, increment: 5 };
    const first = await api(base, "POST", "/api/lobby/seeks", { body: { name: "Kim", clock: rapid, player: "d".repeat(32) } });
    assert.equal(first.status, 201, first.text);
    const other = await api(base, "POST", "/api/lobby/seeks", { body: { name: "Lee", clock: { initial: 180, increment: 2 }, player: "e".repeat(32) } });
    assert.equal(other.status, 201, "a different clock waits instead");
    const second = await api(base, "POST", "/api/lobby/seeks", { body: { name: "Max", clock: rapid, player: "f".repeat(32) } });
    assert.equal(second.status, 200, second.text);
    assert.equal(second.json.match.game.clock.increment, 5);
    const names = [second.json.match.game.white.name, second.json.match.game.black.name].sort();
    assert.deepEqual(names, ["Kim", "Max"]);

    const cancelled = await api(base, "POST", `/api/lobby/seeks/${other.json.seek.id}/cancel`, { body: {}, token: other.json.token });
    assert.deepEqual(cancelled.json, { cancelled: true });
    const list = (await api(base, "GET", "/api/lobby")).json;
    assert.ok(!list.players.some((p) => p.id === other.json.seek.id));
    // A friend game made by link stays unrated.
    const friend = await newGame();
    assert.equal(friend.made.game.rated, false);
  });

  await scenario("today's move: each player counts once a day", async () => {
    const day = new Date().toISOString().slice(0, 10);
    const first = await api(base, "POST", `/api/daily/${day}`, { body: { player: "d".repeat(32), puzzle: "vTa44", found: true } });
    assert.equal(first.status, 200, first.text);
    const second = await api(base, "POST", `/api/daily/${day}`, { body: { player: "e".repeat(32), puzzle: "vTa44", found: false } });
    assert.deepEqual(second.json, { players: first.json.players + 1, found: first.json.found });
    // The same player again changes nothing.
    const again = await api(base, "POST", `/api/daily/${day}`, { body: { player: "d".repeat(32), puzzle: "vTa44", found: false } });
    assert.deepEqual(again.json, second.json);
    assert.equal((await api(base, "POST", "/api/daily/2001-01-01", { body: { player: "d".repeat(32), puzzle: "vTa44", found: true } })).status, 400);
    assert.equal((await api(base, "POST", `/api/daily/${day}`, { body: { player: "nope", puzzle: "vTa44", found: true } })).status, 400);
    assert.equal((await api(base, "GET", `/api/daily/${day}`)).status, 405);
  });

  await scenario("friends by username: claim, find, challenge, inbox", async () => {
    const alex = "a1".repeat(16);
    const maria = "b2".repeat(16);
    const post = (part, body) => api(base, "POST", `/api/friends/${part}`, { body });
    assert.deepEqual((await post("me", { player: alex })).json, { you: null });
    assert.equal((await post("claim", { player: alex, username: "@Alex_K", name: "Alex" })).json.you.username, "alex_k");
    assert.equal((await post("claim", { player: maria, username: "maria", name: "Maria Lopez" })).status, 200);
    // Taken, and badly formed.
    const taken = await post("claim", { player: alex, username: "Maria" });
    assert.equal(taken.status, 409);
    assert.equal(taken.json.error, "username_taken");
    assert.equal((await post("claim", { player: alex, username: "a" })).status, 400);
    // Found by username and by a word of the name, never yourself.
    assert.deepEqual((await post("search", { player: alex, q: "@mar" })).json.players.map((p) => p.username), ["maria"]);
    assert.deepEqual((await post("search", { player: alex, q: "lop" })).json.players.map((p) => p.username), ["maria"]);
    assert.deepEqual((await post("search", { player: alex, q: "alex" })).json.players, []);
    // A challenge sent by username lands in Maria's inbox, and each is now in the other's people.
    // From an address of its own, so this game doesn't use up the other scenarios' allowance of new games.
    const own = { "cf-connecting-ip": "203.0.113.7" };
    const madeAnswer = await api(base, "POST", "/api/games", { body: { name: "Alex", side: "white", clock: { initial: 600, increment: 0 } }, headers: own });
    assert.equal(madeAnswer.status, 201, madeAnswer.text);
    const made = madeAnswer.json;
    const sent = await post("invite", { player: alex, to: "maria", code: made.code });
    assert.equal(sent.status, 201, sent.text);
    assert.equal(sent.json.sent.username, "maria");
    assert.equal((await post("invite", { player: alex, to: "nobody", code: made.code })).status, 404);
    const inbox = (await post("inbox", { player: maria })).json.invites;
    assert.equal(inbox.length, 1);
    assert.equal(inbox[0].code, made.code);
    assert.equal(inbox[0].seat, "black");
    assert.deepEqual(inbox[0].clock, { initial: 600, increment: 0 });
    assert.equal(inbox[0].from.username, "alex_k");
    assert.equal(inbox[0].from.online, true);
    assert.deepEqual((await post("people", { player: alex })).json.people.map((p) => p.username), ["maria"]);
    assert.deepEqual((await post("people", { player: maria })).json.people.map((p) => p.username), ["alex_k"]);
    // Dismissed, it's gone. A game that's been joined can't be sent.
    assert.equal((await post("dismiss", { player: maria, id: inbox[0].id })).status, 200);
    assert.deepEqual((await post("inbox", { player: maria })).json.invites, []);
    assert.equal((await api(base, "POST", `/api/games/${made.code}/join`, { body: { name: "Maria", player: maria }, headers: own })).status, 200);
    assert.equal((await post("invite", { player: alex, to: "maria", code: made.code })).status, 409);
    assert.equal((await api(base, "GET", "/api/friends/me")).status, 405);
    // A phone for alerts: kept, replaced, and forgotten. (No Apple key in local dev, so nothing is sent.)
    assert.deepEqual((await post("phone", { player: maria, phone: "cd".repeat(32), sandbox: true })).json, { phone: true });
    assert.equal((await post("phone", { player: maria, phone: "not a token" })).status, 400);
    assert.deepEqual((await post("phone", { player: maria, phone: null })).json, { phone: false });
  });

  await scenario("the owner picks a phone, stops a reported player and lets them back", async () => {
    const own = { "cf-connecting-ip": "203.0.113.77" };
    const post = (part, body) => api(base, "POST", `/api/friends/${part}`, { body, headers: own });
    const action = (code, token, body) => api(base, "POST", `/api/games/${code}/action`, { body, token, headers: own });
    // The owner asks from an address of their own, so the calls here don't use up the players' allowance.
    const desk = { "cf-connecting-ip": "203.0.113.78" };
    const admin = (part, body, token = ADMIN_KEY) => api(base, "POST", `/api/admin/${part}`, { body, token, headers: desk });
    const reports = async () => (await api(base, "GET", "/api/admin/reports", { token: ADMIN_KEY, headers: desk })).json;
    const fay = "f1".repeat(16);
    const gus = "a7".repeat(16);
    const newGame = (name, player) => api(base, "POST", "/api/games", { body: { name, side: "white", clock: null, player }, headers: own });
    assert.equal((await post("claim", { player: fay, username: "fay", name: "Fay" })).status, 200);
    assert.equal((await post("claim", { player: gus, username: "gus_r", name: "Gus" })).status, 200);

    // Whose phone rings: a player by username, with word of whether their app shows alerts.
    assert.equal((await reports()).owner, null);
    assert.equal((await admin("owner", { username: "nobody_here" })).status, 404);
    assert.deepEqual((await admin("owner", { username: "@Fay" })).json, { owner: { username: "fay", phone: false } });
    await post("phone", { player: fay, phone: "ef".repeat(32), sandbox: true });
    assert.deepEqual((await reports()).owner, { username: "fay", phone: true });

    // Gus is rude to Fay, and she reports it. The owner sees who wrote what.
    const made = (await newGame("Fay", fay)).json;
    const joined = (await api(base, "POST", `/api/games/${made.code}/join`, { body: { name: "Gus", player: gus }, headers: own })).json;
    assert.equal((await action(made.code, made.token, { type: "chat", text: "good luck" })).status, 200);
    assert.equal((await action(made.code, joined.token, { type: "chat", text: "you play badly" })).status, 200);
    assert.equal((await action(made.code, made.token, { type: "report_chat" })).status, 200);
    const report = (await reports()).reports.find((r) => r.code === made.code);
    assert.equal(report.reported.stopped, false);
    assert.deepEqual(report.chat.map((line) => [line.by, line.text]), [["reporter", "good luck"], ["reported", "you play badly"]]);

    // He waits in the lobby too, for a daily game.
    const seek = await api(base, "POST", "/api/lobby/seeks", { body: { name: "Gus", days: 3, player: gus, pair: false }, headers: own });
    assert.equal(seek.status, 201, seek.text);
    const waiting = async () => (await api(base, "GET", "/api/lobby?daily=1", { headers: own })).json.players.map((p) => p.name);
    assert.ok((await waiting()).includes("Gus"));

    assert.equal((await admin("stop", { report: report.id }, "wrong-key-wrong-key-wrong-key-1")).status, 401);
    assert.equal((await admin("stop", { report: "000000000000" })).status, 404);
    assert.deepEqual((await admin("stop", { report: report.id })).json, { stopped: true });
    assert.equal((await reports()).reports.find((r) => r.id === report.id).reported.stopped, true);

    assert.ok(!(await waiting()).includes("Gus"), "a stopped player leaves the lobby");

    // Gus can start nothing new, and can't write.
    const other = (await newGame("Fay", fay)).json;
    const refused = {
      "a new game": await newGame("Gus", gus),
      "joining a game": await api(base, "POST", `/api/games/${other.code}/join`, { body: { name: "Gus", player: gus }, headers: own }),
      "the lobby": await api(base, "POST", "/api/lobby/seeks", { body: { name: "Gus", clock: { initial: 300, increment: 0 }, player: gus }, headers: own }),
      "a new username": await post("claim", { player: gus, username: "gus_two", name: "Gus" }),
      "chat in the game under way": await action(made.code, joined.token, { type: "chat", text: "still here" }),
      "a rematch": await action(made.code, joined.token, { type: "rematch" }),
    };
    for (const [what, answer] of Object.entries(refused)) {
      assert.deepEqual([what, answer.status, answer.json.error], [what, 403, "stopped"]);
      assert.match(answer.json.message, /closed for you/, what);
    }
    assert.deepEqual((await post("me", { player: gus })).json, { you: null });
    assert.deepEqual((await post("search", { player: fay, q: "gus" })).json.players, []);

    // The game under way is played out, and Fay isn't touched.
    for (const [ply, [token, uci]] of [[made.token, "e2e4"], [joined.token, "e7e5"]].entries()) {
      const played = await api(base, "POST", `/api/games/${made.code}/move`, { body: { uci, ply }, token, headers: own });
      assert.equal(played.status, 200, played.text);
    }
    const again = await api(base, "POST", `/api/games/${made.code}/join`, { body: { name: "Gus", player: gus }, token: joined.token, headers: own });
    assert.equal(again.status, 200, "his own seat still opens");
    await pause(800); // A player's chat lines are a moment apart (CHAT_GAP_MS).
    assert.equal((await action(made.code, made.token, { type: "chat", text: "good game" })).status, 200);

    // Gus reports back: that report is about the owner, who can't stop themselves by mistake.
    assert.equal((await action(made.code, joined.token, { type: "report_chat" })).status, 200);
    const back = (await reports()).reports.find((r) => r.code === made.code && r.id !== report.id);
    assert.equal((await admin("stop", { report: back.id })).status, 400);

    assert.deepEqual((await admin("stop", { report: report.id, on: false })).json, { stopped: false });
    assert.equal((await newGame("Gus", gus)).status, 201);
    assert.equal((await post("claim", { player: gus, username: "gus_r", name: "Gus" })).status, 200);
    assert.deepEqual((await admin("owner", { username: null })).json, { owner: null });

    const page = await api(base, "GET", "/owner/");
    assert.equal(page.status, 200);
    assert.match(page.text, /name="robots" content="noindex/);
  });

  await scenario("block, report and delete my account", async () => {
    const dana = "d4".repeat(16);
    const eli = "e5".repeat(16);
    const own = { "cf-connecting-ip": "203.0.113.9" };
    const post = (part, body) => api(base, "POST", `/api/friends/${part}`, { body, headers: own });
    const action = (code, token, body) => api(base, "POST", `/api/games/${code}/action`, { body, token, headers: own });
    assert.equal((await post("claim", { player: dana, username: "dana", name: "Dana" })).status, 200);
    assert.equal((await post("claim", { player: eli, username: "eli_r", name: "Eli" })).status, 200);
    // A game between them, each with their player key, and a little chat.
    const made = (await api(base, "POST", "/api/games", { body: { name: "Dana", side: "white", clock: null, player: dana }, headers: own })).json;
    const joined = (await api(base, "POST", `/api/games/${made.code}/join`, { body: { name: "Eli", player: eli }, headers: own })).json;
    assert.equal((await action(made.code, joined.token, { type: "chat", text: "you play badly" })).status, 200);
    // Dana reports the chat: the owner can read it, with the line, and only with the key.
    assert.equal((await action(made.code, made.token, { type: "report_chat" })).status, 200);
    assert.equal((await api(base, "GET", "/api/admin/reports")).status, 401);
    const reports = await api(base, "GET", "/api/admin/reports", { token: ADMIN_KEY });
    assert.equal(reports.status, 200, reports.text);
    const report = reports.json.reports.find((r) => r.code === made.code);
    assert.equal(report.reason, "chat");
    assert.deepEqual(report.reporter, { name: "Dana", username: "dana" });
    assert.equal(report.reported.username, "eli_r");
    assert.deepEqual(report.chat.map((line) => line.text), ["you play badly"]);
    // Dana blocks Eli: his next line never arrives, and the state doesn't say why.
    assert.equal((await action(made.code, made.token, { type: "block" })).status, 200);
    await pause(800);
    const dropped = await action(made.code, joined.token, { type: "chat", text: "hello?" });
    assert.equal(dropped.status, 200);
    assert.equal(dropped.json.game.chat.length, 1);
    assert.ok(!dropped.text.includes("block"));
    // Neither finds the other, and neither can challenge the other.
    assert.deepEqual((await post("search", { player: eli, q: "dana" })).json.players, []);
    assert.deepEqual((await post("search", { player: dana, q: "eli" })).json.players, []);
    const fresh = (await api(base, "POST", "/api/games", { body: { name: "Eli", side: "white", clock: null, player: eli }, headers: own })).json;
    assert.equal((await post("invite", { player: eli, to: "dana", code: fresh.code })).status, 404);
    const mine = (await api(base, "POST", "/api/games", { body: { name: "Dana", side: "white", clock: null, player: dana }, headers: own })).json;
    assert.equal((await post("invite", { player: dana, to: "eli_r", code: mine.code })).status, 400);
    // The lobby never pairs them: Eli waits, Dana's quick pairing waits too instead of taking him, and can't take him by name.
    const blitz = { initial: 300, increment: 0 };
    const eliWaits = await api(base, "POST", "/api/lobby/seeks", { body: { name: "Eli", clock: blitz, player: eli, pair: false }, headers: own });
    assert.equal(eliWaits.status, 201, eliWaits.text);
    const danaSeeks = await api(base, "POST", "/api/lobby/seeks", { body: { name: "Dana", clock: blitz, player: dana }, headers: own });
    assert.equal(danaSeeks.status, 201, "no match with a blocked player: " + danaSeeks.text);
    const take = await api(base, "POST", `/api/lobby/seeks/${eliWaits.json.seek.id}/play`, { body: { name: "Dana", player: dana }, headers: own });
    assert.equal(take.status, 404);
    // Unblocked, he can be found again.
    assert.equal((await action(made.code, made.token, { type: "unblock" })).status, 200);
    assert.deepEqual((await post("search", { player: dana, q: "eli" })).json.players.map((p) => p.username), ["eli_r"]);
    // Delete my account: Eli is gone from search, his username is free, his seek has left the lobby.
    assert.equal((await post("phone", { player: eli, phone: "ef".repeat(32) })).status, 200);
    assert.deepEqual((await post("forget", { player: eli })).json, { deleted: true });
    assert.deepEqual((await post("me", { player: eli })).json, { you: null });
    assert.deepEqual((await post("search", { player: dana, q: "eli" })).json.players, []);
    const lobbyNow = await api(base, "GET", "/api/lobby");
    assert.ok(!lobbyNow.json.players.some((p) => p.id === eliWaits.json.seek.id), "his place in the lobby is gone");
    assert.equal((await post("claim", { player: "f6".repeat(16), username: "eli_r", name: "Another Eli" })).status, 200);
    // The report stays for the owner, no longer tied to his account.
    const after = (await api(base, "GET", "/api/admin/reports", { token: ADMIN_KEY })).json.reports.find((r) => r.code === made.code);
    assert.equal(after.reported.username, null);
    // Deleting twice is harmless.
    assert.equal((await post("forget", { player: eli })).status, 200);
    await api(base, "POST", `/api/lobby/seeks/${danaSeeks.json.seek.id}/cancel`, { token: danaSeeks.json.token, body: {}, headers: own });
  });

  await scenario("chat is for the two players only, and old apps are asked to update", async () => {
    const own = { "cf-connecting-ip": "203.0.113.21" };
    const made = (await api(base, "POST", "/api/games", { body: { name: "Mia", side: "white", clock: null }, headers: own })).json;
    const joined = (await api(base, "POST", `/api/games/${made.code}/join`, { body: { name: "Noor" }, headers: own })).json;
    const white = live(made.code, made.token);
    const watcher = live(made.code);
    await Promise.all([white.opened, watcher.opened]);
    await watcher.state((game) => game.black.seated, "the watcher's first state");
    const said = await api(base, "POST", `/api/games/${made.code}/action`, { body: { type: "chat", text: "good luck" }, token: joined.token, headers: own });
    assert.equal(said.status, 200, said.text);
    assert.deepEqual(said.json.game.chat.map((line) => line.text), ["good luck"]);
    // The other player gets the line and its notice over the socket.
    await white.state((game) => game.chat.length === 1, "white's state with the chat line");
    await white.notice("chat", "black");
    // Reading by the code alone: the game, without the chat.
    const bare = await api(base, "GET", `/api/games/${made.code}`, { headers: own });
    assert.equal(bare.status, 200);
    assert.deepEqual(bare.json.game.chat, []);
    assert.ok(!bare.text.includes("good luck"));
    // A token for some other game is as good as none; each seat's own token reads the chat.
    const stranger = await api(base, "GET", `/api/games/${made.code}`, { token: "ab".repeat(16), headers: own });
    assert.deepEqual(stranger.json.game.chat, []);
    for (const token of [made.token, joined.token]) {
      const mine = await api(base, "GET", `/api/games/${made.code}`, { token, headers: own });
      assert.deepEqual(mine.json.game.chat.map((line) => line.text), ["good luck"]);
    }
    // The invite page and a third person's failed join don't carry it either.
    assert.ok(!(await api(base, "GET", `/c/${made.code}`, { headers: own })).text.includes("good luck"));
    const third = await api(base, "POST", `/api/games/${made.code}/join`, { body: { name: "Third" }, headers: own });
    assert.equal(third.status, 409);
    assert.ok(!third.text.includes("good luck"));
    // The watcher saw the move of state, but no line and no "chat" notice.
    await api(base, "POST", `/api/games/${made.code}/move`, { body: { uci: "e2e4", ply: 0 }, token: made.token, headers: own });
    await watcher.state((game) => game.moves.length === 1, "the watcher's state after a move");
    for (const message of watcher.messages) {
      assert.ok(!JSON.stringify(message).includes("good luck"), "a watcher was sent the chat");
      assert.ok(!(message && message.type === "notice" && message.kind === "chat"), "a watcher was told of a chat line");
    }

    // No minimum version here, so every app version plays; the unit tests cover the 426.
    const old = await api(base, "GET", `/api/games/${made.code}`, { headers: { ...own, "x-app-platform": "ios", "x-app-version": "0.1" } });
    assert.equal(old.status, 200);
  });

  await scenario("the rate limits work in local dev too", async () => {
    let limited = null;
    for (let i = 0; i < 45 && !limited; i += 1) {
      const answer = await api(base, "POST", "/api/games", { body: { name: "Flood" } });
      if (answer.status === 429) limited = answer;
      else assert.equal(answer.status, 201, answer.text);
    }
    assert.ok(limited, "no 429 after 45 new games");
    assert.equal(limited.json.error, "rate_limited");
    assert.equal(limited.headers.get("retry-after"), "60");
  });
} finally {
  for (const socket of sockets) socket.close();
  if (failures > 0) {
    console.log("\n--- wrangler dev log (last lines) ---");
    console.log(server.log.slice(-80).join("\n"));
  }
  server.stop();
}

console.log(failures === 0 ? "\nAll integration scenarios passed." : `\n${failures} integration scenario(s) failed.`);
process.exit(failures === 0 ? 0 : 1);
