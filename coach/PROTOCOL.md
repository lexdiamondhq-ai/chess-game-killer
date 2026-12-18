# Talk It Through: the coach server's protocol

Before you move, you tell Leo your plan, out loud or typed: "his bishop eyes h7, so h6, and my knight
is safe." Leo checks every claim and answers in his voice: "Right about the bishop. But your knight
isn't safe: your d-pawn is pinned."

**Claude only turns what the player said into claims, and words the answer. The rules (chess.js) and
Stockfish decide what is true.** Leo never invents chess.

- `coach/` is a Cloudflare Worker named `coach`: `https://coach.chess-game-killer.workers.dev`.
- The iPhone runs Stockfish while the player talks and sends the engine's numbers with the request,
  so the server never runs an engine and one request does everything.
- Deployed from main by `.github/workflows/coach.yml` with the repository secrets `ANTHROPIC_API_KEY`,
  `ELEVENLABS_API_KEY` and `CLOUDFLARE_API_TOKEN` (the same ones the scanner and the sounds use).

```
iPhone                                    coach worker                         services
hold the orb ─ speech → text (on device)
             ─ Stockfish: every legal move, and the opponent's best moves if it were their turn
release ──── POST /talk ───────────────→ check the request, rate limit, daily budget
                                          Claude: what they said → typed claims ─→ Anthropic
                                          chess.js + the engine numbers → verdicts
         ←── line: checked ─────────────
                                          Claude: verdicts → Leo's answer       ─→ Anthropic
         ←── line: answer ──────────────
                                          Leo's voice (Trevor)                ─→ ElevenLabs
         ←── line: voice ───────────────
         ←── line: done ────────────────
```

## Words

- **P**: the position in the request. The player is the side to move in P.
- **M**: the move the player says they will play, when they name one and it is legal.
- **P′**: P after M (the opponent to move).
- **N**: the *null-move* position: P with the other side to move (en passant cleared). It answers "what
  would the opponent do if it were their turn?", which is what a threat is. There is no N when the player
  is in check.
- **Eval** `{"cp": 35}` or `{"mate": 3}`. Centipawns, or mate in n (positive: the side whose view it is
  mates; zero or negative: it gets mated). Every eval names whose view it is.

## POST /talk

`content-type: application/json`, at most 32 KB.

```json
{
  "v": 1,
  "fen": "r1bqk2r/pppp1ppp/2n2n2/2b1p3/2B1P3/3P1N2/PPP2PPP/RNBQK2R w KQkq - 1 5",
  "said": "his bishop eyes f2 so I'll castle, and my knight on f3 is safe",
  "typed": false,
  "reveal": false,
  "context": "game",
  "lastMove": "f8c5",
  "voice": true,
  "facts": {
    "depth": 12,
    "moves": [
      { "uci": "e1g1", "eval": { "cp": 31 }, "pv": ["e1g1", "d7d6", "c2c3"] },
      { "uci": "c2c3", "eval": { "cp": 28 }, "pv": ["c2c3", "d7d6", "e1g1"] }
    ],
    "threats": [
      { "uci": "c5f2", "eval": { "cp": -120 }, "pv": ["c5f2", "e1f2", "f6g4"] }
    ]
  }
}
```

| Field | |
|---|---|
| `v` | Always 1. |
| `fen` | Required. The position. The player is the side to move. |
| `said` | Required. What the player said or typed, 1 to 800 characters after trimming. |
| `typed` | Optional, default false. False means speech to text, so words may be misheard ("night" for knight, "age six" for h6). |
| `reveal` | Optional, default false. May Leo name the best move? True in games when hints are on; false in training, where Leo nudges instead ("Look at your knight."). |
| `context` | Optional: `"game"` (default), `"session"` (Leo's daily session) or `"analysis"`. |
| `lastMove` | Optional. The opponent's last move in engine notation (`f8c5`), for "he just…" claims. |
| `voice` | Optional, default true. False skips the voice line (muted coach). |
| `facts` | Optional but expected. Without it, engine-dependent claims come back `unclear`. |
| `coach` | Optional: `"vera"` for Coach Vera (her persona, Karina's voice). Anything else, or left out, is Leo (Frederick's voice). |
| `facts.depth` | The search depth used. |
| `facts.moves` | The player's legal moves, scored by Stockfish in P (MultiPV), **from the player's view**, best first. Ideally every legal move (the app asks for up to 40 lines). `pv` is the line from that move, at most 10 moves, engine notation. |
| `facts.threats` | Stockfish's best moves for the opponent in N (MultiPV 6), **from the opponent's view**, best first. Empty or missing when the player is in check. |

The server drops facts it can't use (moves that aren't legal, malformed evals) rather than refusing the
request. A `pv` is trusted only as far as its moves are legal.

