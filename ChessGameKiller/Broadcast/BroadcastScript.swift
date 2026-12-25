import ChessKit
import Foundation

/// The King's hall: turn the phone sideways in a game against the Ashen King and the two of you
/// sit at his stone table in the rain, your challenger on the left, the King on his throne on the
/// right, the real board floating between you (Alex, 2026-11-10).
///
/// Every figure is a set of short films, five seconds each, that start and end on the same
/// still pose, so any one can follow any other. This file is the script: which film each
/// figure plays for each moment of the game, and when. It knows nothing of video.
///
/// The same script plays the Cub's forest and the other rivals' scenes (`BroadcastHall`): there
/// the rival's seat is theirs, and what answers a capture is their upset face, or their animal,
/// or the sky (`BroadcastHall.answers`).
///
/// The films live in Broadcast/Films as `broadcast-<figure>-<name>.mp4`.
struct BroadcastClip: Hashable {
    enum Figure: String {
        /// The rival's seat: the Ashen King, or the rival in his own scene.
        case king
        /// The player's challenger. Only the Wolf Knight has been filmed so far.
        case knight
    }

    var hall: BroadcastHall = .ashenKing
    let figure: Figure
    let name: String

    static func king(_ name: String, in hall: BroadcastHall = .ashenKing) -> BroadcastClip {
        BroadcastClip(hall: hall, figure: .king, name: name)
    }
    static func knight(_ name: String, in hall: BroadcastHall = .ashenKing) -> BroadcastClip {
        BroadcastClip(hall: hall, figure: .knight, name: name)
    }

    /// The film's name in the bundle, without ".mp4".
    var resource: String { "broadcast-\(hall.stem(figure))-\(name)" }

    /// Its length in frames, at 24 a second: five seconds, but for a painted scene's ten-second
    /// breath and the answers cut to time (scripts/broadcast/recut_answers.py).
    var frames: Int {
        switch (hall, figure, name) {
        case (.ashenKing, _, _): return 120
        case (_, _, "think"): return 240
        case (.cub, .king, "upset"): return 108
        case (.apprentice, .king, "upset"): return 84
        case (.berserker, .king, "bull"): return 97
        case (.lionheart, .king, "upset"): return 92
        default: return 120
        }
    }

    /// Seconds in when the next film is started: eight frames before the end (see
    /// `BroadcastScript.handover`).
    var handover: Double { Double(frames - 8) / 24 }

    /// An ending: it plays once and holds.
    var holds: Bool { name == "win" || name == "lose" }

    /// A hand goes out to the board.
    var isReach: Bool { touch != nil }

    /// Seconds in when the hand sets the piece down, for the films that move one (measured on
    /// each film).
    var touch: Double? {
        switch (hall, figure, base) {
        case (.ashenKing, .king, "near"): return 2.4
        case (.ashenKing, .king, "far"): return 2.7
        case (.ashenKing, .king, "strike"): return 2.8
        case (.ashenKing, .knight, "near"): return 2.6
        case (.ashenKing, .knight, "far"): return 2.8
        case (.ashenKing, .knight, "strike"): return 2.7
        case (.cub, .king, "near"): return 2.4
        case (.cub, .king, "far"): return 2.6
        case (.cub, .king, "strike"): return 2.6
        case (.cub, .knight, "near"): return 2.5
        // His hard move is his long reach for now (three takes of his own failed).
        case (.cub, .knight, "far"), (.cub, .knight, "strike"): return 2.4
        // Measured on each film: where the hand is furthest out over the board. The knight's
        // hard move is his long reach but for the Berserker's battlefield, where his own took.
        case (.apprentice, .king, "near"), (.apprentice, .king, "strike"): return 2.5
        case (.apprentice, .king, "far"): return 2.3
        case (.apprentice, .knight, "near"): return 1.4
        case (.apprentice, .knight, "far"), (.apprentice, .knight, "strike"): return 2.0
        case (.hunter, .king, "near"): return 2.5
        case (.hunter, .king, "far"): return 1.8
        case (.hunter, .king, "strike"): return 2.0
        case (.hunter, .knight, "near"): return 2.2
        case (.hunter, .knight, "far"), (.hunter, .knight, "strike"): return 1.5
        case (.berserker, .king, "near"): return 2.5
        case (.berserker, .king, "far"): return 2.2
        case (.berserker, .king, "strike"): return 2.4
        case (.berserker, .knight, "near"): return 2.0
        case (.berserker, .knight, "far"): return 2.1
        case (.berserker, .knight, "strike"): return 1.7
        case (.lionheart, .king, "near"): return 2.3
        case (.lionheart, .king, "far"): return 2.2
        case (.lionheart, .king, "strike"): return 1.9
        case (.lionheart, .knight, "near"): return 1.75
        case (.lionheart, .knight, "far"), (.lionheart, .knight, "strike"): return 1.9
        default: return nil
        }
    }

