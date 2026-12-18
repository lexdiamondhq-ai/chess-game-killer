// The rules of a friend game, with nothing Cloudflare-specific in them:
// creating and joining a game, moves, clocks, draw offers, presence, reports,
// results, expiry and rematches. Leaving never costs anything: in a timed game
// the clock just keeps running.
//
// A game is a plain object, the "record", which the game room (room.js)
// saves as it is. The functions here change the record in place and report
// what happened in an "outcome":
//   { ok, changed, notices, error?, message?, seat?, rematchReady? }
// - changed: the record changed and must be saved (true even for some
//   refusals: a move that arrives after the flag fell ends the game on time).
// - notices: moments to tell the other side about ({ kind, seat, at }).
// Every function takes the time as an argument (`now`, ms since the epoch),
// so tests can play through days of a game in milliseconds.
//
// view() turns a record into the GameState that players see (PROTOCOL.md).
// The record also holds the hashes of the seat tokens; view() leaves them out.

import { Chess, DEFAULT_POSITION } from "../public/vendor/chess.js";
import { cleanChat, cleanName, DEFAULT_NAME } from "./util.js";

export const SEATS = ["white", "black"];
export const SIDES = ["white", "black", "random"];
export const ACTIONS = [
  "resign",
  "abort",
  "cancel",
  "offer_draw",
  "accept_draw",
  "decline_draw",
  "rematch",
  "away",
  "back",
  "screenshot",
  "recording",
  "claim_win", // retired: leaving no longer loses a game; older apps get cannot_claim
  "report_name",
  "report_cheating",
  "report_chat",
  "block",
  "unblock",
  "react_nice",
  "react_whoa",
  "react_hmm",
  "react_gg",
  "chat",
];

/** The quick bubbles a player can send the other side (react_<kind>). */
export const REACTIONS = ["nice", "whoa", "hmm", "gg"];
/** A player's bubbles are at least this far apart, so they can't be sent in a flood. */
export const REACTION_GAP_MS = 1500;
/** A player's chat lines are at least this far apart. */
export const CHAT_GAP_MS = 700;
/** The newest chat lines a game keeps. */
export const CHAT_KEEP = 60;

/** The reports a player can make about the other side, by action type. */
export const REPORTS = { report_name: "name", report_cheating: "cheating", report_chat: "chat" };
/** The newest chat lines that go along with a report. */
export const REPORT_CHAT_LINES = 20;

const DAY = 24 * 60 * 60 * 1000;
/** A game nobody joins expires after 7 days. */
export const WAITING_EXPIRY_MS = 7 * DAY;
/** A game with no move for 30 days expires. */
export const IDLE_EXPIRY_MS = 30 * DAY;
/**
 * A game paired in the online lobby is called off when the side to move has
 * not made its first move in time: a minute each for White's first move and
 * for Black's in a live game, a day each in a daily one. Friends' games (and
 * rematches) are left alone: a friend sent a link may take a while to open it.
 */
export const FIRST_MOVE_LIVE_MS = 60 * 1000;
export const FIRST_MOVE_DAILY_MS = DAY;
/** result.detail of a game called off because a first move never came. */
export const NO_FIRST_MOVE = "no_first_move";
/** A finished game is deleted 30 days after it ended. */
export const KEEP_FINISHED_MS = 30 * DAY;

export const MAX_CLOCK_SECONDS = 3600;
/** Daily games: the days each side has for every move. */
export const DAYS_PER_MOVE = [1, 2, 3, 5, 7];

/**
 * Checks the days per move of a daily game: null (or left out) for none, otherwise one of DAYS_PER_MOVE.
 */
export function parseDays(days) {
  if (days === null || days === undefined) return { ok: true, days: null };
  if (!DAYS_PER_MOVE.includes(days)) return invalid(`"days" must be null or one of ${DAYS_PER_MOVE.join(", ")}.`);
  return { ok: true, days };
}
export const MAX_INCREMENT_SECONDS = 60;

const UCI_PATTERN = /^[a-h][1-8][a-h][1-8][qrbn]?$/;

export function other(seat) {
  return seat === "white" ? "black" : "white";
}

/** "waiting" (only the creator is seated), "active" (both seated, not over) or "over". */
export function statusOf(game) {
  if (game.result) return "over";
  return game.white && game.black ? "active" : "waiting";
}

/** The side to move in the current position. */
export function turnOf(game) {
  return game.fen.split(" ")[1] === "b" ? "black" : "white";
}

/** Which seat a token (by its hash) holds, or null. */
export function seatForToken(game, tokenHash) {
  if (!tokenHash) return null;
  for (const seat of SEATS) {
    if (game[seat] && game[seat].tokenHash === tokenHash) return seat;
  }
  return null;
}

// ---------------------------------------------------------------------------
// Creating a game

function invalid(message) {
  return { ok: false, error: "bad_request", message };
}

/**
 * Checks a clock from a request: null (or left out) for no clock, otherwise
 * whole seconds { initial, increment } with initial from minClockSeconds to
 * 3600 and increment from 0 to 60 (0 when left out).
 */
