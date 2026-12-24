import assert from "node:assert/strict";
import { registerHooks } from "node:module";
import { afterEach, beforeEach, mock, test } from "node:test";
import { handleRequest } from "../src/router.js";

// Who a phone alert goes to hangs on what the lobby and a game remember of the other phone, so
// these tests run the real rooms. Node has no Durable Objects: a bare class stands in for them.
registerHooks({
  resolve(specifier, context, next) {
    if (specifier !== "cloudflare:workers") return next(specifier, context);
    const source = "export class DurableObject { constructor(ctx, env) { this.ctx = ctx; this.env = env; } }";
    return { url: `data:text/javascript,${encodeURIComponent(source)}`, shortCircuit: true };
  },
});
globalThis.WebSocketRequestResponsePair ??= class {};
const { GameRoom } = await import("../src/room.js");
const { Lobby } = await import("../src/lobbyroom.js");

const SECOND = 1000;
const MINUTE = 60 * SECOND;
const ANN = "a".repeat(32);
const SAM = "b".repeat(32);

/** What Cloudflare gives a room, held in memory. */
function context() {
  const kept = new Map();
  const sockets = [];
  return {
    sockets,
    loaded: null,
    storage: {
      get: async (key) => structuredClone(kept.get(key)),
      put: async (key, value) => {
        for (const [name, one] of Object.entries(typeof key === "object" ? key : { [key]: value })) kept.set(name, structuredClone(one));
      },
      delete: async (keys) => [keys].flat().forEach((key) => kept.delete(key)),
      getAlarm: async () => null,
      setAlarm: async () => {},
      deleteAlarm: async () => {},
    },
    blockConcurrencyWhile(load) {
      this.loaded = load();
    },
    setWebSocketAutoResponse() {},
    getWebSockets: (seat) => sockets.filter((ws) => !seat || ws.seat === seat),
    getWebSocketAutoResponseTimestamp: (ws) => (ws.pinged ? new Date(ws.pinged) : null),
  };
}

/** The server with its real lobby and games. The Directory only writes down the alerts it is asked to send. */
function server() {
  const alerts = [];
  const env = {};
  const rooms = (Room) => {
    const all = new Map();
    return {
      idFromName: (name) => name,
      get(name) {
        if (all.has(name)) return all.get(name);
        const ctx = context();
        const room = new Room(ctx, env);
        // As on Cloudflare, no call is handled before the room has loaded what it kept.
        all.set(name, new Proxy(room, {
          get: (target, key) => (typeof target[key] === "function" ? async (...args) => { await ctx.loaded; return target[key](...args); } : target[key]),
        }));
        return all.get(name);
      },
    };
  };
  env.GAMES = rooms(GameRoom);
  env.LOBBY = rooms(Lobby);
  env.DIRECTORY = {
    idFromName: (name) => name,
    get: () => ({
      notify: async ({ kind, code, alert }) => alerts.push({ kind, code, title: alert.title }),
      blockedWith: async () => [],
    }),
  };
  const post = async (path, body, token) => {
    const headers = { "cf-connecting-ip": "203.0.113.7", ...(token ? { authorization: `Bearer ${token}` } : {}) };
    const response = await handleRequest(new Request(`https://play.example${path}`, { method: "POST", headers, body: JSON.stringify(body) }), env);
    return response.json();
  };
  return { env, alerts, post };
}

beforeEach(() => mock.timers.enable({ apis: ["Date"], now: Date.UTC(2026, 11, 23, 12) }));
afterEach(() => mock.timers.reset());

test("a player who left the lobby hears that their daily game has begun", async () => {
  const { alerts, post } = server();
  const waiting = await post("/api/lobby/seeks", { name: "Ann", player: ANN, clock: null, days: 3 });
  // Ann closes the app. Later that day Sam looks for the same kind of game.
  mock.timers.tick(10 * MINUTE);
  const { match } = await post("/api/lobby/seeks", { name: "Sam", player: SAM, clock: null, days: 3 });
  assert.deepEqual(alerts, [{ kind: "accepted", code: match.code, title: "Sam accepted" }]);
  // The alert's tap asks for the seat that waited for Ann.
  const found = await post(`/api/lobby/seeks/${waiting.seek.id}`, {}, waiting.token);
  assert.equal(found.match.code, match.code);
  assert.notEqual(found.match.seat, match.seat);
});

test("a player still in the lobby sees their game there, without an alert", async () => {
  const { alerts, post } = server();
  const waiting = await post("/api/lobby/seeks", { name: "Ann", player: ANN, clock: null, days: 3 });
  mock.timers.tick(10 * MINUTE);
  await post(`/api/lobby/seeks/${waiting.seek.id}`, {}, waiting.token);
  mock.timers.tick(3 * SECOND);
  const { match } = await post("/api/lobby/seeks", { name: "Sam", player: SAM, clock: null, days: 3 });
  assert.ok(match);
  assert.deepEqual(alerts, []);
});

test("a phone put away hears of the next move, though its socket is still open", async () => {
  const { env, alerts, post } = server();
  const ann = await post("/api/games", { name: "Ann", side: "white", clock: null, days: 3, player: ANN });
  const sam = await post(`/api/games/${ann.code}/join`, { name: "Sam", player: SAM });
  const move = async (uci, ply, player) => (await post(`/api/games/${ann.code}/move`, { uci, ply }, player.token)).game;
  const told = () => alerts.filter((alert) => alert.kind === "move" && alert.title.includes("Ann")).length;

  // Sam has the board open, and it says "ping" every 20 seconds.
  const openedAt = Date.now();
  const phone = { seat: "black", readyState: 1, pinged: null, send() {}, deserializeAttachment: () => ({ seat: "black", openedAt }) };
  env.GAMES.get(ann.code).ctx.sockets.push(phone);
  assert.equal((await move("e2e4", 0, ann)).black.online, true);
  await move("e7e5", 1, sam);
  mock.timers.tick(5 * MINUTE);
  phone.pinged = Date.now() - 20 * SECOND;
  assert.equal((await move("g1f3", 2, ann)).black.online, true);
  await move("b8c6", 3, sam);
  assert.equal(told(), 0, "Sam is looking");

  // Sam locks the phone: the pings stop, the socket stays.
  mock.timers.tick(MINUTE);
  assert.equal((await move("f1b5", 4, ann)).black.online, false);
  assert.equal(told(), 1);
});