    /// Seconds in when the hand is home again and the film can be cut (measured on each film: none
    /// takes longer from the board).
    var home: Double? { touch.map { $0 + 1.7 } }

    /// Seconds into a rival's answer to a lost piece when it is over and he sits as he did before
    /// (measured on each film). His own move waits for it: the next film fades in within a blink,
    /// so a move that came sooner made the bull vanish in the middle of his stamp (Alex, 2026-12-24).
    var settles: Double {
        switch (hall, name) {
        // The sky over the King's hall is quiet again.
        case (.ashenKing, "loss-pawn"), (.ashenKing, "loss-piece"), (.ashenKing, "loss-queen"): return 3.6
        case (.cub, "upset"): return 3.2
        case (.apprentice, "upset"): return 3.1
        case (.hunter, "horse-shake"): return 2.1
        case (.hunter, "horse-stamp"): return 3.0
        case (.hunter, "horse-stomp"): return 3.4
        case (.berserker, "bull"): return 2.9
        case (.lionheart, "upset"), (.lionheart, "flames"): return 3.2
        // Both sides of the hall are dark again.
        case (.lionheart, "lightning"): return 3.6
        default: return handover
        }
    }

    /// Seconds in when an animal's hoof comes down hard, for the films where one does (measured on
    /// each film): the scene gives a small jolt with it.
    var stamps: [Double] {
        switch (hall, name) {
        case (.berserker, "bull"): return [50.0 / 24]
        case (.hunter, "horse-stamp"): return [55.0 / 24]
        case (.hunter, "horse-stomp"): return [38.0 / 24, 54.0 / 24]
        default: return []
        }
    }

    /// The film moves or lights what lies behind the players itself: its camera drifts, or it has
    /// lightning, fire or a dawn of its own. The weather leaves the sky to it for as long as it plays
    /// (`BroadcastWeather.ours`). Measured on every film.
    var ownsBackdrop: Bool {
        switch (hall, figure, name) {
        case (.ashenKing, .king, _): return ownsSky
        case (.berserker, .king, "lean"): return true
        case (.hunter, .knight, "lean"), (.hunter, .knight, "nod"), (.hunter, .knight, "pleased"), (.hunter, .knight, "wince"): return true
        case (.hunter, .king, "lean"), (.hunter, .king, "nod"), (.hunter, .king, "pleased"), (.hunter, .king, "upset"): return true
        case (.lionheart, .king, "flames"), (.lionheart, .king, "lose"): return true
        case (.berserker, .king, _), (.hunter, .king, _): return holds
        default: return false
        }
    }

    /// The film brings lightning of its own, so the weather's big strike stays away.
    var strikesItself: Bool { hall == .ashenKing ? ownsSky : name == "lightning" }

    /// The film's name among the players' shapes (`BroadcastShapes`). The challenger's lit films move
    /// as the plain ones do.
    var shapes: String { "\(hall.stem(figure))-\(hall == .ashenKing && figure == .knight ? base : name)" }