export function parseClock(clock, minClockSeconds = 60) {
  if (clock === null || clock === undefined) return { ok: true, clock: null };
  if (typeof clock !== "object" || Array.isArray(clock)) {
    return invalid('"clock" must be null or { "initial": seconds, "increment": seconds }.');
  }
  const { initial } = clock;
  const increment = clock.increment ?? 0;
  if (!Number.isInteger(initial) || initial < minClockSeconds || initial > MAX_CLOCK_SECONDS) {
    return invalid(`The clock must start with a whole number of seconds from ${minClockSeconds} to ${MAX_CLOCK_SECONDS}.`);
  }
  if (!Number.isInteger(increment) || increment < 0 || increment > MAX_INCREMENT_SECONDS) {
    return invalid(`The increment must be a whole number of seconds from 0 to ${MAX_INCREMENT_SECONDS}.`);
  }
  return { ok: true, clock: { initial, increment } };
}

/** Checks the body of POST /api/games. Returns { ok: true, value: { name, side, clock } } or an error. */
export function parseCreateInput(body, { minClockSeconds = 60 } = {}) {
  const input = body ?? {};
  const name = input.name ?? null;
  if (name !== null && typeof name !== "string") return invalid('"name" must be text.');
  const side = input.side ?? "random";
  if (!SIDES.includes(side)) return invalid('"side" must be "white", "black" or "random".');
  // Days per move (a daily game) instead of a clock.
  const days = parseDays(input.days);
  if (!days.ok) return days;
  const clock = days.days ? { ok: true, clock: null } : parseClock(input.clock, minClockSeconds);
  if (!clock.ok) return clock;
  return {
    ok: true,
    value: { name: cleanName(name), side, clock: clock.clock, days: days.days, look: cleanLook(input.look), portrait: cleanPortrait(input.portrait) },
  };
}

/**
 * The creator's board look in the app ("gilded", "classic", ...), shown to the friend in the
 * browser. Only a short lowercase word is kept; anything else (or an older app sending none)
 * is null, and the browser shows the app's default look.
 */
export function cleanLook(value) {
  return typeof value === "string" && /^[a-z]{2,20}$/.test(value) ? value : null;
}

/**
 * The player's portrait from the app's Vault (Alex's pick A, 2026-12-10): only the name of a
 * picture every app already has travels, never a photo, so there is nothing to check. Anything
 * not in the Vault (or an older app sending none) is null, and the other side shows an initial.
 */
export const PORTRAITS = ["wolf", "dragonqueen", "sellsword", "shieldmaiden", "stone", "porcelain", "sovereign", "jade", "crystal", "pearl"];

export function cleanPortrait(value) {
  return typeof value === "string" && PORTRAITS.includes(value) ? value : null;
}

function randomSide() {
  return crypto.getRandomValues(new Uint8Array(1))[0] & 1 ? "black" : "white";
}

/** A seat. `player` is the hash of the app's player key, kept only to send that seat phone alerts (push.js); never shown. */
function newSeat(name, tokenHash, player = null, portrait = null) {
  const seat = { name: cleanName(name), tokenHash, away: null, screenshots: 0, recordings: 0 };
  if (player) seat.player = player;
  const clean = cleanPortrait(portrait);
  if (clean) seat.portrait = clean;
  return seat;
}

/**
 * A new game with its creator seated. A "random" side is settled here, once,
 * so the creator knows their color from the start. pickSide is for tests.
 */
export function createGame({ code, name, side = "random", clock = null, days = null, look = null, portrait = null, tokenHash, playerHash = null, now, pickSide = randomSide }) {
  const seat = side === "white" || side === "black" ? side : pickSide();
  const game = {
    v: 1,
    code,
    createdAt: now,
    updatedAt: now,
    clock: clock ? { initial: clock.initial, increment: clock.increment } : null,
    // A daily game: no clock, but each move must come within this many days.
    days: clock ? null : days ?? null,
    creator: seat,
    look: cleanLook(look),
    white: null,
    black: null,
    moves: [],
    san: [],
    fen: DEFAULT_POSITION,
    positions: [positionKey(DEFAULT_POSITION)], // for the repetition rule; see move()
    // Each side's time left in ms. For the side whose clock runs (`running`),
    // it is the time left as of `since`, the moment that clock started.
    remaining: clock ? { white: clock.initial * 1000, black: clock.initial * 1000 } : null,
    running: null,
    since: null,
    drawOffer: null,
    rematch: null,
    result: null,
    joinedAt: null, // when the second player sat down
    lastMoveAt: null, // the last move, or the join; a game idle for 30 days expires
    endedAt: null,
  };
  game[seat] = newSeat(name, tokenHash, playerHash, portrait);
  return game;
}

/**
 * A game paired in the online lobby (lobby.js): both players seated from the
 * start, so it is active at once. `rated` holds each side's player (by the
 * hash of their key) and rating as the game began; the room reports the result
 * to the lobby, which keeps the ratings. A game with no clock isn't rated.
 * White counts as the creator.
 */
