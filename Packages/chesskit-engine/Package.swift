// swift-tools-version: 6.0

import PackageDescription

// The app's own copy of chesskit-engine 0.6.0, with Stockfish alone in it. README.md says what
// was changed and why.
let package = Package(
    name: "ChessKitEngine",
    platforms: [
        .iOS(.v16),
        .macOS(.v13)
    ],
    products: [
        .library(
            name: "ChessKitEngine",
            targets: ["ChessKitEngine"]
        )
    ],
    targets: [
        .target(
            name: "ChessKitEngine",
            dependencies: ["ChessKitEngineCore"]
        ),
        .target(
            name: "ChessKitEngineCore",
            exclude: [
                "Engines/Stockfish/AUTHORS",
                "Engines/Stockfish/Copying.txt",
                "Engines/Stockfish/src/Makefile",
                "Engines/Stockfish/src/incbin/UNLICENCE"
            ],
            cxxSettings: [
                .define("NNUE_EMBEDDING_OFF"),
                .define("NO_PEXT"),
                // Stockfish checks itself at every step unless it is told not to. What the
                // processor can do is chosen in Engines/Stockfish/src/processor.h.
                .define("NDEBUG")
            ]
        )
    ],
    cxxLanguageStandard: .gnucxx17
)
