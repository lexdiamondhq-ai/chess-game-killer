import Foundation

// The living painting's link to the game. Nothing here knows UIKit, Metal or the match: it reads
// the game's own notation (FEN and UCI), keeps the little table in step with it, and says when
// things happen on the scene's clock. The stage (`BroadcastStage`) hands it the game's news and
// the painter (`PuppetPainter`) draws what the scene then shows.

/// A chess move as the hands at the little table need it: which piece goes where, what it takes
/// (for en passant the pawn's own square), the rook that comes along when castling, and what a
/// pawn becomes.
struct PuppetMove: Equatable {
    var from: String
    var to: String
    var capture: String?
    var rookFrom: String?
    var rookTo: String?
    var promote: Character?

    /// The castling rook's way, as `PuppetScene.play` takes it.
    var rook: (from: String, to: String)? {
        guard let rookFrom, let rookTo else { return nil }
        return (from: rookFrom, to: rookTo)
    }
}

/// Reads the game's notation for the table: a position (FEN) as the pieces standing on it
/// ("e4": "wP"), and an engine move (UCI, "e2e4", "e7e8q") as what a hand does.
enum PuppetNotation {
    /// A square's name from its file (0 for a) and rank (1 to 8).
    static func square(_ file: Int, _ rank: Int) -> String {
        "\(Character(UnicodeScalar(UInt8(97 + file))))\(rank)"
    }

    /// A square's file (0 for a) and rank (1 to 8). Nil for anything that is no square.
    static func coords(_ square: String) -> (file: Int, rank: Int)? {
        let text = Array(square.utf8)
        guard text.count == 2, (97...104).contains(text[0]), (49...56).contains(text[1]) else { return nil }
        return (Int(text[0]) - 97, Int(text[1]) - 48)
    }

    /// Every piece of a FEN's first field, by its square: "e1": "wK".
    static func placement(fen: String) -> [String: String] {
        var out: [String: String] = [:]
        guard let board = fen.split(separator: " ").first else { return out }
        var rank = 8
        for row in board.split(separator: "/", omittingEmptySubsequences: false) {
            var file = 0
            for sign in row {
                if let gap = sign.wholeNumberValue {
                    file += gap
                } else if sign.isLetter, file < 8, rank >= 1 {
                    out[square(file, rank)] = (sign.isUppercase ? "w" : "b") + sign.uppercased()
                    file += 1
                }
            }
            rank -= 1
        }
        return out
    }

    /// What a hand does for the move `uci` in a position. Nil when no piece stands where it starts.
    /// Castling is read both ways engines write it: the king's two steps ("e1g1"), or the king
    /// "taking" his own rook ("e1h1").
    static func move(uci: String, on placement: [String: String]) -> PuppetMove? {
        let signs = Array(uci)
        guard signs.count >= 4 else { return nil }
        let from = String(signs[0...1]), to = String(signs[2...3])
        guard let start = coords(from), let end = coords(to),
              let mover = placement[from], let color = mover.first, let kind = mover.last else { return nil }
        var move = PuppetMove(from: from, to: to)
        if kind == "K", start.rank == end.rank {
            let ontoHisRook = placement[to] == "\(color)R"
            if abs(end.file - start.file) == 2 || ontoHisRook {
                let kingside = end.file > start.file
                move.to = square(kingside ? 6 : 2, start.rank)
                move.rookFrom = ontoHisRook ? to : square(kingside ? 7 : 0, start.rank)
                move.rookTo = square(kingside ? 5 : 3, start.rank)
                return move
            }
        }
        if placement[to] != nil {
            move.capture = to
        } else if kind == "P", start.file != end.file {
            // En passant: the pawn that was passed stands beside where this one started.
            move.capture = square(end.file, start.rank)
        }
        if kind == "P", signs.count >= 5, let piece = String(signs[4]).uppercased().first, "QRBN".contains(piece) {
            move.promote = piece
        }
        return move
    }

    /// The position once `move` is made.
    static func apply(_ move: PuppetMove, to placement: [String: String]) -> [String: String] {
        var out = placement
        guard let piece = out[move.from], let color = piece.first else { return out }
        if let capture = move.capture { out[capture] = nil }
        out[move.from] = nil
        var rook: String?
        if let rookFrom = move.rookFrom {
            rook = out[rookFrom]
            out[rookFrom] = nil
        }
        out[move.to] = move.promote.map { "\(color)\($0)" } ?? piece
        if let rook, let rookTo = move.rookTo { out[rookTo] = rook }
        return out
    }
}