export function createPairedGame({ code, white, black, clock, days = null, look = null, rated, now }) {
  const game = createGame({
    code, name: white.name, side: "white", clock, days, look, portrait: white.portrait ?? null,
    tokenHash: white.tokenHash, playerHash: white.player ?? null, now,
  });
  game.black = newSeat(black.name, black.tokenHash, black.player ?? null, black.portrait ?? null);
  game.joinedAt = now;
  game.lastMoveAt = now;
  game.online = true;
  // Two strangers: a first move that never comes calls the game off (firstMoveDeadline).
  game.firstMoveWait = true;
  // Games with no clock and no days per move are just for fun: not rated.
  if (clock || game.days) {
    game.rated = {
      white: { player: rated.white.player, rating: rated.white.rating, games: rated.white.games },
      black: { player: rated.black.player, rating: rated.black.rating, games: rated.black.games },
      reported: false,
      after: null,
    };
  }
  return game;
}

/** True once a rated game has ended in a way that counts and the lobby hasn't been told yet. */
export function needsRatingReport(game) {
  return Boolean(game.rated && game.result && !game.rated.reported && !["aborted", "cancelled", "expired"].includes(game.result.reason));
}

/** White's score for the lobby's ratings: 1, 0.5 or 0. */
export function whiteScore(game) {
  if (!game.result) return null;
  if (game.result.winner === "white") return 1;
  if (game.result.winner === "black") return 0;
  return 0.5;
}

/** Notes the ratings after the game, as the lobby worked them out: { white: { rating, games }, black: {...} }. */
export function setRatingsAfter(game, after, now) {
  const out = blank();
  if (!game.rated || !after || !after.white || !after.black) return out;
  game.rated.after = {
    white: { rating: after.white.rating, games: after.white.games },
    black: { rating: after.black.rating, games: after.black.games },
  };
  touch(game, out, now);
  return out;
}

/**
 * The record for a rematch: the same players and clock with the colors
 * swapped, both already seated, and each player's token (by its hash) now
 * holding their new seat. The original creator stays the creator.
 */
export function rematchRecord(game, code, now) {
  const next = createGame({
    code,
    name: game.black.name,
    side: "white",
    clock: game.clock,
    days: game.days ?? null,
    look: game.look,
    portrait: game.black.portrait ?? null,
    tokenHash: game.black.tokenHash,
    playerHash: game.black.player ?? null,
    now,
  });
  next.black = newSeat(game.white.name, game.white.tokenHash, game.white.player ?? null, game.white.portrait ?? null);
  next.creator = other(game.creator);
  next.joinedAt = now;
  next.lastMoveAt = now;
  // So a player who had closed the old game can find the new one from its code (the app joins with the old token).
  next.rematchOf = game.code;
  if (game.online) next.online = true;
  if (game.rated) {
    // A rematch of a rated game is rated too, from each player's newest rating.
    const latest = (seat) => ({ player: game.rated[seat].player, ...(game.rated.after ? game.rated.after[seat] : { rating: game.rated[seat].rating, games: game.rated[seat].games }) });
    next.rated = { white: latest("black"), black: latest("white"), reported: false, after: null };
  }
  return next;
}

/** Records the code of the rematch once it has been made, so both players can switch to it. */
export function setRematchCode(game, code, now) {
  const out = blank();
  game.rematch = { by: game.rematch ? game.rematch.by : null, code };
  touch(game, out, now);
  return out;
}

// ---------------------------------------------------------------------------
// Outcomes

function blank() {
  return { ok: true, changed: false, notices: [] };
}

/** Starts an outcome, first applying anything that has happened by `now` (a flag fall or expiry). */
function begin(game, now) {
  const out = blank();
  catchUp(game, now, out);
  return out;
}

function fail(out, error, message) {
  out.ok = false;
  out.error = error;
  out.message = message;
  return out;
}

function touch(game, out, now) {
  out.changed = true;
  game.updatedAt = now;
}

function notify(out, kind, seat, at) {
  out.notices.push({ kind, seat, at });
}

const GAME_OVER = "This game is over.";
const NOT_JOINED = "Your friend hasn't joined yet.";

// ---------------------------------------------------------------------------
// Time: flags and expiry
//
// Leaving never ends a game and never lets the other side claim it: a player
// who leaves a timed game just spends their own clock, which ends the game
// when their flag falls.

/** Applies whatever has happened by `now`. Used by every request and by the room's alarm. */
export function tick(game, now) {
  return begin(game, now);
}

function catchUp(game, now, out) {
  const event = nextEvent(game);
  if (event && event.at <= now) {
    finish(game, event.winner, event.reason, event.at, event.detail);
    touch(game, out, now);
  }
}

/**
 * The next thing that will end this game on its own, if nothing else happens
 * first: { at, winner, reason }, or null once the game is over.
 */
