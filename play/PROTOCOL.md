# Challenge a friend and play online: the game server's protocol

`play/` is a Cloudflare Worker with one Durable Object per game. It lets a player send a
link by text or email; the friend opens it in the app or plays right in the browser.

- Worker name: `play`, so it lives at `https://play.chess-game-killer.workers.dev`
  (the account's workers.dev subdomain is `chess-game-killer`, as for the scanner).
- Invite link: `https://play.chess-game-killer.workers.dev/c/{CODE}`
- The app's own link: `chessgamekiller://c/{CODE}` (the app also accepts `chessgamekiller://challenge/{CODE}`,
  the https link above, and a bare code typed in).
- Durable Object class `GameRoom`, binding `GAMES`, SQLite storage (works on the Workers Free plan).
  One object per game, addressed with `env.GAMES.idFromName(CODE)`.

## Codes, tokens, names

- **Code**: 6 characters from `23456789ABCDEFGHJKMNPQRSTUVWXYZ` (no 0/O, 1/I/L). Case-insensitive on input;
  always upper case on output. A new code that is already in use is drawn again.
- **Token**: 32 lowercase hex characters (128 random bits), one per seat. It is the only proof of a seat.
  REST: `Authorization: Bearer {token}`. WebSocket: `?token={token}` on the URL.
  A token never appears in a GameState.
- **Name**: trimmed, inner whitespace collapsed, control characters removed, at most 24 characters.
  Empty → `"Player"`. Names are shown to the other player, so every page escapes them.

## Time

- `clock`: `{ "initial": seconds, "increment": seconds }` or `null` for no clock.
  Allowed: initial 60…3600, increment 0…60. The app offers 3+2, 5+0, 10+0, 15+10 and no clock.
- No clock runs until both sides have made their first move (ply 2). From then on the side to move's clock runs.
- After a move at ply ≥ 2 the mover gets the increment. (The first move of each side is untimed and earns none.)
- The server decides flag falls. A move that arrives after the mover's time ran out is refused and the game ends on time.
- A fallen flag is a loss, unless the other side has no mating material: then it is a draw (`timeout_insufficient`).
- Times are milliseconds since the epoch on the server. Every GameState carries `now`, the server's time when it was
  sent, so clients can correct for their own clock: `offset = state.now - localNowWhenReceived`.

## Fair play (friend games)

- No hints, arrows, grades or analysis in the app during a friend game. (After the game it may be reviewed.)
- **Leaving costs nothing.** A player may leave the app at any time. In a timed game their clock keeps running, so a
  long absence can still lose on time, but the other side can never claim the win for it. (Until December 2026 friend
  games had a one-minute leave rule; it is gone, and `claim_win` is always refused.) A seat is *away* from the moment
  its client posts `away` or its last WebSocket closes; posting `back`, opening a WebSocket or making a move ends the
  absence. Presence only drives `online`.
- **Screenshots are reported.** The app posts `screenshot` when the player takes one (and `recording` when screen
  recording starts). The other side gets a notice; the counts are in the GameState.
- **Names are filtered.** A name that is a slur or plainly obscene (util.js `isOffensiveName`) becomes `"Player"`.
- **Reports.** A player may post `report_name`, `report_cheating` or `report_chat` about the other side, during or
  after the game. A name report replaces that name with `"Player"` at once (in rematches too). Each kind counts once
  per player. A report is written to the worker's logs as a `player_report` line and kept for 90 days in the
  Directory (the game code, both players, the reason and the newest 20 chat lines), where the owner reads it.
  The owner's three addresses take `Authorization: Bearer {ADMIN_KEY}` (a secret of at least 24 characters, set with
  `wrangler secret put ADMIN_KEY`; without it they answer 404). The page `/owner/` (`public/owner`) uses them, so
  nobody has to type a request:
  - `GET /api/admin/reports` answers `{ "owner": { "username", "phone" } | null, "reports": [{ "id", "at", "code",
    "reason", "reporter": { "name", "username" }, "reported": { "name", "username", "reportsAgainst", "stopped" },
    "chat": [{ "by", "seat", "text", "at" }] }] }`. `by` is `reporter` or `reported`. `stopped` is null when there is
    no player to stop: someone in a browser, or an account deleted since.
  - `POST /api/admin/stop` `{ "report": "{id}", "on": true }` stops the player a report is about: their name, @username,
    challenges and place in the lobby go, and from then on making a game, joining one, waiting in the lobby, taking
    someone on, claiming a username, sending a challenge, chat and a rematch answer 403 `stopped` with a line to show.
    The game they are in can still be played out. `"on": false` lets them back.
  - `POST /api/admin/owner` `{ "username": "alex" }` picks whose phone rings when someone is reported (null for
    nobody). It rings once right away, as proof, and then at most once in 10 minutes. The Directory keeps the player,
    not the username, so nobody else can take it over. The alert's `kind` is `report`, with no `code`; the app opens
    `/owner/` on a tap.