/// How fast a living painting plays, in its own seconds for each of the phone's: always 1, but in a
/// test build that is being filmed.
///
/// A test Mac draws the scene a few times a second, too seldom to see a hand move. So for a film the
/// game is played slowly there (`-livingPaintingsPace 0.0625`, sixteen times), the simulator's
/// screen is recorded, and the film is run as much faster (`scripts/broadcast/puppet/film.sh`).
/// Everything that moves with the painting keeps this pace: its clock, the weather over it
/// (`BroadcastWeatherPainter`) and the pieces on the big board (`SculptedBoardScene.motionScale`).
enum PuppetPace {
    static let key = "livingPaintingsPace"

    #if DEBUG
    static let current = asked(UserDefaults.standard.string(forKey: key))
    #else
    static let current = 1.0
    #endif

    /// The pace a launch argument asks for, from a fiftieth to 1. Anything else, or nothing, is 1.
    static func asked(_ text: String?) -> Double {
        guard let text, let pace = Double(text), (0.02...1).contains(pace) else { return 1 }
        return pace
    }

    /// Pictures a second to ask the phone for, where `wanted` do at life's own pace. A slow game
    /// needs fewer to be as smooth in the film (twice as many as it shows), and the test Mac has
    /// little to spare.
    static func pictures(_ wanted: Float) -> Float {
        current == 1 ? wanted : max(10, wanted * 2 * Float(current))
    }

    /// The longest way from one of those pictures to the next, in the scene's seconds: two pictures'
    /// time and a little (a screen that shows every second one is not late).
    static func step(_ wanted: Float) -> Double {
        2.2 * current / Double(pictures(wanted))
    }
}

/// The scene's own time. It runs with the phone's clock and stands still while the game is out
/// of sight, so a hand that was halfway to a piece is halfway there when the game comes back.
///
/// It also waits for a phone that is busy for a moment. A picture that comes late would show a hand
/// jumping ahead; here the hand goes on from where it was (`picture`), and the scene makes the lost
/// moment good by running a tenth faster for a while. While it is filmed (`PuppetPace`) it waits as
/// long as it takes and never hurries: the waits are cut out of the film.
struct PuppetClock: Equatable {
    /// How far behind the phone's clock the scene may be, in its own seconds. On a phone that is
    /// slow all the time the game must go on, so beyond this the scene jumps after all.
    static let patience = 0.25

    /// The longest way from one picture to the next, in the scene's seconds.
    var step = Double.infinity

    /// The scene's time when it last stopped, or started running.
    private var base: Double
    /// The phone's time it has run from. Nil while it stands still.
    private var since: Double?
    /// The scene's seconds in one of the phone's (`PuppetPace`).
    private let pace: Double
    /// The scene's time in the latest picture. Nil before the first one since it stood still.
    private var shown: Double?
    /// How far it is behind the phone's clock just now.
    private var behind = 0.0

    /// - Parameter host: the phone's clock now (`CACurrentMediaTime()`).
    init(at host: Double, paused: Bool = false, pace: Double = 1) {
        base = 0
        since = paused ? nil : host
        self.pace = pace
    }

    var isPaused: Bool { since == nil }

    /// The scene's time at the phone's time `host`: never more than a step after the latest picture.
    func now(at host: Double) -> Double {
        let time = running(to: host) - behind
        guard since != nil, let shown else { return time }
        return max(shown, min(time, shown + step))
    }

    /// The scene's time for the picture that is drawn at the phone's time `host`.
    mutating func picture(at host: Double) -> Double {
        guard since != nil else { return base }
        if let shown {
            let gone = running(to: host) - behind - shown
            if pace < 1 {
                behind += max(0, gone - step)
            } else {
                behind = gone > step ? min(Self.patience, behind + gone - step) : max(0, behind - max(0, gone) / 10)
            }
        }
        let time = max(shown ?? 0, running(to: host) - behind)
        shown = time
        return time
    }