function nextEvent(game) {
  if (game.result) return null;
  if (statusOf(game) === "waiting") {
    return { at: game.createdAt + WAITING_EXPIRY_MS, winner: null, reason: "expired" };
  }
  const events = [];
  if (game.running) {
    // The running side's flag falls when its time is used up.
    const loser = game.running;
    const winner = other(loser);
    const at = game.since + game.remaining[loser];
    events.push(
      hasMatingMaterial(game.fen, winner)
        ? { at, winner, reason: "timeout" }
        : { at, winner: null, reason: "timeout_insufficient" },
    );
  }
  const deadline = moveDeadline(game);
  if (deadline !== null) {
    // A daily game: the side to move runs out of days. Before both sides have
    // moved that just calls the game off, like an abort.
    const loser = turnOf(game);
    const winner = other(loser);
    if (game.moves.length < 2) events.push({ at: deadline, winner: null, reason: "aborted", detail: NO_FIRST_MOVE });
    else if (hasMatingMaterial(game.fen, winner)) events.push({ at: deadline, winner, reason: "timeout" });
    else events.push({ at: deadline, winner: null, reason: "timeout_insufficient" });
  }
  const firstMove = firstMoveDeadline(game);
  // A lobby game whose first move never came: called off, like an abort, and it counts for nothing.
  if (firstMove !== null) events.push({ at: firstMove, winner: null, reason: "aborted", detail: NO_FIRST_MOVE });
  events.push({ at: (game.lastMoveAt ?? game.createdAt) + IDLE_EXPIRY_MS, winner: null, reason: "expired" });
  // The earliest wins; on a tie the first listed (a flag beats expiry).
  return events.reduce((first, event) => (event.at < first.at ? event : first));
}

/**
 * In a daily game under way, when the side to move runs out of days (ms): their days
 * count from the last move (or from when the game began). Null otherwise.
 */
export function moveDeadline(game) {
  if (!game.days || game.result || statusOf(game) !== "active") return null;
  // A lobby game's two first moves each have a day at most (firstMoveDeadline).
  const first = firstMoveDeadline(game);
  const due = (game.lastMoveAt ?? game.joinedAt ?? game.createdAt) + game.days * DAY;
  return first === null ? due : Math.min(first, due);
}

/**
 * In a game paired in the lobby, when the side to move must have made its
 * first move (ms): White's counts from the pairing, Black's from White's
 * move. Null once both sides have moved, and in every other game.
 */
export function firstMoveDeadline(game) {
  if (!game.firstMoveWait || game.result || statusOf(game) !== "active" || game.moves.length >= 2) return null;
  return (game.lastMoveAt ?? game.joinedAt ?? game.createdAt) + (game.days ? FIRST_MOVE_DAILY_MS : FIRST_MOVE_LIVE_MS);
}

/**
 * When the room's alarm should next go off: the next flag fall or expiry, or for a finished game the moment it is deleted (keepMs after it
 * ended; tests shorten that).
 */
export function nextDeadline(game, keepMs = KEEP_FINISHED_MS) {
  if (game.result) return game.endedAt + keepMs;
  return nextEvent(game).at;
}

/** True once a finished game has been kept long enough (30 days) and should be deleted. */
export function shouldDelete(game, now, keepMs = KEEP_FINISHED_MS) {
  return game.result !== null && now >= game.endedAt + keepMs;
}

/** Ends the game at time `at`: stops the clock (charging the running side up to `at`) and sets the result. */
function finish(game, winner, reason, at, detail = null) {
  if (game.running) {
    const used = Math.max(0, at - game.since);
    game.remaining[game.running] = Math.max(0, game.remaining[game.running] - used);
  }
  game.running = null;
  game.since = null;
  game.drawOffer = null;
  game.result = { winner, reason };
  // Why, when the reason alone doesn't say (older apps read only the reason).
  if (detail) game.result.detail = detail;
  game.endedAt = at;
}

/**
 * Whether `seat` still has pieces that could ever give mate (with the other
 * side's help), the test for a draw when the other side's flag falls. The
 * same rule as Lichess:
 * - a lone king can't mate;
 * - one knight can't mate a side that has only queens left (no piece of
 *   theirs could block their own king in), but can mate anything else;
 * - bishops all on one color can't mate unless the other side has a knight
 *   or a pawn, or a bishop on the other color, that could block.
 */
export function hasMatingMaterial(fen, seat) {
  const mine = { p: 0, n: 0, b: 0, r: 0, q: 0 };
  const theirs = { p: 0, n: 0, b: 0, r: 0, q: 0 };
  const bishopSquareColors = new Set();
  const rows = fen.split(" ")[0].split("/");
  rows.forEach((row, index) => {
    const rank = 7 - index;
    let file = 0;
    for (const symbol of row) {
      if (symbol >= "1" && symbol <= "8") {
        file += Number(symbol);
        continue;
      }
      const type = symbol.toLowerCase();
      if (type !== "k") {
        const isWhite = symbol !== type;
        (isWhite === (seat === "white") ? mine : theirs)[type] += 1;
        if (type === "b") bishopSquareColors.add((file + rank) % 2);
      }
      file += 1;
    }
  });
  if (mine.p || mine.r || mine.q) return true;
  if (mine.n === 0 && mine.b === 0) return false;
  if (mine.b === 0) return mine.n >= 2 || theirs.p + theirs.n + theirs.b + theirs.r > 0;
  if (mine.n === 0) return bishopSquareColors.size === 2 || theirs.n + theirs.p > 0;
  return true;
}