- **Block.** A player may post `block` (and later `unblock`) about the other side. From then on, in that game, the
  blocked side's chat lines and bubbles are dropped without an error, a rematch on offer is withdrawn and no new one
  can be asked for. When both seats sent a player key, the Directory keeps the block: neither player finds the other
  in search or in their list of people, challenges between them are deleted and new ones refused, and the lobby
  never pairs them (a quick pairing skips the other; taking them on by name answers `not_found`). The GameState
  never shows a block, so the blocked side isn't told.

## GameState

Every REST reply carries `{ "game": GameState }`, and the WebSocket sends `{ "type": "state", "game": GameState }`.

```json
{
  "code": "7KQ2XM",
  "status": "waiting",
  "createdAt": 1761187200000,
  "updatedAt": 1761187200000,
  "clock": { "initial": 600, "increment": 0 },
  "days": null,
  "deadline": null,
  "creator": "white",
  "look": "gilded",
  "white": { "name": "Alex", "portrait": "wolf", "seated": true, "online": true, "away": null, "screenshots": 0, "recordings": 0, "reaction": null },
  "black": { "name": null, "portrait": null, "seated": false, "online": false, "away": null, "screenshots": 0, "recordings": 0, "reaction": null },
  "moves": ["e2e4", "e7e5"],
  "san": ["e4", "e5"],
  "fen": "rnbqkbnr/pppp1ppp/8/4p3/4P3/8/PPPP1PPP/RNBQKBNR w KQkq - 0 2",
  "turn": "white",
  "clocks": { "white": 600000, "black": 600000, "running": null, "since": null },
  "drawOffer": null,
  "chat": [],
  "rematch": null,
  "result": null,
  "now": 1761187200123
}
```

- `chat`: the two players' messages, oldest first. Only the two players get them: a reply to a request that carries
  a seat's token (`Authorization: Bearer {token}`, on `GET /api/games/{code}` too) and a seat's WebSocket hold the
  chat; a read by the code alone, a spectator's WebSocket and the invite page get `"chat": []`, and a spectator
  gets no `chat` notice. A token that isn't for this game reads as none (never 401 on the plain read).
- `look`: the board look the creator plays with in the app (`BoardTheme.ID`, such as `"gilded"` or `"classic"`), so the
  browser shows the same board. Sent on create; anything but 2–20 lowercase letters is dropped. `null` for games from
  older apps: the browser then shows the app's default look. The browser's looks are exported from the app by
  `scripts/play/export_looks.py` into `public/looks/`, `looks.css` and `looks.js`.
- `portrait`: the player's picture from the app's Vault, by name only: one of `wolf`, `dragonqueen`, `sellsword`,
  `shieldmaiden`, `stone`, `porcelain`, `sovereign`, `jade`, `crystal`, `pearl`. Never a photo: a player's own photo
  stays on their phone. Sent as `"portrait"?` on create, join (also when taking the seat again with a token, which
  updates it; leaving it out keeps it), seeks and taking a seek. Anything else is `null`, and the other side shows an
  initial.
- `status`: `"waiting"` (only the creator is seated), `"active"` (both seated, not over), `"over"`.
- `white` / `black`: `seated` once someone holds that seat; `online` while that seat has a WebSocket that opened or
  sent `ping` in the last 45 s, and is not away; `away` is the time the current absence began, or `null`.
- `moves`: every move so far in UCI (`e7e8q` for a promotion). `san`: the same moves in standard notation.
- `fen`: the current position. `turn`: the side to move.
- `clocks`: `null` with no clock. Otherwise each side's remaining time in ms *as of `since`* for the running side,
  and exactly for the waiting side. `running` is the side whose clock runs (`null` before ply 2 and once over).
  Shown time for the running side = `clocks[running] - (serverNow - since)`.