    /// Where the scene would be if no picture had ever come late.
    private func running(to host: Double) -> Double {
        base + (since.map { max(0, host - $0) * pace } ?? 0)
    }

    mutating func setPaused(_ paused: Bool, at host: Double) {
        guard paused != isPaused else { return }
        base = now(at: host)
        since = paused ? nil : host
        shown = nil
        behind = 0
    }

    /// Jumps ahead: for a scene that opens on something already done (a game that is over).
    mutating func skip(_ seconds: Double) {
        base += max(0, seconds)
        shown = nil
    }
}

/// How much the painting asks of the phone. One that can't keep up skips pictures (`PuppetKit.paint`), and a
/// reaching arm is seen to stutter. So it is asked for a little less instead, a step at a time: first a
/// softer weather, then a softer painting, and only at last half as many pictures, which come evenly.
struct PuppetEffort: Equatable {
    /// Pixels for each point, of the painting and of the weather over it, and pictures a second: at the most.
    struct Step: Equatable {
        let painting: CGFloat
        let weather: CGFloat
        let pictures: Float
    }

    static let steps = [Step(painting: 3, weather: 2, pictures: 60), Step(painting: 3, weather: 1.5, pictures: 60),
                        Step(painting: 2.5, weather: 1, pictures: 60), Step(painting: 2, weather: 1, pictures: 60),
                        Step(painting: 2, weather: 1, pictures: 30)]

    /// How many steps less than all it is asked for.
    private(set) var down: Int
    /// The pictures of a hand in motion asked for lately, and how many of them it skipped.
    private var asked = 0
    private var skipped = 0
    /// Whether it fell short the last time they were counted. Once is nothing: a phone can be busy.
    private var fellShort = false

    init(down: Int = 0) {
        self.down = min(max(0, down), Self.steps.count - 1)
    }

    var step: Step { Self.steps[down] }

    /// A picture of a hand in motion was asked for. They are counted sixty at a time; when the phone skips
    /// more than one in ten, twice running, it is asked for a step less.
    /// - Returns: whether that has just happened.
    mutating func note(painted: Bool) -> Bool {
        asked += 1
        if !painted { skipped += 1 }
        guard asked == 60 else { return false }
        let short = skipped > 6
        let less = short && fellShort && down < Self.steps.count - 1
        if less { down += 1 }
        fellShort = short && !less
        asked = 0
        skipped = 0
        return less
    }

    /// Another painting opens. Perhaps the phone was only busy with something else, so it is asked for a
    /// step more again.
    mutating func tryAgain() {
        self = PuppetEffort(down: down - 1)
    }
}

/// What the director asks of the scene. `PuppetScene` does all of it (`PuppetSceneStage`); a test
/// can stand in for it.
protocol PuppetStaging: AnyObject {
    func setPosition(_ placement: [String: String])
    /// The first moment from `t` on that a hand of this side can set out: its own last move is done and
    /// the other's piece stands.
    func readyTime(of side: PuppetSide, from t: Double) -> Double
    func play(at t: Double, mover: PuppetSide, from: String, to: String, capture: String?,
              rook: (from: String, to: String)?, promote: Character?, tempo: Double) -> (lift: Double, land: Double, done: Double)
    func resetTo(at t: Double, placement: [String: String])
    /// When all that this side's hand was given to set down stands: after castling the rook, which comes last.
    func standsTime(of side: PuppetSide) -> Double
    /// The game is over: the loser lays his king down, and both show what they feel.
    /// - Returns: when the ending has been seen: the loser's king is down and one sees how he feels, or after a
    ///   draw the last piece stands.
    func end(at t: Double, loser: PuppetSide?) -> Double
}

/// The real scene, as the director asks for it. It stands beside `PuppetScene`, not on it, so the
/// scene stays free to hand back the times its Python gives.
final class PuppetSceneStage: PuppetStaging {
    let scene: PuppetScene

    init(_ scene: PuppetScene) {
        self.scene = scene
    }

    func setPosition(_ placement: [String: String]) {
        scene.setPosition(placement)
    }

    func readyTime(of side: PuppetSide, from t: Double) -> Double {
        // As `PuppetScene.play` has it.
        max(t, scene.busyUntil[side] ?? 0, (scene.standsAt[side.other] ?? 0) + 0.12)
    }