// ---------------------------------------------------------------------------
// Joining

/** Seats a second player. The caller makes their token; only its hash is kept. */
export function join(game, { name, tokenHash, playerHash = null, portrait = null }, now) {
  const out = begin(game, now);
  if (game.result) return fail(out, "game_over", GAME_OVER);
  const seat = !game.white ? "white" : !game.black ? "black" : null;
  if (!seat) return fail(out, "seat_taken", "Both seats are taken. You can still watch.");
  game[seat] = newSeat(name, tokenHash, playerHash, portrait);
  game.joinedAt = now;
  game.lastMoveAt = now;
  touch(game, out, now);
  notify(out, "joined", seat, now);
  out.seat = seat;
  return out;
}

// ---------------------------------------------------------------------------
// Moves

// A move is checked on a board loaded from the position the record holds
// (game.fen), so it costs the same in move 5 as in move 150. Replaying the
// whole game instead would take tens of milliseconds of CPU in a long game.
//
// A board loaded that way doesn't know the positions that came before, so
// chess.js can't spot a threefold repetition by itself. The record keeps
// them instead, in `positions`: one key for each position since the last
// capture or pawn move, the current one included. No earlier position can
// come back after one of those, and the fifty-move rule ends the game after
// 100 half-moves without one, so the list never holds more than 101 keys.

/**
 * What makes two positions the same for the repetition rule: the pieces,
 * the side to move, the castling rights and the en passant square. These are
 * the first four fields of a FEN. chess.js writes the en passant square only
 * when an en passant capture is really possible, which is what the rules of
 * chess ask for. The move counters at the end of the FEN don't count.
 */
export function positionKey(fen) {
  return fen.split(" ", 4).join(" ");
}

/** The FEN's halfmove clock: half-moves since the last capture or pawn move. */
function halfmoveClock(fen) {
  return Number(fen.split(" ")[4]);
}

/**
 * The legal move a UCI string means in this position, as chess.js wants it,
 * or null. A promotion with no letter becomes a queen; a letter on a move
 * that isn't a promotion makes it illegal. Castling written as the king
 * taking its own rook (e1h1), as some programs do, means castling.
 */
function findMove(chess, uci) {
  const from = uci.slice(0, 2);
  const to = uci.slice(2, 4);
  const promotion = uci[4];
  const legal = chess.moves({ square: from, verbose: true });
  let matches = legal.filter((move) => move.to === to);
  if (matches.length === 0 && to[1] === from[1] && (to[0] === "h" || to[0] === "a")) {
    const flag = to[0] === "h" ? "k" : "q";
    matches = legal.filter((move) => move.piece === "k" && move.flags.includes(flag));
  }
  if (matches.length === 0) return null;
  if (matches[0].promotion) {
    const wanted = promotion ?? "q";
    const match = matches.find((move) => move.promotion === wanted);
    return match ? { from, to: match.to, promotion: wanted } : null;
  }
  return promotion ? null : { from, to: matches[0].to };
}

/** How the position ends the game, if it does, after `mover` moved. */
function positionResult(game, chess, mover) {
  if (chess.isCheckmate()) return { winner: mover, reason: "checkmate" };
  if (chess.isStalemate()) return { winner: null, reason: "stalemate" };
  if (chess.isInsufficientMaterial()) return { winner: null, reason: "insufficient" };
  const key = game.positions.at(-1);
  if (game.positions.filter((seen) => seen === key).length >= 3) return { winner: null, reason: "repetition" };
  if (chess.isDrawByFiftyMoves()) return { winner: null, reason: "fifty_moves" };
  return null;
}

/**
 * Plays a move for `seat`. `uci` is the move ("e2e4", "e7e8q") and `ply` the
 * number of half-moves the player believes were already played; if the game
 * has moved on, the move is refused as stale so the player can catch up.
 */