    /// The film's motion without the storm's light: "strike" for "strike-pawn".
    private var base: String { name.split(separator: "-").first.map(String.init) ?? "" }

    /// The challenger's films are laid over the King's through a mask cut close around him.
    /// While his arm is out over the table, the mask also takes in the strip of table on his
    /// side, and for his fall at the end a wider one. The King's hand never comes that far
    /// (measured on every film), so the two never meet.
    var strip: Strip? {
        // The forest's mask already takes in his side of the table.
        guard hall == .ashenKing, figure == .knight else { return nil }
        switch base {
        case "near": return Strip(wide: false, from: 0.7, to: 3.8)
        case "far": return Strip(wide: false, from: 0.7, to: 4.15)
        // Off before the storm's light arrives (see `BroadcastScript.stormDelay`).
        case "strike": return Strip(wide: false, from: 0.7, to: 3.6)
        case "lose": return Strip(wide: true, from: 0, to: nil)
        default: return nil
        }
    }

    /// The King's films where the sky is part of the show: the storms that answer a capture
    /// (the dragons breathe fire in them) and the two endings. The dragons' own film, which
    /// beats their wings over every other film of his, stands aside for these.
    var ownsSky: Bool {
        hall == .ashenKing && figure == .king && (base == "loss" || holds)
    }

    struct Strip: Equatable {
        /// The wider strip, past the middle of the table.
        let wide: Bool
        let from: Double
        /// Nil keeps it for good (an ending).
        let to: Double?
    }
}

/// What the King loses when the player captures, and so how the storm answers: lightning for
/// a pawn, the dragon's fire for a piece, both dragons for his queen.
enum BroadcastLoss: String, CaseIterable {
    case pawn, piece, queen

    init(_ kind: Piece.Kind) {
        switch kind {
        case .pawn: self = .pawn
        case .queen: self = .queen
        default: self = .piece
        }
    }

    /// The King's film: the storm fills the sky behind him.
    var storm: BroadcastClip { .king("loss-\(rawValue)") }
    /// The challenger's capture, with the storm's light falling on him as it comes.
    var strike: BroadcastClip { .knight("strike-\(rawValue)") }
    /// What he plays next, the light fading from him.
    var after: BroadcastClip { .knight("pleased-\(rawValue)") }
}

/// What a move asks of the scene.
struct BroadcastCue: Equatable {
    /// The film the mover plays now.
    var reach: BroadcastClip
    /// The film the mover plays after it, in place of an idle one.
    var then: BroadcastClip?
    /// The King's storm, and how long after the reach it starts.
    var storm: BroadcastClip?
    var stormAfter: Double = BroadcastScript.stormDelay
    /// What the rival plays after the storm, in place of an idle film: his upset face after his
    /// animal's answer.
    var stormThen: BroadcastClip?
    /// The challenger's half of the storm, started with it (the lightning in the Lionheart's hall
    /// lights both sides).
    var knightStorm: BroadcastClip?
    /// Seconds from now until the King is free to make his own move.
    var kingWaits: Double = 0

    /// The same cue for a rival who is busy for so many seconds yet, with what a move you have since
    /// taken back set going: his answer waits until it is over, and so does his own move.
    func after(busy: Double) -> BroadcastCue {
        var cue = self
        if storm == nil {
            cue.kingWaits = max(kingWaits, busy)
        } else {
            let late = max(0, busy - stormAfter)
            cue.stormAfter += late
            cue.kingWaits += late
        }
        return cue
    }
}