    func play(at t: Double, mover: PuppetSide, from: String, to: String, capture: String?,
              rook: (from: String, to: String)?, promote: Character?, tempo: Double) -> (lift: Double, land: Double, done: Double) {
        scene.play(at: t, mover: mover, from: from, to: to, capture: capture, rook: rook, promote: promote, tempo: tempo)
    }

    func resetTo(at t: Double, placement: [String: String]) {
        scene.resetTo(at: t, placement: placement)
    }

    func standsTime(of side: PuppetSide) -> Double {
        scene.standsAt[side] ?? 0
    }

    /// So long into the loser's film one sees how he feels.
    static let tells = 0.9

    func end(at t: Double, loser: PuppetSide?) -> Double {
        guard let loser else {
            // A draw: both nod, and not while its last piece is still in a hand.
            let stands = max(t, scene.standsAt[.player] ?? 0, scene.standsAt[.rival] ?? 0)
            scene.end(at: stands, loser: nil)
            return stands
        }
        guard let times = scene.end(at: t, loser: loser) else { return t }
        for (side, from) in scene.feelingsAt(loser: loser, times) {
            scene.feel(side, side == loser ? .lost : .won, from: from)
        }
        return max(times.down, scene.feels[loser].map { $0.from + Self.tells } ?? 0)
    }
}

/// Keeps the little table in step with the game.
///
/// - Your move is on the big board at once; the Wolf Knight's hand then makes it on the table.
/// - The rival's move is acted out first: his hand sets out as soon as the move is chosen and your
///   piece stands on the table, and the big board is told when to play it so that its piece touches
///   down as the hand sets the table's piece down (`rivalChose`). When he castles, the big board's
///   rook waits until his hand has gone back for the little one (`Staged.rookWait`).
/// - Whatever else happens to the game (a move taken back, a new game, a move that came some
///   other way), the table is simply put where the game is: the engine brings the hands home
///   from wherever they are and the pieces glide to their squares (`PuppetScene.resetTo`).
///
/// It remembers one thing: what the table will show once every hand is done (`expected`). Each
/// piece of news from the game is measured against that, so the two can never drift apart.
final class PuppetDirector {
    /// What following the game came to.
    enum Followed: Equatable {
        /// The table already shows it: the rival's move, which his hand made before it landed.
        case same
        /// A hand makes the move now. `lift` and `land`: when the piece leaves its square and
        /// when it stands on its new one, on the scene's clock.
        case played(byPlayer: Bool, capture: Bool, lift: Double, land: Double)
        /// The pieces were put where the game has them.
        case reset
    }

    /// The rival's move that his hand is making, or has made, before the game has it.
    struct Staged: Equatable {
        let ply: Int
        let uci: String
        let land: Double
        /// When he castles: how long after his king the rook stands, which the same hand goes back for.
        var rookWait = 0.0
    }

    private let scene: PuppetStaging
    /// False with iOS's Reduce Motion: no hand moves, the pieces simply stand where the game has them.
    private(set) var handsMove: Bool
    /// What the table shows once every hand is done.
    private(set) var expected: [String: String] = [:]
    private(set) var staged: Staged?
    /// The position the staged move was chosen in.
    private var stagedFrom: [String: String]?
    private(set) var isOver = false
    /// Who lost, once the game is over. Nobody after a draw.
    private var loser: PuppetSide?

    init(scene: PuppetStaging, handsMove: Bool = true) {
        self.scene = scene
        self.handsMove = handsMove
    }

    /// For the real scene.
    convenience init(scene: PuppetScene, handsMove: Bool = true) {
        self.init(scene: PuppetSceneStage(scene), handsMove: handsMove)
    }

    /// The scene opens on this position.
    func open(fen: String) {
        expected = PuppetNotation.placement(fen: fen)
        staged = nil
        stagedFrom = nil
        isOver = false
        scene.setPosition(expected)
    }

    /// A new game begins on the same table: the pieces go back to where it starts, and a king
    /// that was laid down stands up again.
    func newGame(fen: String, at t: Double) {
        isOver = false
        put(PuppetNotation.placement(fen: fen), at: t)
    }