export function move(game, seat, { uci, ply } = {}, now) {
  const out = begin(game, now);
  const text = typeof uci === "string" ? uci.trim().toLowerCase() : "";
  if (!UCI_PATTERN.test(text)) return fail(out, "bad_request", 'Send the move as "uci", like "e2e4" or "e7e8q".');
  if (!Number.isInteger(ply) || ply < 0) return fail(out, "bad_request", 'Send "ply", the number of half-moves already played.');
  if (game.result) return fail(out, "game_over", GAME_OVER);
  if (statusOf(game) === "waiting") return fail(out, "not_your_turn", NOT_JOINED);
  if (ply !== game.moves.length) return fail(out, "stale", "The game has moved on. Here is where it stands.");
  if (turnOf(game) !== seat) return fail(out, "not_your_turn", "It's not your turn.");

  const chess = new Chess(game.fen);
  const choice = findMove(chess, text);
  if (!choice) return fail(out, "illegal_move", "That move isn't allowed in this position.");
  const played = chess.move(choice);
  game.moves.push(played.from + played.to + (played.promotion ?? ""));
  game.san.push(played.san);
  game.fen = chess.fen();
  const key = positionKey(game.fen);
  if (halfmoveClock(game.fen) === 0) {
    game.positions = [key]; // a capture or pawn move: nothing before can come back
  } else {
    // (`??=` only for a record saved before `positions` was kept: it counts from here.)
    (game.positions ??= []).push(key);
  }

  // Each side's first move is free. From then on the mover pays for the
  // time since their clock started and earns the increment.
  if (game.clock && ply >= 2) {
    game.remaining[seat] += game.clock.increment * 1000 - (now - game.since);
    game.since = now;
  }
  game.lastMoveAt = now;
  // A draw offer lapses when the side it was made to moves instead of answering.
  if (game.drawOffer === other(seat)) game.drawOffer = null;
  // Someone who moves is plainly here.
  if (game[seat].away !== null) {
    game[seat].away = null;
    notify(out, "back", seat, now);
  }
  touch(game, out, now);

  const ending = positionResult(game, chess, seat);
  if (ending) {
    finish(game, ending.winner, ending.reason, now);
  } else if (game.clock && game.moves.length >= 2) {
    game.running = other(seat);
    game.since = now;
  }
  return out;
}

// ---------------------------------------------------------------------------
// Actions

/** Marks a seat away (its app went to the background or its last socket closed) or back. */
export function setAway(game, seat, away, now) {
  const out = begin(game, now);
  const player = game[seat];
  if (!player) return out;
  if (away && player.away === null) {
    player.away = now;
    touch(game, out, now);
    notify(out, "away", seat, now);
  } else if (!away && player.away !== null) {
    player.away = null;
    touch(game, out, now);
    notify(out, "back", seat, now);
  }
  return out;
}

/** Applies one of the action types in PROTOCOL.md for `seat`. */
export function act(game, seat, type, now, extra = {}) {
  if (type === "away" || type === "back") return setAway(game, seat, type === "away", now);
  const out = begin(game, now);
  const status = statusOf(game);
  switch (type) {
    case "screenshot":
    case "recording": {
      // Only a game in progress is reported. A screenshot of the waiting
      // screen (to send the code) or of a finished game is nobody's business.
      if (status !== "active") return out;
      game[seat][type === "screenshot" ? "screenshots" : "recordings"] += 1;
      touch(game, out, now);
      notify(out, type, seat, now);
      return out;
    }
    case "react_nice":
    case "react_whoa":
    case "react_hmm":
    case "react_gg":
      return react(game, seat, type.slice("react_".length), now, out);
    case "chat":
      return chat(game, seat, extra.text, now, out);
    case "rematch":
      return askForRematch(game, seat, now, out);
    case "claim_win":
      return fail(out, "cannot_claim", "Leaving doesn't end a game. Your friend's clock keeps running.");
    case "report_name":
    case "report_cheating":
    case "report_chat":
      return report(game, seat, REPORTS[type], now, out);
    case "block":
    case "unblock":
      return setBlock(game, seat, type === "block", now, out);
    case "cancel":
      if (status === "over") return fail(out, "game_over", GAME_OVER);
      if (status === "active") return fail(out, "bad_request", "Your friend has already joined. You can abort or resign instead.");
      finish(game, null, "cancelled", now);
      touch(game, out, now);
      return out;
    case "abort":
    case "resign":
      if (status === "over") return fail(out, "game_over", GAME_OVER);
      if (status === "waiting") {
        // Nobody else is here yet: stopping now withdraws the challenge.
        finish(game, null, "cancelled", now);
      } else if (game.moves.length < 2 || (type === "abort" && endsAnyTime(game))) {
        finish(game, null, "aborted", now);
      } else if (type === "abort") {
        return fail(out, "bad_request", "Both sides have moved, so the game can't be aborted. You can resign.");
      } else {
        finish(game, other(seat), "resign", now);
      }
      touch(game, out, now);
      return out;
    case "offer_draw":
      if (status === "over") return fail(out, "game_over", GAME_OVER);
      if (status === "waiting") return fail(out, "bad_request", NOT_JOINED);
      if (game.drawOffer === other(seat)) {
        // Both sides want a draw.
        finish(game, null, "agreement", now);
        touch(game, out, now);
        return out;
      }
      if (game.drawOffer === seat) return out;
      game.drawOffer = seat;
      touch(game, out, now);
      notify(out, "draw_offer", seat, now);
      return out;
    case "accept_draw":
      if (status === "over") return fail(out, "game_over", GAME_OVER);
      if (game.drawOffer !== other(seat)) return fail(out, "bad_request", "There's no draw offer to accept.");
      finish(game, null, "agreement", now);
      touch(game, out, now);
      return out;
    case "decline_draw":
      if (status === "over") return fail(out, "game_over", GAME_OVER);
      // Nothing to decline (the offer may have lapsed): that's fine.
      if (game.drawOffer !== other(seat)) return out;
      game.drawOffer = null;
      touch(game, out, now);
      notify(out, "draw_declined", seat, now);
      return out;
    default:
      return fail(out, "bad_request", "Unknown action.");
  }
}