### Errors before the stream starts

A plain JSON body and an HTTP status:

| Status | Body |
|---|---|
| 400 | `{"error": "bad_request", "detail": "…"}` (bad JSON, bad FEN, game over, `said` empty or too long) |
| 404 / 405 | `{"error": "not_found"}` / `{"error": "method_not_allowed"}` |
| 413 | `{"error": "too_large"}` |
| 415 | `{"error": "unsupported_type"}` |
| 401 | `{"error": "app_check_failed", "check": "none" \| "unknown" \| "expired" \| "failed"}` (only with `APP_CHECK = "enforce"`; see "Who may ask") |
| 403 | `{"error": "premium_required"}` (only with `PREMIUM_CHECK = "enforce"`: a deep review without Premium's proof) |
| 426 | `{"error": "update_required", "min": "1.2"}` (the app is older than `MIN_VERSION`) |
| 429 | `{"error": "rate_limited"}` (12 a minute per address), `{"error": "device_limit"}` (this phone's day), `{"error": "free_limit"}` (this phone's free week), `{"error": "network_limit"}` (this address's day) or `{"error": "daily_limit"}` (the day's talks across everyone are used up) |
| 503 | `{"error": "not_configured"}` (no Anthropic key) |

Every 401, 403, 426 and 429 also carries `"message"`: one plain line the app can show as it is.

### The stream

Otherwise `200` with `content-type: application/x-ndjson`: one JSON object per line, in this order.

1. `checked`: always first.
2. `answer`: Leo's words.
3. `voice`: only when `voice` is true.
4. `done`.

An `{"type": "error", "error": "upstream" | "timeout" | "internal"}` line can replace the lines still to
come; the stream then ends. A client that loses the connection after `checked` keeps what it has.

#### `checked`

```json
{
  "type": "checked",
  "understood": true,
  "player": "white",
  "move": {
    "said": "I'll castle",
    "san": "O-O", "uci": "e1g1",
    "grade": "best",
    "note": "O-O is the best move.",
    "reply": { "san": "d6", "uci": "d7d6" },
    "squares": ["e1", "g1"],
    "arrows": [{ "from": "e1", "to": "g1", "tone": "good" }]
  },
  "claims": [
    {
      "id": "c1",
      "said": "his bishop eyes f2",
      "kind": "attacks",
      "verdict": "right",
      "note": "The bishop on c5 hits f2.",
      "squares": ["c5", "f2"],
      "arrows": [{ "from": "c5", "to": "f2", "tone": "info" }]
    },
    {
      "id": "c2",
      "said": "my knight on f3 is safe",
      "kind": "safe",
      "verdict": "right",
      "note": "Nothing can take the knight on f3 and win it.",
      "squares": ["f3"],
      "arrows": []
    }
  ],
  "missed": [],
  "habits": { "threats": "good", "forcing": "none", "safety": "good" },
  "eval": { "cp": 31 },
  "best": null,
  "nudge": null
}
```

| Field | |
|---|---|
| `understood` | False when nothing they said was about the position: then `move` is null and `claims` is empty. |
| `player` | `"white"` or `"black"`. |
| `move` | The move they said they would play, or null. `san`/`uci` are null when it isn't legal, or when it fits two moves ("Nd7" with both knights able to go there). `grade`: `checkmate`, `best`, `excellent`, `good`, `inaccuracy`, `mistake`, `blunder` (the app's thresholds, see below), `illegal`, or `unknown` (legal but not in the facts, or fitting two moves). `reply`: the opponent's best answer from the engine, or null. |
| `claims` | At most 6, in the order said. `kind` is one of the kinds below. `verdict`: `right`, `wrong`, `partly`, `unclear`. `note` is one line for the screen; it may use move notation. |
| `missed` | At most 2 things that mattered and weren't said: `{ "kind": "threat" \| "hanging" \| "mate" \| "free", "note", "squares", "arrows" }`. `mate` is the opponent's mate threat, or a mate the player has. |
| `habits` | Leo's Traffic Light. Each is `good`, `missed` or `none` (nothing to judge). `threats`: did they name the opponent's real threat (red)? `forcing`: when the best move is a check, capture or attack that wins something, did they look at it (yellow)? `safety`: is the move they chose safe, not dropping material (green)? |
| `eval` | P with best play, from the player's view (from the facts), or null. |
| `best` | The engine's move, `{ "san", "uci" }`, only when `reveal` is true; otherwise null. |
| `nudge` | When `reveal` is false and their move isn't the best: a hint that names the piece, not the square ("Look at your knight."). Otherwise null. |
| `squares`, `arrows` | What to light on the board for that line. `tone`: `good` (green), `bad` (red), `info` (the coach's accent). |

**Grades** use the app's scale (`MoveReview.grade`): the loss in winning chances
`2 / (1 + exp(-0.00368208 · cp)) − 1` (cp clamped to ±1000, mates count as ±1) between the best move's eval
and M's, both from `facts.moves`: below 0.04 `excellent`, 0.10 `good`, 0.20 `inaccuracy`, 0.30 `mistake`,
else `blunder`. M equal to the first line is `best`; M that mates on the board is `checkmate`.

#### `answer`

```json
{ "type": "answer", "text": "Right about the bishop eyeing f2, and castling is the best move here.", "source": "leo" }
```

`text` is what Leo says: at most 320 characters, in plain spoken words (no move notation: "bishop takes h7,
check", not "Bxh7+"), so it reads well and speaks well. `source` is `"leo"` (Claude worded it) or
`"template"` (the server's own wording, used when Claude is slow, fails, or names a square the checked facts
don't contain).

#### `voice`

```json
{ "type": "voice", "format": "mp3", "audio": "<base64>" }
```

or `{ "type": "voice", "unavailable": "budget" | "upstream" | "not_configured" }`, when the app should speak
the answer with the device's voice instead.

#### `done`

`{ "type": "done" }`

## Claim kinds

What the server can check, and how. "Their position" is P′ when the claim is about after M, else P.
For something the opponent could do in P, the server looks in N.

| Kind | Example | Right when |
|---|---|---|
| `threat` | "he threatens Bxf2+", "he wants to take my knight" | The move (or a capture of the named piece) is legal for the opponent in N (or P′) and is one of the engine's threats there gaining a pawn or more over the eval and winning material along its line, or wins material by exchange, or mates. (The material test keeps a quiet move from counting just because the player has a strong move of their own, which lifts P's eval.) `partly`: real, but a bigger threat exists (named in the note). `wrong`: not legal, or it loses material. |
| `attacks` | "his bishop eyes h7" | The piece attacks the square. `partly`: same line but blocked (names the blocker). |
| `defends` | "my knight defends e5" | The piece covers the square. `partly`: it covers it but is pinned and can't take back. |
| `safe` | "my knight is safe", "after h6 my king is safe", "he has no threats" | The other side can't win the piece by capturing it (exchange count with legal moves, so pinned defenders don't count); for the king, no mate or decisive check against it in the facts. With no piece and no square ("nothing of mine is hanging", "he isn't threatening anything"): no piece of `side` can be won and the other side has no real threat. |
| `hanging` | "his rook on a8 is free" | It can be won by capturing. `partly`: it can be taken, but taking it loses to the engine's reply (named). |
| `pinned` | "my d-pawn is pinned" | Pinned to the king, or to a queen or rook behind it. |
| `check` | "Bb5 is check" | The move is legal and gives check. |
| `mate` | "Qxf7 is mate", "I have mate in two", "he threatens mate" | The move mates on the board, or the facts show the mate. `partly`: strong, but the defence isn't forced (names the escape). |
| `wins` | "Nxe5 wins a pawn" | Following the engine's line from that move, the material comes out at least that far ahead. `partly`: it wins less. |
| `line` | "if he takes, I take back with the bishop" | Every move is legal in turn, and the opponent's reply is the engine's. `partly`: legal, but the opponent has a better reply (named). |
| `eval` | "I'm winning", "it's about equal" | The facts' eval falls in the same band: winning ≥ +3, better +1…+3, slightly better +0.4…+1, equal within ±0.4 (and the mirror bands). `partly`: the next band. |
| `material` | "I'm up a pawn", "we're even" | The material count (1, 3, 3, 5, 9) agrees. `partly`: the right side is ahead, by another amount. |
| `plan` | "push the h-pawn", "trade queens" | A concrete first move is graded like M (good or better is right). Vague plans are `unclear`. |

## Server internals

For the people working on `coach/src`: these are the seams between the files.

```
src/index.js    routes, validation, rate limit, the budget, the NDJSON stream; exports TalkBudget
src/claims.js   Claude call 1. parseClaims(client, env, input) → parsed
src/verify.js   verifyTalk({ fen, facts, parsed, reveal, said }) → { checked, spoken }   (no network; said is
                optional, for spoken.said, which is otherwise rebuilt from parsed)
src/words.js    move notation → spoken words; piece and square names
src/answer.js   Claude call 2. wordAnswer(client, env, { checked, spoken }) → { text, source }
                templateAnswer(checked, spoken) → string; guardAnswer(text, spoken) → string | null
src/voice.js    speak(env, text, fetchImpl) → Uint8Array | null   (ElevenLabs)
src/vendor/chess.js   chess.js 1.4.0, the same file as play/public/vendor/chess.js
```

`parsed`, what Claude heard (claims.js normalizes Claude's JSON to exactly this):

```json
{
  "about": true,
  "move": { "said": "I'll castle", "san": "O-O" },
  "claims": [
    {
      "said": "his bishop eyes f2",
      "kind": "attacks",
      "side": "opponent",
      "piece": "B",
      "square": "c5",
      "target": "f2",
      "moves": [],
      "afterMove": false,
      "negated": false,
      "eval": "",
      "gain": ""
    }
  ]
}
```

| Field | |
|---|---|
| `move` | Null, or the player's chosen move: their words and SAN as Claude read it (verify.js resolves it against the legal moves and may correct it). |
| `side` | Whose piece, move or advantage the claim is about: `"me"` (the player) or `"opponent"`. |
| `piece` | `""` or `K Q R B N P`: the piece the claim is about. |
| `square` | `""` or where that piece stands now. |
| `target` | `""` or the square it attacks, defends or threatens. |
| `moves` | A move or a line in SAN, starting from the claim's position, sides alternating. |
| `afterMove` | The claim is about P′. |
| `negated` | The player said it is not so ("his queen doesn't defend f7", "my knight isn't pinned"). The claim is written without the not; verify.js judges it that way and turns the verdict around (right and wrong swap; partly and unclear stay). The note says what is true either way. Denying a real threat counts as missing it; "my king isn't safe", said rightly, counts as spotting it. "He has no threats" stays a `safe` claim, not a negated `threat`. |
| `eval` | `""` or `winning`, `better`, `slightly_better`, `equal`, `slightly_worse`, `worse`, `losing`, from `side`'s view. |
| `gain` | `""` or `pawn`, `two_pawns`, `exchange`, `piece`, `rook`, `queen`, `mate`, `even`: what a `wins` move gains, or how far `side` is ahead for `material`. |

`spoken`, the checked facts in plain words for Claude call 2 and for `templateAnswer`. Every square Leo may
name appears in one of these strings; `guardAnswer` rejects an answer naming any other square or using
move notation.

```json
{
  "player": "white",
  "said": "his bishop eyes f2 so I'll castle, and my knight on f3 is safe",
  "right": ["The bishop on c5 does hit f2."],
  "wrong": [],
  "partly": [],
  "unclear": [],
  "move": "Castling is the best move here.",
  "missed": [],
  "habit": "You named his threat before choosing your move.",
  "nudge": null
}
```

## Limits

- 12 talks a minute per address (`TALK_LIMITER`).
- `DAILY_TALKS` (400) across everyone per UTC day, and `DAILY_VOICE_CHARS` (40,000) of Leo's voice, counted
  in the `TalkBudget` Durable Object. Past the voice budget, `voice` says `unavailable: "budget"` and the
  app uses the device's voice.
- Claude calls time out after `CLAUDE_TIMEOUT_MS` (12 s); the answer falls back to the template.

- Per phone and per address, counted in the `Device` Durable Objects (see "Who may ask").

## Who may ask (src/guard.js, the same in the scanner)

Headers the apps send with `POST /talk`, `POST /review` and the scanner's `POST /read`:

| Header | |
|---|---|
| `X-App-Platform`, `X-App-Version` | `ios` or `android`, and the app's version (`1.0.1`). Below `MIN_VERSION`: 426. |
| `X-App-Key`, `X-App-Assertion` | iPhone: the App Attest key's id, and the assertion for this request (base64 of what `generateAssertion` returns). The client data it signs is the text `"{path}\n{hex SHA-256 of the body}"`, for example `/talk\n9f2c…`. |
| `X-App-Install`, `X-App-Session` | Android: the install's id (16 to 64 of `A-Z a-z 0-9 _ -`) and the pass from `/app/attest`. |
| `X-App-Premium` | Premium's proof. iPhone: the StoreKit 2 transaction (`jwsRepresentation`). Android: the Play purchase token. |
| `X-App-Debug` | Test builds and CI: the `APP_CHECK_DEBUG_TOKEN` secret. Passes the app check and the version gate. |

Every answer to those three carries `X-App-Check`: `ok`, `debug`, `none` (nothing sent), `unknown` (the server
doesn't hold this key or pass: attest again), `expired` (the Android pass ran out: attest again), `failed` or `off`.

The handshake, once per phone (iPhone) or once a day (Android):

1. `POST /app/challenge` (any JSON body) answers `{ "challenge": "…", "expires": ms }`, good for 5 minutes.
2. iPhone: `DCAppAttestService.attestKey(keyId, clientDataHash: SHA256(challenge as UTF-8))`, then
   `POST /app/attest` `{ "platform": "ios", "keyId", "challenge", "attestation": base64 }` answers `{ "ok": true }`.
   The server checks the certificate chain up to Apple's App Attest root, the nonce, the app ID
   (`APPLE_TEAM_ID` + the bundle ID) and the counter, and keeps the key.
3. Android: a Play Integrity standard token with `requestHash` = hex SHA-256 of `"{install}\n{challenge}"`, then
   `POST /app/attest` `{ "platform": "android", "install", "challenge", "token" }` answers
   `{ "ok": true, "session": "…", "expires": ms }` (24 hours). The server has Google decode the token
   (`GOOGLE_SERVICE_ACCOUNT_JSON`) and wants `PLAY_RECOGNIZED` and `MEETS_DEVICE_INTEGRITY`.

A refusal is 401 `app_check_failed` with `"why"` (a code such as `bad_chain`, `wrong_app`, `bad_device`);
400 `bad_challenge` for a challenge that isn't ours or ran out; 503 `not_configured` without the team ID or the
service account; 502 `upstream` when Google can't be asked.

Settings: `APP_CHECK` and `PREMIUM_CHECK` are `off`, `log` (the default: checked and logged, nobody refused)
or `enforce`. Caps (UTC days; a free week starts on Monday): a checked Premium phone 50 talks, 30 scans and 20
deep reviews a day; with `PREMIUM_CHECK = "enforce"` a caller without proof gets 6 talks and 6 scans a week
(twice the app's own 3, because the app's week starts on the phone's first weekday in its own time zone) and no
deep reviews; an address 100 talks, 60 scans and 40 reviews a day. A count is handed back when the shared daily
allowance then refuses the request.

## POST /review

The deep review: once a game is over, the coach talks through all of it, once, the way a coach at the
board would. He finds the game's story (the one or two ideas that decided it), praises what was played
well, shows the moments that cost the most, and leaves one habit to take into the next game.

**The phone's Stockfish graded the game; Claude only tells its story.** The app sends the game with the
grades it already has. The server replays it by the rules, gives Claude the moves and grades as plain
facts, and checks what comes back: a part called a mistake has to be one of the player's costly moves and
may only suggest the engine's move, praise has to be for a move the engine liked, and no part may name a
move number the game never reached. Parts that fail are dropped; with too little left there is no review.

`content-type: application/json`, at most 256 KB.

```json
{
  "v": 1,
  "player": "white",
  "rival": "The Berserker",
  "rating": 1350,
  "rivalRating": 1600,
  "result": "loss",
  "start": null,
  "moves": ["e4", "e5", "Nf3", "Nc6", "…"],
  "graded": [
    {"ply": 19, "grade": "mistake", "before": 0.02, "after": -0.24, "best": "cxd4", "line": ["cxd4", "Bxf3", "Qxf3"]}
  ],
  "coach": null,
  "voice": true
}
```

- `player` `"white"` or `"black"`; `result` `"win"`, `"loss"` or `"draw"`, the player's.
- `moves`: the whole game in SAN, 12 to 600 plies, from `start` (a FEN) or the usual first position.
- `graded`: one entry for each move of the player's that the app graded. `ply` counts from 1. `grade` is
  on the app's scale (`checkmate`, `best`, `excellent`, `good`, `inaccuracy`, `mistake`, `blunder`).
  `before` and `after` are the player's winning chances around the move, from −1 to 1. `best` is the
  engine's move in SAN when it wasn't the one played, and `line` up to six moves of its line.
  At least one entry has to be usable; the rest are dropped rather than refused (an opponent's ply, an
  unknown grade, a `best` that isn't legal there; a `line` is cut at its first move that isn't).
- `rival`, `rating`, `rivalRating`, `coach` (`"vera"` for Vera, else Leo) and `voice` (default true) are optional.

Errors before the stream are the same as a talk's, with its own limits: `rate_limited` is 4 a minute per
address and `daily_limit` is the day's reviews across everyone.

The stream is `application/x-ndjson`:

```json
{"type": "review", "coach": "leo", "parts": [
  {"label": "The opening", "kind": "intro", "ply": null, "text": "Let's look at this one together…"},
  {"label": "The pawn on d4", "kind": "mistake", "ply": 19, "text": "On move 10 you played bishop to f4…"},
  {"label": "One habit", "kind": "habit", "ply": null, "text": "When they take something, ask whether you can take back."}
]}
{"type": "voice", "part": 0, "format": "mp3", "audio": "<base64>"}
{"type": "voice", "part": 2, "unavailable": "upstream"}
{"type": "voice", "part": 1, "format": "mp3", "audio": "<base64>"}
{"type": "done"}
```

- `review` comes first, 3 to 14 parts, about 230 words in all. `kind` is `intro`, `praise`, `mistake`,
  `moment` or `habit`. `ply` is the move the part is about (counted from 1), or null when it is about no
  one move. For a `mistake` the app shows the position before the move with the engine's move from its own
  grades; for the others, the position after it. `label` names the chapter: parts next to each other can share one.
- One `voice` line per part follows, **in any order**; each names its `part`. `unavailable` is
  `not_configured` or `upstream`, and the app reads that part with the device's voice. With `voice: false`
  there are none.
- `done` ends it. If Claude fails, the only line is `{"type": "error", "error": "upstream" | "timeout" | "internal"}`:
  there is no fallback wording for a review, and the app doesn't count it against the player's allowance.

Settings: `REVIEW_MODEL` (`claude-opus-5-5`), `REVIEW_EFFORT` (`medium`), `REVIEW_TIMEOUT_MS` (45000) and
`DAILY_REVIEWS` (150) across everyone per UTC day, counted apart from talks. A review's voice isn't taken
from `DAILY_VOICE_CHARS` and isn't kept in the recordings. The player's own allowance (20 a day on Premium)
is kept by the app.