    /// The rival chose `uci` in the position `fen`; it will be the game's move number `ply`.
    /// His hand sets out for the piece.
    /// - Parameter flight: how long the big board takes to bring a piece down once the move is played.
    /// - Returns: when to play the move on the big board, on the scene's clock, so that both
    ///   pieces come down together. Never before `t`.
    func rivalChose(_ uci: String, fen: String, ply: Int, flight: Double, at t: Double) -> Double {
        guard handsMove, !isOver else { return t }
        // Asked again for the same move (the app left the screen and came back): his hand is on its way.
        if let staged, staged.ply == ply, staged.uci == uci { return max(t, staged.land - flight) }
        let before = PuppetNotation.placement(fen: fen)
        // Another move was acted out, or the table is not where the game is: that is put right first.
        if staged != nil || before != expected { put(before, at: t) }
        guard let move = PuppetNotation.move(uci: uci, on: before) else { return t }
        // He is only asked once he can set out. The scene would let him wait too, but take that for a game
        // played too fast for the hands, and hurry him: he has thought while your piece was on its way.
        let times = scene.play(at: scene.readyTime(of: .rival, from: t), mover: .rival, from: move.from, to: move.to,
                               capture: move.capture, rook: move.rook, promote: move.promote, tempo: 1)
        expected = PuppetNotation.apply(move, to: before)
        let rookWait = move.rook == nil ? 0 : max(0, scene.standsTime(of: .rival) - times.land)
        staged = Staged(ply: ply, uci: uci, land: times.land, rookWait: rookWait)
        stagedFrom = before
        return max(t, times.land - flight)
    }

    /// The game stands at `fen` after `ply` moves.
    /// - Parameter last: the move that brought it there, when the game went one move forward.
    func follow(fen: String, ply: Int, last: (uci: String, fenBefore: String, byPlayer: Bool)?, at t: Double) -> Followed {
        let actual = PuppetNotation.placement(fen: fen)
        if actual == expected {
            if let staged, staged.ply <= ply {
                self.staged = nil
                stagedFrom = nil
            }
            return .same
        }
        // The game's news of your move, come late: his reply was chosen in this very position and
        // his hand is already making it. The table is a move ahead of the game, and rightly so.
        if let staged, let last, last.byPlayer, ply == staged.ply, actual == stagedFrom { return .same }
        if handsMove, staged == nil, let last, PuppetNotation.placement(fen: last.fenBefore) == expected,
           let move = PuppetNotation.move(uci: last.uci, on: expected),
           PuppetNotation.apply(move, to: expected) == actual {
            let times = scene.play(at: t, mover: last.byPlayer ? .player : .rival, from: move.from, to: move.to,
                                   capture: move.capture, rook: move.rook, promote: move.promote, tempo: 1)
            expected = actual
            return .played(byPlayer: last.byPlayer, capture: move.capture != nil, lift: times.lift, land: times.land)
        }
        put(actual, at: t)
        return .reset
    }

    /// The game is over. The loser lays his king down, and both show what they feel; after a draw both
    /// sit on. Without motion (`handsMove` false) the scene is asked all the same, and whoever keeps its
    /// clock jumps ahead, so the king simply lies there (`PuppetShow`).
    /// - Returns: when the ending has been seen (`PuppetStaging.end`). Nil if the game was over already.
    @discardableResult
    func gameEnded(loser: PuppetSide?, at t: Double) -> Double? {
        guard !isOver else { return nil }
        isOver = true
        self.loser = loser
        return scene.end(at: t, loser: loser)
    }

    /// iOS's Reduce Motion was switched: without motion the pieces stand where the game has them at
    /// once. If it is over, the loser's king is laid down as when it ended (`gameEnded`).
    func setHandsMove(_ on: Bool, fen: String, at t: Double) {
        guard on != handsMove else { return }
        handsMove = on
        if !on {
            expected = PuppetNotation.placement(fen: fen)
            staged = nil
            stagedFrom = nil
            scene.setPosition(expected)
            if isOver { _ = scene.end(at: t, loser: loser) }
        }
    }

    /// Puts the table where the game is: gliding when hands may move, at once when they may not.
    private func put(_ placement: [String: String], at t: Double) {
        if handsMove {
            scene.resetTo(at: t, placement: placement)
        } else {
            scene.setPosition(placement)
        }
        expected = placement
        staged = nil
        stagedFrom = nil
    }
}