/** An online game with no clock (and no days per move) is just for fun: either side may end it with no result at any time. */
export function endsAnyTime(game) {
  return isOnline(game) && game.clock === null && !game.days;
}

/** Paired in the online lobby (games from before `online` was kept are the rated ones). */
export function isOnline(game) {
  return Boolean(game.online || game.rated);
}

/**
 * `seat` sends the other side a quick bubble (REACTIONS), during the game or after it.
 * Only the latest one is kept, in the seat's `reaction`; one sooner than REACTION_GAP_MS
 * after the last is dropped quietly.
 */
function react(game, seat, kind, now, out) {
  if (!REACTIONS.includes(kind)) return fail(out, "bad_request", "Unknown action.");
  const player = game[seat];
  if (!player || !game[other(seat)]) return fail(out, "bad_request", NOT_JOINED);
  if (isBlockedBy(game, seat)) return out; // blocked: nothing reaches the other side, and nothing says so
  if (player.reaction && now - player.reaction.at < REACTION_GAP_MS) return out;
  player.reaction = { kind, at: now };
  touch(game, out, now);
  notify(out, "reaction", seat, now);
  return out;
}

/**
 * `seat` says something to the other side, during the game or after it. The line is tidied and
 * starred (cleanChat); the game keeps the newest CHAT_KEEP lines. A line sooner than CHAT_GAP_MS
 * after the last one from the same seat is refused.
 */
function chat(game, seat, input, now, out) {
  if (!game[seat] || !game[other(seat)]) return fail(out, "bad_request", NOT_JOINED);
  const text = cleanChat(input);
  if (text === null) return fail(out, "bad_chat", "Let's keep it friendly.");
  if (isBlockedBy(game, seat)) return out; // blocked: the line is dropped, and nothing says so
  game.chat ??= [];
  const last = [...game.chat].reverse().find((line) => line.seat === seat);
  if (last && now - last.at < CHAT_GAP_MS) return fail(out, "too_fast", "One moment, then send again.");
  game.chat.push({ seat, text, at: now });
  if (game.chat.length > CHAT_KEEP) game.chat.splice(0, game.chat.length - CHAT_KEEP);
  touch(game, out, now);
  notify(out, "chat", seat, now);
  return out;
}

/**
 * `seat` reports the other player. A name report hides that name at once, in
 * this game and its rematches. Each kind of report counts once per player;
 * the room logs it (out.report) for a person to read.
 */
function report(game, seat, reason, now, out) {
  const them = game[other(seat)];
  if (!them) return fail(out, "bad_request", "Nobody has joined yet, so there's no one to report.");
  game.reports ??= [];
  if (game.reports.some((r) => r.by === seat && r.reason === reason)) return out;
  const entry = { by: seat, reason, at: now, name: them.name, moves: game.moves.length };
  game.reports.push(entry);
  if (reason === "name") them.name = DEFAULT_NAME;
  touch(game, out, now);
  out.report = {
    code: game.code,
    ...entry,
    status: statusOf(game),
    byName: game[seat] ? game[seat].name : null,
    chat: (game.chat ?? []).slice(-REPORT_CHAT_LINES).map((line) => ({ seat: line.seat, text: line.text, at: line.at })),
  };
  return out;
}

/** True when the other side has blocked `seat` in this game. */
function isBlockedBy(game, seat) {
  return Array.isArray(game.blocks) && game.blocks.includes(other(seat));
}

/**
 * `seat` blocks (or unblocks) the other player. In this game their chat lines and bubbles stop
 * arriving and no rematch can be made; the room also tells the Directory (out.block), which keeps
 * the two apart everywhere else. The view never shows it: the blocked side isn't told.
 */
function setBlock(game, seat, on, now, out) {
  if (!game[other(seat)]) return fail(out, "bad_request", "Nobody has joined yet, so there's no one to block.");
  const blocks = new Set(game.blocks ?? []);
  if (on) blocks.add(seat);
  else blocks.delete(seat);
  game.blocks = [...blocks];
  // A rematch on offer between them is withdrawn, unless its game was already made.
  if (on && game.rematch && !game.rematch.code) game.rematch = null;
  touch(game, out, now);
  out.block = { by: seat, on };
  return out;
}

function askForRematch(game, seat, now, out) {
  if (!game.result) return fail(out, "bad_request", "You can ask for a rematch once the game is over.");
  if (!game.white || !game.black) return fail(out, "bad_request", "Nobody joined this game, so there's no one to play a rematch with.");
  if (game.rematch && game.rematch.code) return out; // already made: switch to rematch.code
  if (Array.isArray(game.blocks) && game.blocks.length > 0) return fail(out, "bad_request", "A rematch isn't on offer for this game.");
  if (!game.rematch) {
    game.rematch = { by: seat, code: null };
    touch(game, out, now);
    notify(out, "rematch_offer", seat, now);
    return out;
  }
  if (game.rematch.by === seat) return out; // still waiting for the other side
  // Both sides want a rematch: the room makes the new game.
  out.rematchReady = true;
  return out;
}