struct BroadcastScript {
    /// Seconds into the challenger's capture when the King's storm film starts: the piece is
    /// down. The light baked into the challenger's lit films is timed to this (67 frames at
    /// 24 a second; see scripts/broadcast/encode.py).
    static let stormDelay: Double = 67.0 / 24.0
    /// How long one film cross-fades into the next.
    static let fade: Double = 0.22
    /// Seconds into a loop when the next film is started: eight frames before its end, so the
    /// next is on screen and faded in just as this one finishes, and the rain never stands still
    /// while a film loads. A loop's last frames are back on the still pose, so nothing is lost.
    /// (The storm's light in "pleased-pawn" and the like is baked to this handover.)
    static let handover: Double = 112.0 / 24.0

    /// The dragons' wing beats: one looping film of the top of the sky, laid over the King's
    /// films and cut to the two dragons. In the King's own films they only move when they
    /// breathe fire (Alex, 2026-11-10: "the dragons are not moving").
    static let skyFilm = "broadcast-sky-dragons"
    /// The share of the picture's height that film covers, from the top (352 of 1080 lines).
    static let skyShare: Double = 352.0 / 1080.0
    /// The challenger's flinch when the King takes one of the player's pieces.
    static let wince = BroadcastClip.knight("wince")

    let hall: BroadcastHall
    private var kingTurn = 0
    private var knightTurn = 0
    private var answerTurn = 0

    init(hall: BroadcastHall = .ashenKing) {
        self.hall = hall
    }

    /// The next film for a figure with nothing else to do (`BroadcastHall.idles`).
    mutating func idle(_ figure: BroadcastClip.Figure) -> BroadcastClip {
        switch figure {
        case .king:
            defer { kingTurn += 1 }
            return .king(hall.idles.king[kingTurn % hall.idles.king.count], in: hall)
        case .knight:
            defer { knightTurn += 1 }
            return .knight(hall.idles.knight[knightTurn % hall.idles.knight.count], in: hall)
        }
    }

    /// What the rival answers his next lost piece with (`BroadcastHall.answers`), in turn.
    mutating func answer() -> String {
        let answers = hall.answers
        guard !answers.isEmpty else { return "upset" }
        defer { answerTurn += 1 }
        return answers[answerTurn % answers.count]
    }

    /// The film a figure opens on: the challenger thinking, the King leaning in.
    static func opening(_ figure: BroadcastClip.Figure, in hall: BroadcastHall = .ashenKing) -> BroadcastClip {
        figure == .king ? .king("lean", in: hall) : .knight("think", in: hall)
    }

    /// A move that lands past the middle of the board, seen from the side that made it, is a
    /// far reach.
    static func isFar(uci: String, by color: Piece.Color) -> Bool {
        guard uci.count >= 4, let rank = Int(String(uci[uci.index(uci.startIndex, offsetBy: 3)])) else { return false }
        return color == .white ? rank >= 5 : rank <= 4
    }

    /// The player's move has landed on the board: the challenger makes it at the table. A
    /// capture is a hard move, and the storm answers once the piece is down, unless the move
    /// ended the game.
    /// In the painted scenes the rival answers instead (`answer`, from `BroadcastHall.answers`):
    /// his upset face as the piece goes down, or his animal, then his upset face. Lightning that
    /// lights both sides waits for the challenger's hand to be back, and plays on both.
    static func playerMoved(uci: String, color: Piece.Color, captured: Piece.Kind?, endsGame: Bool,
                            in hall: BroadcastHall = .ashenKing, answer: String? = nil) -> BroadcastCue {
        guard let captured else {
            let reach = BroadcastClip.knight(isFar(uci: uci, by: color) ? "far" : "near", in: hall)
            return BroadcastCue(reach: reach, kingWaits: reach.touch ?? 0)
        }
        guard !endsGame else { return BroadcastCue(reach: .knight("strike", in: hall)) }
        if hall != .ashenKing {
            let strike = BroadcastClip.knight("strike", in: hall)
            let touch = strike.touch ?? 0
            let answer = BroadcastClip.king(answer ?? hall.answers.first ?? "upset", in: hall)
            if hall.answersOnBothSides.contains(answer.name) {
                // Just before his strike hands over, so his own film never moves on first.
                let after = Double(strike.frames - 10) / 24
                return BroadcastCue(reach: strike, storm: answer, stormAfter: after,
                                    knightStorm: .knight(answer.name, in: hall), kingWaits: after + answer.settles)
            }
            return BroadcastCue(reach: strike, then: .knight("pleased", in: hall), storm: answer,
                                stormAfter: touch, stormThen: answer.name == "upset" ? nil : .king("upset", in: hall),
                                kingWaits: touch + answer.settles)
        }
        let loss = BroadcastLoss(captured)
        return BroadcastCue(reach: loss.strike, then: loss.after, storm: loss.storm,
                            kingWaits: stormDelay + loss.storm.settles)
    }