- `drawOffer`: the side offering a draw, or `null`. An offer lapses when the other side moves instead of answering.
- `rematch`: `null`, or `{ "by": "white", "code": null }` once one side asks. When the other side asks too, the server
  makes the new game and sets `code`: same players and clock, colors swapped, both already seated, and **each
  player's token from this game works for their seat in the new one**. Clients just switch to the new code.
  The new game says `rematchOf`: the code of the game it follows (`null` in any other game), so a player who had
  closed the old game can still find their seat: join the new code with the old game's token. The side that asked
  first gets a `rematch` phone alert carrying the new code.
- `result`: `null` until over, then `{ "winner": "white" | "black" | null, "reason": REASON }`. An `aborted` game
  called off because a first move never came (below) also has `"detail": "no_first_move"`; no other result has `detail`.
- `firstMoveBy`: in a game paired in the online lobby, when the side to move must have made its first move (ms):
  60 seconds each for White's first move (from the pairing) and Black's (from White's move) in a live game, 24 hours
  each in a daily one. Past it the game ends `aborted` with `detail: "no_first_move"`, unrated. `null` once both sides
  have moved, and always in friends' games and rematches, which have no such wait.

Reasons: `checkmate`, `resign`, `timeout`, `left` (only in games from before the leave rule was removed), `stalemate`, `repetition` (threefold),
`fifty_moves`, `insufficient`, `agreement`, `timeout_insufficient` (draw), `aborted` (stopped before both sides moved),
`cancelled` (the creator withdrew before anyone joined), `expired` (nobody joined within 7 days, or no move for 30 days).

## Versions

The iPhone and Android apps send `X-App-Platform` (`ios` or `android`) and `X-App-Version` (such as `1.0.1`) on
every request. When `MIN_VERSION` (or `MIN_VERSION_IOS` / `MIN_VERSION_ANDROID`) is set and the app is older, every
`/api/` address answers 426 `update_required` with a `message` the app shows ("Please update Beauty of Chess...").
The browser board sends neither header and is never turned away.

## REST

All JSON. Errors are `{ "error": CODE, "message": "Plain words for a person", "game": GameState? }`.
Bodies are read as JSON whatever their content type, and the token may also come as `"token"` in the body
instead of the Authorization header, so a browser can report `away` with `navigator.sendBeacon` as a tab closes.

| Method & path | Body | Reply |
| --- | --- | --- |
| `POST /api/games` | `{ "name", "side": "white"\|"black"\|"random", "clock": {…}\|null, "days"?, "look"?, "portrait"?, "player"? }` | `201 { "code", "url", "appUrl", "seat", "token", "game" }` |
| `GET /api/games/{code}` | – | `200 { "game" }` |
| `POST /api/games/{code}/join` | `{ "name", "portrait"?, "player"? }` | `200 { "seat", "token", "game" }` |
| `POST /api/games/{code}/move` | `{ "uci", "ply" }` + Bearer | `200 { "game" }` |
| `POST /api/games/{code}/action` | `{ "type" }` + Bearer | `200 { "game" }` |

- `url` is the https invite link, `appUrl` the `chessgamekiller://c/{CODE}` link.
- `join`: takes the open seat. With a valid Bearer token for this game it just returns that seat, even after the game
  is over (re-join is harmless); a token that isn't for this game is `unauthorized`. Without a token: game over is
  `game_over`, and otherwise both seats taken is `seat_taken`.
- `move`: `ply` is the number of half-moves already played (the index this move will have). A different `ply` is
  `409 stale` with the current game, so the client can catch up. A missing promotion letter promotes to a queen.
- `action` types:
  - `resign` (before ply 2 it aborts instead), `abort` (only before ply 2), `cancel` (creator, while waiting);
    while waiting, `resign` and `abort` cancel too,
  - `offer_draw` (if the other side's offer is standing, this accepts it), `accept_draw` (`bad_request` when there's
    no offer from the other side), `decline_draw` (harmless when there's none),
  - `rematch` (after the game is over; see `rematch` above; asking again is harmless),
  - `away`, `back` (presence, see Fair play),
  - `screenshot`, `recording` (reported to the other side; counted only while the game is `active`),
  - `claim_win` (retired: always `cannot_claim` 409, kept so older apps get a clear answer),
  - `report_name`, `report_cheating`, `report_chat`, `block`, `unblock` (see Fair play; `bad_request` before anyone joined).
  - `react_nice`, `react_whoa`, `react_hmm`, `react_gg`: a quick bubble for the other side, during the game or after
    it (`bad_request` before anyone joined). The latest is the seat's `reaction` (`{ "kind": "nice", "at": ms }`, or
    `null`); one sent sooner than 1.5 s after the last is dropped quietly.
  - `chat`, with `"text": "..."` in the body: a line for the other side, during the game or after it
    (`bad_request` before anyone joined). Spaces are collapsed, it is cut to 200 characters, and a slur or obscene
    word is starred out; a line with nothing left, or that still reads as offensive, is refused (`bad_chat`, 422).
    Lines from one seat are at least 0.7 s apart (`too_fast`, 429). The game keeps the newest 60 in `chat`.

Error codes: `not_found` 404, `bad_request` 400, `unauthorized` 401, `stopped` 403 (see Reports), `seat_taken` 409,
`not_your_turn` 409, `stale` 409, `game_over` 409, `cannot_claim` 409, `illegal_move` 422, `rate_limited` 429, and
`server_error` 500 if something breaks on the server (try again). A move before the friend has joined is `not_your_turn`.

## Play online (the lobby)

Players with the app can also play someone online they don't know: they wait in the lobby with a clock, and
anyone can take them on by name, or ask for a quick pairing. One Durable Object (class `Lobby`, binding
`LOBBY`, named `"lobby"`) holds everyone waiting and the ratings. Games paired there are ordinary games
(everything above applies, fair play included) that are also **rated** when they have a clock. As in every game,
a player who leaves just spends their own clock. A game with **no clock** is just for fun: not rated,
and either side may `abort` it at any time (no result).

- **Player key**: 32 lowercase hex characters the app makes once and keeps. It is the app's private id for its
  player: ratings are kept by its hash. It is never shown to anyone.
- **Ratings**: Elo, 1200 to start; K = 40 for a player's first 10 games (shown as provisional), then 20.
  Aborted, cancelled and expired games don't count. A rematch of a rated game is rated too.
- **A seek** is one player waiting at a clock. A waiting app checks in every 2 s; a seek not checked for 20 s
  leaves the lobby. A player waits once: a new seek replaces their old one. A seek's `clock` may be `null` (no clock):
  it pairs only with other no-clock seeks, and `GET /api/lobby` lists those only with `?untimed=1` (older apps can't read them).
- **Daily games** (also for friends: `POST /api/games` takes the same `"days"`, and a friend's daily game is not rated):
  a seek may instead have `"days"`: 1, 2, 3, 5 or 7 per move (its `clock` is then `null`). It pairs only
  with seeks at the same days and is listed only with `?daily=1`. Its player may close the app: a daily seek needs no
  check-ins and stays up for 7 days, and once taken its game waits 7 days for the seek's next check-in. A player keeps
  one live seek and one daily seek. The game has `days` and no clock, and is **rated**. GameState gains `days` (`null`
  otherwise) and `deadline`: while the game is under way, when the side to move runs out of days (ms; each move starts
  the days again). Running out loses on time (a draw without mating material, as with a clock); before both sides
  have moved it aborts instead (`detail: "no_first_move"`; in a lobby game each first move has 24 hours at most, and
  `deadline` says so). A daily game can't be aborted once both sides have moved.
- GameState gains `online` (true for games paired here), `rated` (true for those with a clock or days) and `ratings`: `null`, or for each side
  `{ "rating", "provisional", "after", "change" }` (`after` and `change` are `null` until the game is over and counted).

| Method & path | Body | Reply |
| --- | --- | --- |
| `GET /api/lobby` | – | `200 { "players": [Seek], "waiting", "now" }`, the longest waiting first (at most 40) |
| `POST /api/lobby/me` | `{ "player" }` | `200 { "you": { "rating", "games", "provisional" } }` |
| `POST /api/lobby/seeks` | `{ "name", "clock", "days"?, "look"?, "portrait"?, "player", "pair"? }` | `201 { "seek", "token", "you" }` waiting, or `200 { "match", "you" }` paired at once |
| `POST /api/lobby/seeks/{id}` | `{}` + Bearer seek token | `200 { "seek", "waiting" }` still waiting, or `200 { "match" }` |
| `POST /api/lobby/seeks/{id}/cancel` | `{}` + Bearer seek token | `200 { "cancelled": true }`, or `200 { "match" }` if someone took you on first |
| `POST /api/lobby/seeks/{id}/play` | `{ "name", "look"?, "portrait"?, "player" }` | `200 { "match", "you" }`: you took that player on |

- `Seek`: `{ "id", "name", "rating", "provisional", "clock", "days", "look", "waitingFor" }` (ms). Never a token or key.
- `match`: `{ "code", "seat", "token", "game"? }`: the new game, your seat in it and your seat's token. From then
  on it is a game like any other (`/api/games/{code}/…`).
- `pair` (default true): first take on the closest-rated player already waiting at the same clock, if any.
- Errors: `not_found` (that player isn't waiting any more, or your seek is gone), `bad_request` (taking yourself
  on, no clock, no player key), `pairing` 409 (cancel while someone is taking you on: check in again), `rate_limited`.
- Limits: making a seek or taking one on counts as a new game; check-ins and cancels count as actions.

## WebSocket

`GET /api/games/{code}/live?token={token}` upgrades to a WebSocket. Without a token it is a spectator
(it gets the same messages, without the chat, and never counts for presence). A token that isn't for this game is refused (401).

Server → client:
- `{ "type": "state", "game": GameState }`: on connect and after every change.
- `{ "type": "notice", "kind": KIND, "seat": "white" | "black", "at": ms }` for moments a client may show as a toast.
  Kinds: `joined`, `screenshot`, `recording`, `away`, `back`, `draw_offer`, `draw_declined`, `rematch_offer`, `reaction`, `chat`.
  `seat` is the side it is about; a notice goes to the other side and spectators, not to that seat itself.

Client → server: the text `ping` (the server answers `pong` without waking the game). Clients send one every 20 s.
Moves and actions always go through REST, so a reply tells the client whether they worked.

- A refused upgrade is an HTTP error (401 for a token that isn't for this game, 404 for no game, 429 for a full game).
  A browser can't read that status: it only sees the socket fail to open. So a client whose socket fails to open
  twice in a row checks its seat with `join` (a 401 there means: forget the token and watch), and otherwise keeps up
  by polling `GET /api/games/{code}` every 3 s while it retries the socket.
- Close codes 4000–4999 are final: don't reconnect after one. 4001 means the seat's game is open somewhere newer;
  4002 means a player took this spectator's place.

## Friends by username

A player can pick a `@username` once, then find friends by username or name and send them a challenge in the app.
Everything lives in one Durable Object, `Directory` (binding `DIRECTORY`, named `"directory"`, SQLite): the rules are
in `src/friends.js`, the storage in `src/directory.js`.

- **Player**: the app's 32-hex player key (the same one Play online and Today's Move send). The server keeps only its
  SHA-256 and never shows it.
- **Username**: 3–20 characters, `a–z 0–9 _ .`, starting with a letter, no `..` and no `.` at the end. Typed with or
  without `@` and in any case; stored and shown lower case. A few names that would look like the app are reserved, and
  the name filter applies. Each player has one; claiming again changes it.
- **Online**: the app checked in (any call below) within the last 90 s.
- **People**: whoever you've sent a challenge to or had one from, the latest first (at most 12).
- **Invites**: a waiting friend game sent to a username. At most 3 waiting from one sender to one player; gone after 7
  days, when dismissed, or when the same game is sent again. A game that's no longer `waiting` can't be sent.

Every call is `POST /api/friends/{part}` with a JSON body that always has `"player"`:

| Part | Body | Answer |
|---|---|---|
| `me` | `{ "player", "name"? }` | `200 { "you": { "username", "name" } \| null }` (also updates the name friends see) |
| `claim` | `{ "player", "username", "name"? }` | `200 { "you" }`; `409 username_taken`; `400` with the reason |
| `search` | `{ "player", "q" }` | `200 { "players": [Person] }`, at most 8: username starts with `q` or a word of the name does; never yourself. `q` under 2 letters answers `[]` |
| `people` | `{ "player" }` | `200 { "people": [Person] }` |
| `invite` | `{ "player", "to", "code" }` | `201 { "sent": Person }`; `400` without your own username; `404` no such player or game; `409 game_over` once joined; `429` too many waiting |
| `inbox` | `{ "player" }` | `200 { "invites": [{ "id", "code", "clock", "seat", "at", "from": Person }] }`, newest first, at most 10. `seat` is the one the friend takes |
| `dismiss` | `{ "player", "id" }` | `200 { "dismissed": true }` |
| `phone` | `{ "player", "phone": token\|null, "sandbox"?, "platform"? }` | `200 { "phone": true\|false }`: keeps the phone's push token for alerts, or with `null` forgets it. An iPhone sends Apple's token (`sandbox` true for a build from Xcode); an Android phone sends its Firebase token with `"platform": "android"`. No username needed |

`Person` is `{ "username", "name", "online" }`. All of these count against the moves-and-actions rate limit.
| `forget` | `{ "player" }` | `200 { "deleted": true }`: **delete my account**. Removes the username and name, the list of people, challenges to and from the player, the phone's push token, blocks either way, the online rating, any place in the lobby and the Today's Move marks. Reports are kept (up to 90 days) but no longer tied to the player. Games already played keep the name typed for them until they expire (30 days after they end). No username needed |

## Phone alerts

A player's phone gets five alerts (`src/push.js` has the words), each carrying `{ "kind", "code" }` beside `aps`
so a tap opens that game:

- `challenge`: a friend sent you a game by your @username.
- `accepted`: your friend sat down in the game you made, or someone took on your daily seek while its page was closed.
- `rematch`: both asked for a rematch; sent to the side that asked first, if they aren't looking at the old game.
  Its `code` is the new game's (see `rematchOf`).
- `move`: it's your move. Only when you aren't looking at the game (not `online`, see GameState).
- `last_call`: a daily game's move is due in 6 hours, once per move.

The owner's phone gets one more, `report` (see Reports), with no `code`: a tap opens `/owner/`.

A game only knows whom to alert when the app sends its private `player` key (only its hash is kept) when it
creates or joins the game; a joining app with a token sends it again so older games learn it. Paired online
games get it from the lobby. Sending needs the worker secrets `APNS_KEY` (the .p8 file's text), `APNS_KEY_ID`
and `APNS_TEAM_ID`; without them nothing is sent to iPhones. Android phones get the same four alerts through
Firebase Cloud Messaging, which needs the worker secret `FCM_SERVICE_ACCOUNT` (the Firebase service-account key's
JSON text); each carries `{ "kind", "code" }` as data so a tap opens that game.

## Pages

- `GET /c/{code}`: the invite page. Its `<head>` carries Open Graph tags naming the challenger, so Messages and
  Mail show a rich preview ("Alex challenged you to chess"). The page lets the friend open the app
  (`chessgamekiller://c/{code}`) or play right there in the browser.
- `GET /`: a short page about the app; a browser player can start a challenge from it too.
- `GET /owner/`: the owner's page for player reports (see Reports). It shows nothing without the owner's key.
- `GET /.well-known/apple-app-site-association`: served only when the `APPLE_TEAM_ID` variable is set, for universal links later.

## Limits

- Per address: 20 new games a minute (asking for a rematch counts as one), 30 joins a minute, 240 moves and
  actions a minute. Over a limit: `rate_limited` 429 with `Retry-After`. Reads (`GET /api/games/{code}`, `GET /api/lobby`,
  `POST /api/lobby/me`) share 600 a minute per address: clients poll a game every 3 s when their WebSocket can't
  connect and the lobby every 2 s while waiting, so the limit stays far above a household of phones.
- Daily seeks that find nobody waiting: 20 a day (UTC) per address, then `daily_full` 409. At most 200 players wait for a
  game now and 200 more for a daily game.
- At most 8 WebSockets per game, and 3 per seat: a seat's 4th socket closes that seat's oldest with close code
  4001 (don't reconnect on 4001: the game is open somewhere newer). When 8 are open, a player's socket takes the
  oldest spectator's place (closed with 4002) and a new spectator is refused (429).
- A game nobody joins expires after 7 days; a game with no move for 30 days expires; finished games are deleted 30 days later.

## Today's Move (the daily puzzle)

Every player with the app gets the same puzzle each day (the app's `Shared/Daily/daily-moves.csv`,
picked by the date in the player's own calendar). After playing it, the app reports the try and shows how the
world did ("62% of 1,284 players found it").

`POST /api/daily/{day}` with `{ "player": "<the app's 32-hex player key>", "puzzle": "<Lichess puzzle id>", "found": true }`

- `day` is the player's own date, `yyyy-mm-dd`, and must be within two days of the server's date (time zones).
- Each player counts once a day: the server keeps only the SHA-256 of the key (the same key and hash Play online
  uses), and a second report the same day changes nothing.
- Answers `200 { "players": 1284, "found": 796 }`: everyone who has reported that day's puzzle so far.
- `400` for a bad day, key, puzzle id or `found`; `405` for any method but POST; `429` past the move rate limit.

The counts live in the `Lobby` Durable Object's storage (`daily:{day}:{puzzle}` and `daily-player:{day}:{hash}`);
the rules are in `src/daily.js`.