// ---------------------------------------------------------------------------
// What players see

function seatView(game, seat, connected) {
  const player = game[seat];
  if (!player) return { name: null, portrait: null, seated: false, online: false, away: null, screenshots: 0, recordings: 0, reaction: null };
  return {
    name: player.name,
    portrait: player.portrait ?? null,
    seated: true,
    online: Boolean(connected) && player.away === null,
    away: player.away,
    screenshots: player.screenshots,
    recordings: player.recordings,
    reaction: player.reaction ? { kind: player.reaction.kind, at: player.reaction.at } : null,
  };
}

/**
 * The GameState in PROTOCOL.md. `connected` says which seats have an open
 * WebSocket right now ({ white, black }); `now` is the server's time. `chat:
 * false` leaves the chat out, for anyone who isn't one of the two players.
 */
export function view(game, now, connected = {}, { chat = true } = {}) {
  return {
    code: game.code,
    status: statusOf(game),
    createdAt: game.createdAt,
    updatedAt: game.updatedAt,
    clock: game.clock ? { initial: game.clock.initial, increment: game.clock.increment } : null,
    days: game.days ?? null,
    deadline: moveDeadline(game),
    firstMoveBy: firstMoveDeadline(game),
    creator: game.creator,
    look: game.look ?? null,
    white: seatView(game, "white", connected.white),
    black: seatView(game, "black", connected.black),
    moves: game.moves.slice(),
    san: game.san.slice(),
    fen: game.fen,
    turn: turnOf(game),
    clocks: game.clock
      ? { white: game.remaining.white, black: game.remaining.black, running: game.running, since: game.since }
      : null,
    drawOffer: game.drawOffer,
    // Chat is for the two players only: anyone reading by the code alone gets none.
    chat: chat ? (game.chat ?? []).map((line) => ({ seat: line.seat, text: line.text, at: line.at })) : [],
    rematch: game.rematch ? { by: game.rematch.by, code: game.rematch.code } : null,
    rematchOf: game.rematchOf ?? null,
    // `detail` is there only when there is one, so a result reads as it always has.
    result: game.result
      ? { winner: game.result.winner, reason: game.result.reason, ...(game.result.detail ? { detail: game.result.detail } : {}) }
      : null,
    online: isOnline(game),
    rated: Boolean(game.rated),
    ratings: game.rated ? { white: ratingView(game.rated, "white"), black: ratingView(game.rated, "black") } : null,
    now,
  };
}

/** One side's rating in a rated game: as it began, and once the lobby has it, after (with the change). Never the player's key. */
function ratingView(rated, seat) {
  const before = rated[seat];
  const after = rated.after ? rated.after[seat] : null;
  return {
    rating: before.rating,
    provisional: before.games < 10,
    after: after ? after.rating : null,
    change: after ? after.rating - before.rating : null,
  };
}

// ---------------------------------------------------------------------------
// Phone alerts (push.js sends them; these say who gets one and when)

/** Notes the player key (by its hash) for a seat that has none yet: a game made before alerts, or from an older app. */
export function setSeatPlayer(game, seat, playerHash, now) {
  const out = blank();
  const player = game[seat];
  if (!player || !playerHash || player.player === playerHash) return out;
  player.player = playerHash;
  touch(game, out, now);
  return out;
}

/**
 * A seated player changed their Vault portrait: the app sends it each time it takes its seat
 * again, so a game started before the change catches up. `undefined` (an older app) leaves it.
 */
export function setSeatPortrait(game, seat, portrait, now) {
  const out = blank();
  const player = game[seat];
  if (!player || portrait === undefined) return out;
  const clean = cleanPortrait(portrait);
  if ((player.portrait ?? null) === clean) return out;
  if (clean) player.portrait = clean;
  else delete player.portrait;
  touch(game, out, now);
  return out;
}

/** The hash of the player key for a seat, or null. */
export function seatPlayer(game, seat) {
  return (game[seat] && game[seat].player) || null;
}

/**
 * In a daily game, when the side to move gets its last call (6 hours before
 * the move is due), or null: none once it was sent for this move, or when the
 * move came in so late there was no time for one.
 */
export function lastCallAt(game, leadMs) {
  const deadline = moveDeadline(game);
  if (deadline === null || game.moves.length < 2) return null;
  if (game.lastCallFor === deadline) return null;
  const at = deadline - leadMs;
  const from = game.lastMoveAt ?? game.joinedAt ?? game.createdAt;
  return at > from ? at : null;
}

/** Marks the last call as sent for the move now due. */
export function markLastCall(game, now) {
  const out = blank();
  game.lastCallFor = moveDeadline(game);
  touch(game, out, now);
  return out;
}
