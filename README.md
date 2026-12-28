# Beauty of Chess

One beautiful iOS chess game, with every feature easy to reach and easy to understand.

## Features
- A first run of four short pages: what the app is, how much chess you've played (which picks your first rival), your board, and the three rules that cost something (help halves the XP, leaving is a loss, rivals hold grudges). Then the first game starts. One-line tips appear the first time a hidden gesture would help, and Settings › How it works lists every gesture and rule
- Play The Crowd: five computer rivals made of real players by rating, the 1000s, 1200s, 1600s, 2000s and the Masters. Each opening move is drawn from what real players chose in that exact position (the Lichess open database, shipped with the app; the Ashen King's lines go on with Lichess's masters explorer when there's a connection), shown as a vote under the rival's name; once the position is rare, Stockfish takes over at the same strength. Beat each crowd to earn its rival board. Starting a new game while one is under way asks first, since leaving counts as a loss
- The rivals' halls: in a game against any of the six rivals, turn the phone on its side and you sit at his table, your challenger on the left, the rival on the right, the real board floating between you with no frame around it and no shadow on the sky. The halls are paintings that move. On the little board on the table stands the very same game, and every piece that moves is moved by hand: yours by your challenger, the moment you have played it, and the rival's by his own hand, whose move lands as he sets the piece down. A taken piece is shoved aside and put beside the board, a castling rook goes over its king, a move you take back is taken back by hand, and at the end the loser's king is laid down. Between moves the two breathe, blink, look about and take a lost piece to heart, and the animals round them stir. Behind them is the hall's own weather: the King's storm with his two dragons, the Berserker's battlefield, rain through the Lionheart's roof, the Hunter's snow, falling leaves round the Cub, the smoke of the Apprentice's stove. When you take a piece the wind rises, the fires flare, and in a storm lightning comes down. Everything is drawn by code from painted parts, with no films: `ChessGameKiller/Broadcast/Puppet` is the painting (how it is made and proven: `scripts/broadcast/puppet/README.md`), `BroadcastWeather.swift` the sky (its pictures: `scripts/broadcast/weather/pack.py`). Undo and Hints are in your corner, but not in the Ashen King's hall. Turn the phone upright for the game screen as always; every other screen stays upright
- Pick your side: White or Black (Gold or Violet on the Neon board), or random
- Chess clocks: 3+2, 5+0, 10+0 or 15+10, or no clock. A clock starts with the first move and waits whenever another screen covers the board. The last ten seconds count down in tenths, and a fallen flag ends the game
- The coach is one orb at the bottom of the screen. Its ring is your share of the game. After each move its grade (best, excellent, good, inaccuracy, mistake, blunder) shows for a few seconds in your own line by the board, with the better move. Tap the orb and it unfolds into the full coach: eval bar, Leo's picks (tap one to see it, ▶︎ to play it), Undo, Hints, Flip and New game
- When the game ends the orb opens on its own with the result, your accuracy and how many best moves, mistakes and blunders you made, plus Rematch
- Tap a piece and dots show where it can go (rings on captures). With hints on, corner brackets mark the piece the coach would move, and its best square glows. The coach can be set to Grades + hints, Grades, Hints or Just play
- Player plates above the board: who is to move and the clocks. Down each edge of the board, a rail counts what that side has captured (each piece with how many) and shows the material lead. The moves so far run in a line under the board
- A captured piece tips over away from its attacker and slides off in a little dust
- Analyzer: take a photo of a real board, pick a screenshot or set up any position, fix any square, and see Stockfish's two best moves with the lines that follow; then play on from there
- Sound effects made with ElevenLabs
- Settings with a live board preview: every look, rival boards, hints, grades, sound, haptics, rival remarks, the coach's voice (quiet with the ring switch unless "Speak on silent" is on), and the open-source licenses
- Undo, flip the board, promotion picker, haptics
- Training with Coach Leo, a grandmaster coach: narrated lessons, daily puzzles and your own mistakes to fix (see below)

## Stack
- SwiftUI, iOS 17+, iPhone only for now (iPad once it has a layout of its own)
- Xcode project generated with [XcodeGen](https://github.com/yonaskolb/XcodeGen)
- [ChessKit](https://github.com/chesskit-app/chesskit-swift) for the rules
- [ChessKitEngine](https://github.com/chesskit-app/chesskit-engine) to run Stockfish on the device, as our own copy in `Packages/chesskit-engine` (its README says why)

## Run it
```sh
brew install xcodegen
xcodegen
open ChessGameKiller.xcodeproj
```
Then press Run in Xcode. The first build downloads Stockfish's neural network files (about 78 MB) into `.nnue-cache`; later builds reuse them (`scripts/fetch_nnue.sh`).

## Tests
`xcodebuild test -scheme ChessGameKiller -destination 'platform=iOS Simulator,name=iPhone 16'`
GitHub Actions runs the same build and tests on every pull request that changes the app, including a real Stockfish search. Mac minutes are costly, so the simulator screenshots run only when the pull request has the `screenshots` label (or when the workflow is run by hand), and main runs only the newest-Xcode build.

## Sounds
The sounds in `ChessGameKiller/Sounds` are made with the ElevenLabs Sound Effects API by `scripts/make_sounds.py`. To change one, edit its prompt in that script and push to the `generate-sounds` branch (or run the "Generate sounds with ElevenLabs" workflow). The workflow uses the `ELEVENLABS_API_KEY` repository secret and commits the new files back to that branch.

## Photo scanner
Photos are read by Claude through a small server in `scanner/` (a Cloudflare Worker), so the Anthropic key never ships in the app. `.github/workflows/scanner.yml` tests it, deploys it and tries it on the boards in `scanner/test/boards`. It needs two repository secrets: `ANTHROPIC_API_KEY` and `CLOUDFLARE_API_TOKEN` (made from Cloudflare's "Edit Cloudflare Workers" template); the account ID is looked up from the token. Each address can scan at most 10 times a minute. The app finds the server through `ScannerConfig.endpoint` in `ChessGameKiller/Engine/BoardReader.swift`.

## Training with Coach Leo
Tap the graduation cap at the top left to meet Coach Leo, a warm grandmaster coach for players who want a hand.
- **Lessons that play like short videos.** The pieces move, arrows and glowing squares point things out, and Leo talks you through it in his ElevenLabs voice. Pause, go back or skip, and make the moves yourself when it's your turn. 15 lessons across 8 units, from what the pieces are worth to mating with a rook.
- **A daily session of about six minutes.** A warm-up, four puzzles on today's skill pitched so you solve about four in five, a review of anything missed (your own game mistakes first), one mixed puzzle with no clue, and a finisher so it ends on a win.
- **One habit before every move, the Traffic Light.** Red: what are they threatening? Yellow: any checks, captures or attacks? Green: is my move safe?
- **Progress you can feel.** XP and ranks named after the pieces (Pawn up to King), a daily streak that forgives one missed day a week, and rings that fill as you master each skill.
- **Help during games.** Against the computer, Leo names the pattern behind your move (a missed mate, a piece left hanging, a fork you found): a small badge on the coach orb shows he has something to say, and opening the orb shows his tip with buttons to try the move again or watch the lesson that teaches it. Mistakes are saved and come back as puzzles. **Think** works through the Traffic Light for the position on the board.

Everything Leo teaches is data in `ChessGameKiller/Training/Content`: `course.json` (units, skills, ranks and what Leo says), `lesson-*.json` and `drills.json` (the puzzles). The scripts in `scripts/training` make and check it (they need `pip install chess` and any UCI Stockfish):
- `build_lessons.py` writes the lessons; `--engine` checks every answer with Stockfish.
- `mine_puzzles.py` mines puzzles from beginner-style engine games, `compose_puzzles.py` composes pattern puzzles and endgames, and `build_drills.py` picks the final set.
- `verify_training.py` checks every move, square and checkmate in the content.
- `make_narration.py` records Leo's lines. The "Record lesson narration with ElevenLabs" workflow runs it when a branch changes a lesson, using the `ELEVENLABS_API_KEY` secret, and commits the recordings to `ChessGameKiller/Training/Narration`. A line is only ever recorded once; until it is, the phone's own voice reads it.

## Layout
- `ChessGameKiller/App` – app entry point
- `ChessGameKiller/Model` – the game, the match against the computer, the clock, sounds
- `ChessGameKiller/Engine` – Stockfish, move grading and notation
- `ChessGameKiller/Views` – SwiftUI screens: the game screen (`ContentView`), the board, the coach orb, player plates, rivals, the new-game sheet and settings
- `ChessGameKiller/Training` – Coach Leo: the course content, lesson player, drills, sessions and progress
- `ChessGameKillerTests` – unit tests
- `scanner` – the photo scanner server (JavaScript, Cloudflare Workers)

## Credits
- Piece artwork: "cburnett" set by Colin M.L. Burnett, licensed GPLv2+ (via Lichess). The Neon pieces are recolored from it with `scripts/make_neon_pieces.py`.
- Stockfish, GPLv3, by the Stockfish developers. Because the app includes Stockfish, the app is open source under the GPL too.
- Puzzles, master games and opening statistics: the Lichess open database (https://database.lichess.org), released under CC0. About 100,000 puzzles (`scripts/puzzles/build_puzzle_pack.py`, workflow `puzzles.yml`), recent classical broadcast games between people rated 2500+ (engine events left out) and "how people play here" numbers for masters and five rating bands (`scripts/grandmaster/build_masters.py`, workflow `masters.yml`). Named openings from lichess-org/chess-openings (CC0).
