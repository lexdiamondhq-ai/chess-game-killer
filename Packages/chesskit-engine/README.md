# ChessKitEngine, the app's own copy

This is [chesskit-engine](https://github.com/chesskit-app/chesskit-engine) 0.6.0 (commit `f9d3c1f`,
MIT) with its [Stockfish 17](https://github.com/chesskit-app/Stockfish) (commit `23f320b`, GPL v3),
which is the official `sf_17` with `main.cpp` swapped for `_main.cpp`. Copied and changed on
December 24, 2026.

It is a copy because Stockfish has to be told which processor it runs on. Its own Makefile does
that, a Swift package is built without the Makefile, and nothing outside the package can hand it the
settings. Without them it plays the same moves about six times slower.

What is different from the original:

- `Engines/Stockfish/src/processor.h` is new. It switches on what every 64-bit iPhone has (NEON, the
  bit counter, 64-bit sums), and `misc.h` and `types.h` read it first.
- `Package.swift` defines `NDEBUG`, as Stockfish's own release builds do: without it every step is
  checked twice, and a position with a broken castling right stops the whole app.
  `ChessGameKiller/Model/CastlingRights.swift` keeps such positions away from the engine.
- Leela Chess Zero, the second engine in the package, is left out. The app never used it.

Measured on an ARM machine, the same 1,565,989 positions and the same moves both times: 91,258
positions a second before, 533,920 after.

To move to a newer version: copy the new package over this one, put `processor.h` and its two
`#include` lines back, define `NDEBUG`, leave Leela out, and run the engine tests.