    /// The King has chosen his move: the film his hand makes it with. After a capture he
    /// allows himself a moment's satisfaction.
    static func kingMoves(uci: String, color: Piece.Color, captures: Bool,
                          in hall: BroadcastHall = .ashenKing) -> BroadcastCue {
        if captures { return BroadcastCue(reach: .king("strike", in: hall), then: .king("pleased", in: hall)) }
        return BroadcastCue(reach: .king(isFar(uci: uci, by: color) ? "far" : "near", in: hall))
    }

    /// The last films: the winner's and the loser's. Nil for a draw, where both sit on. In the
    /// forest the Cub's ending holds both players, and the knight's film stands aside (nil).
    static func ending(playerWon: Bool?, in hall: BroadcastHall = .ashenKing) -> (king: BroadcastClip, knight: BroadcastClip?)? {
        guard let playerWon else { return nil }
        let king = BroadcastClip.king(playerWon ? "lose" : "win", in: hall)
        guard !hall.rivalEndingsShowBoth else { return (king, nil) }
        return (king, .knight(playerWon ? "win" : "lose", in: hall))
    }

    /// Whether a move the rival is about to make takes something: a piece on the square it
    /// lands on, or a pawn changing files (en passant).
    static func captures(uci: String, in game: GameModel) -> Bool {
        guard uci.count >= 4 else { return false }
        let from = Square(String(uci.prefix(2)))
        let to = Square(String(uci.dropFirst(2).prefix(2)))
        if game.piece(at: to) != nil { return true }
        guard let mover = game.piece(at: from), mover.kind == .pawn else { return false }
        return uci.first != uci.dropFirst(2).first
    }

    /// Every film the King's hall can ask for, so a test can check each is in the bundle.
    static var allClips: [BroadcastClip] { clips(in: .ashenKing) }

    /// Every film a scene can ask for.
    static func clips(in hall: BroadcastHall) -> [BroadcastClip] {
        switch hall {
        case .ashenKing:
            let king = ["lean", "nod", "near", "far", "strike", "pleased", "win", "lose"].map { BroadcastClip.king($0) }
            let knight = ["think", "nod", "lean", "brow", "fists", "upward", "arms", "wince",
                          "near", "far", "strike", "pleased", "win", "lose"].map { BroadcastClip.knight($0) }
            let storms = BroadcastLoss.allCases.flatMap { [$0.storm, $0.strike, $0.after] }
            return king + knight + storms
        default:
            let rival = ["think", "lean", "nod", "near", "far", "strike", "pleased", "upset", "win", "lose"]
            let answers = hall.answers.reduce(into: [String]()) { if !rival.contains($1), !$0.contains($1) { $0.append($1) } }
            let knight = ["think", "nod", "lean", "near", "far", "strike", "pleased", "wince"]
            let rivalClips: [BroadcastClip] = (rival + answers).map { BroadcastClip.king($0, in: hall) }
            let knightClips: [BroadcastClip] = (knight + hall.answersOnBothSides.sorted()).map { BroadcastClip.knight($0, in: hall) }
            return rivalClips + knightClips
        }
    }
}
