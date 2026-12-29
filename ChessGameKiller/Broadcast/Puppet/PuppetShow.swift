import ChessKit
import QuartzCore
import UIKit

/// Runs a hall's living painting for one game (`BroadcastStage` starts one when the scene opens).
///
/// - Your move is on the big board at once, as always; your challenger's hand then makes it on
///   the little table.
/// - The rival's move waits for his hand: it sets out as soon as the move is chosen and your piece
///   stands on the table, and the big board gets the move when its own piece will come down together
///   with the one in his hand. The move's sound and tap belong to that touchdown, where the game
///   already plays them.
/// - A move taken back, a new game, a game that ends, the app leaving the screen: the scene
///   follows (`PuppetDirector`). When a game is over the loser lays his king down, and then both show
///   what they feel (`PuppetFelt`).
///
/// With iOS's Reduce Motion no hand moves and nobody breathes: the pieces on the little table
/// simply stand where the game has them, and the rival's move lands without waiting.
@MainActor
final class PuppetShow {
    let hall: BroadcastHall
    private weak var match: MatchController?
    private(set) var painter: PuppetPainter?
    private(set) var director: PuppetDirector?
    /// Bumps whenever the show starts or stops or a new game begins, so waits from before stop.
    private var run = 0
    /// Bumps when what was promised to the hall no longer holds (a move taken back).
    private var promises = 0
    private var handsMove: Bool
    private var paused = false
    private var ended = false
    /// The earliest the rival may reply when nobody's hand is waited for (Reduce Motion), on the
    /// scene's clock: your own piece is down on the big board by then.
    private var replyNotBefore = 0.0

    /// The painting is ready to be shown.
    var onReady: ((PuppetPainter) -> Void)?
    /// The kit could not be read: the hall's still is all there is.
    var onFailure: (() -> Void)?
    /// Why it could not be read, in a few words for a test's log. Nil while nothing went wrong.
    private(set) var failure: String?
    /// Your challenger's hand has taken a piece off the little table: the hall may answer.
    var onCapture: (() -> Void)?
    /// The rival's animal stamps in answer to it, and its hoof is down: the ground may shake.
    var onHoof: (() -> Void)?
    /// Counts your captures, so that a stamp is not felt when the next one has cut it short.
    private var captures = 0
    /// The kit, while it is being read.
    private var reading: Task<(PuppetKit?, String?), Never>?

    /// - Parameter handsMove: false with iOS's Reduce Motion.
    init(match: MatchController, hall: BroadcastHall, handsMove: Bool) {
        self.match = match
        self.hall = hall
        self.handsMove = handsMove
    }

    // MARK: On and off the screen

    /// The scene came on screen. The kit is read away from the main thread; until it is there the
    /// still plate shows and the game goes on as it does off the stage, waiting for nobody's hand.
    func begin() {
        guard let match else { return }
        run += 1
        let run = self.run
        #if DEBUG
        // Played slowly for a film: the big board's pieces fly as slowly as the hands move.
        if PuppetPace.current != 1 { SculptedBoardScene.motionScale = 1 / PuppetPace.current }
        #endif
        let hall = self.hall
        let playerColor: Character = match.game.humanColors.contains(.white) ? "w" : "b"
        let reading = Task.detached(priority: .userInitiated) { () -> (PuppetKit?, String?) in
            do {
                let kit = try PuppetKit(hall, playerColor: playerColor)
                return (kit, nil)
            } catch {
                return (nil, String("\(error)".prefix(160)))
            }
        }
        self.reading = reading
        Task { @MainActor [weak self] in
            let read = await reading.value
            // Unless the scene is gone by now.
            guard let self, self.run == run, let match = self.match else { return }
            self.reading = nil
            guard let kit = read.0 else {
                self.failure = read.1
                self.onFailure?()
                return
            }
            // No two games open on the same moment of everybody's habits (the horse grazes, the owl looks about).
            kit.scene.idleFrom = .random(in: 0..<600)
            let painter = PuppetPainter(kit: kit)
            let director = PuppetDirector(scene: kit.scene, handsMove: self.handsMove)
            director.open(fen: Self.table(of: match.game))
            if match.isOver {
                // A game already over when the phone turned: the loser's king lies there.
                self.ended = true
                director.gameEnded(loser: Self.loser(of: match), at: painter.now)
                painter.skip(Self.longAgo)
            }
            painter.isCalm = !self.handsMove
            painter.isPaused = self.paused
            self.painter = painter
            self.director = director
            // From here on the rival's move waits for his hand, and that is all the pause it needs. Before,
            // it kept the one it has off the stage: it never comes while your own piece is still in the air.
            match.rivalStage = { [weak self] uci in
                await self?.rivalActs(uci) ?? 0
            }
            self.onReady?(painter)
        }
    }

    /// The position on the little table: the game's. While you are still picking what a pawn becomes, that
    /// pawn has not left its square: your challenger's hand makes the move once you have.
    private static func table(of game: GameModel) -> String {
        guard game.pendingPromotion != nil else { return game.fen }
        return game.positionFENs.dropLast().last ?? game.fen
    }

    /// Far enough ahead on the scene's clock for anything asked of it to be done.
    private static let longAgo = 30.0

    /// The scene left the screen: the phone turned upright, or the game went away.
    func end() {
        run += 1
        promises += 1
        match?.rivalStage = nil
        match = nil
        reading?.cancel()
        reading = nil
        painter?.stop()
        painter = nil
        director = nil
    }

    /// The app left the screen or came back: the scene's clock waits with it.
    func setPaused(_ paused: Bool) {
        self.paused = paused
        painter?.isPaused = paused
    }

    /// iOS's Reduce Motion was switched.
    func setHandsMove(_ on: Bool) {
        guard on != handsMove else { return }
        handsMove = on
        guard let match, let painter, let director else { return }
        director.setHandsMove(on, fen: Self.table(of: match.game), at: painter.now)
        painter.isCalm = !on
        // The game is over, and the king lies there already.
        if !on, ended { painter.skip(Self.longAgo) }
        painter.stir()
    }

    // MARK: Following the game

    /// The game is won and lost: whether the rival is glad, and how many of the scene's seconds until he shows it,
    /// less than none when he already does. Nil unless one of the two has won.
    var rivalFeels: (glad: Bool, after: Double)? {
        guard let match, let painter, ended, match.isOver, let loser = Self.loser(of: match) else { return nil }
        return (loser == .player, (painter.scene.feels[.rival]?.from ?? painter.now) - painter.now)
    }

    /// The game moved on from `old` to `new`.
    /// - Returns: when that ended it, the seconds until the ending has been seen: the loser's king is down
    ///   and one sees how he feels, or after a draw the last piece stands. Nil otherwise, and without motion,
    ///   where nothing is waited for.
    @discardableResult
    func follow(from old: BroadcastStage.Beat, to new: BroadcastStage.Beat) -> Double? {
        guard let match, let painter, let director else { return nil }
        let now = painter.now
        let fen = Self.table(of: match.game)
        var seen: Double?
        if new.game != old.game {
            run += 1
            promises += 1
            ended = false
            director.newGame(fen: fen, at: now)
        } else {
            if new.ply < old.ply { promises += 1 }
            var last: (uci: String, fenBefore: String, byPlayer: Bool)?
            if new.ply > old.ply, let played = match.game.lastPlayed {
                let byPlayer = match.game.humanColors.contains(played.color)
                last = (uci: played.uci, fenBefore: played.fenBefore, byPlayer: byPlayer)
                if byPlayer { replyNotBefore = now + Self.calmPause(after: played, in: match.game) }
            }
            let followed = director.follow(fen: fen, ply: new.ply, last: last, at: now)
            if case let .played(byPlayer, capture, _, land) = followed, byPlayer, capture, !match.isOver {
                answerCapture(at: land)
            }
        }
        if new.over, !old.over || new.game != old.game {
            ended = true
            let done = director.gameEnded(loser: Self.loser(of: match), at: now)
            if handsMove {
                seen = done.map { ($0 - now) / PuppetPace.current }
            } else {
                // Without motion nobody is seen laying a king down: it simply lies there.
                painter.skip(Self.longAgo)
            }
        }
        painter.stir()
        return seen
    }

    /// Who lost, for the scene: nobody after a draw.
    private static func loser(of match: MatchController) -> PuppetSide? {
        guard let winner = match.winner else { return nil }
        return match.game.humanColors.contains(winner) ? .rival : .player
    }

    /// The hall answers your capture as the piece leaves the little table: first its weather, then,
    /// where an animal stamps, the ground (`PuppetScene.hoofs`).
    private func answerCapture(at land: Double) {
        guard let painter else { return }
        captures += 1
        let run = self.run, promise = promises, capture = captures
        let holds: @MainActor () -> Bool = { [weak self] in
            self?.run == run && self?.promises == promise && self?.captures == capture && self?.ended == false
        }
        Task { @MainActor [weak self, weak painter] in
            await painter?.wait(until: land, while: holds)
            guard holds() else { return }
            self?.onCapture?()
            for hoof in painter?.scene.hoofs ?? [] {
                await painter?.wait(until: land + hoof, while: holds)
                guard holds() else { return }
                self?.onHoof?()
            }
        }
    }

    /// The rival has chosen his move. His hand sets out for the piece; this returns when the big
    /// board should play the move, so that both pieces come down together.
    /// - Returns: how much later than his king a castled rook comes down (`MatchController.rivalStage`).
    private func rivalActs(_ uci: String) async -> TimeInterval {
        guard let match else { return 0 }
        let run = self.run, promise = promises
        // His clock waits while his hand is out.
        let side = match.game.activeColor
        let heldClock = match.clock?.running == side
        if heldClock { match.clock?.hold() }
        defer {
            if heldClock, !match.isSuspended, let clock = match.clock, clock.held {
                let next: Piece.Color? = (!match.game.isGameOver && match.game.plyCount > 0) ? match.game.activeColor : nil
                clock.release(next)
            }
        }
        // Once the scene is gone or the game is over, the move simply lands.
        guard let painter, let director, !ended else { return 0 }
        guard handsMove else {
            // Without motion no hand is waited for, but the reply keeps the pause it has off the
            // stage: it never comes while your own piece is still in the air.
            await painter.wait(until: replyNotBefore) { [weak self] in self?.run == run && self?.promises == promise }
            return 0
        }
        // In the scene's seconds, as everything the director is told.
        let flight = Self.boardFlight(of: uci, in: match.game) * PuppetPace.current
        let playAt = director.rivalChose(uci, fen: match.game.fen, ply: match.game.plyCount, flight: flight, at: painter.now)
        let rookWait = director.staged?.rookWait ?? 0
        painter.stir()
        // Until his hand is nearly down, or until the move is taken back: then nothing is owed to
        // his hand any more, and your clock should not wait for it.
        await painter.wait(until: playAt) { [weak self] in self?.run == run && self?.promises == promise }
        return rookWait / PuppetPace.current
    }

    /// Seconds the rival's reply keeps from your move when no hand is waited for: until your own
    /// piece is down on the big board and has settled (`MatchController.replyPause`), and never
    /// less than a moment's thought.
    static func calmPause(after played: PlayedMove, in game: GameModel) -> TimeInterval {
        let landing = MoveSound.boardIs3D ? SculptedBoardScene.landingDelay(for: played, in: game)
                                          : (UIAccessibility.isReduceMotionEnabled ? 0 : 0.3)
        return max(0.9, max(landing, MatchController.flatGlideSeconds) + MatchController.settleSeconds)
    }

    /// Seconds the big board takes to bring the rival's piece down once `uci` is played, read
    /// before it is played: nothing with Reduce Motion on a flat board, a third of a second for
    /// its glide, and the 3D board's own flight (a knight hops, a capture takes longer).
    static func boardFlight(of uci: String, in game: GameModel) -> TimeInterval {
        guard MoveSound.boardIs3D else { return UIAccessibility.isReduceMotionEnabled ? 0 : 0.3 }
        guard let squares = Notation.squares(of: uci) else { return 0 }
        let promotion = uci.count == 5
        // What it takes: the piece on the square it goes to, or the pawn it passes.
        let taken: Piece.Kind? = captures(uci, in: game) ? (game.piece(at: squares.to)?.kind ?? .pawn) : nil
        return SculptedBoardScene.touchdown(from: squares.from, to: squares.to,
                                            knight: !promotion && game.piece(at: squares.from)?.kind == .knight,
                                            taken: taken, lifted: false)
    }

    /// Whether a move takes a piece, read before it is played: something stands on the square it
    /// goes to, or a pawn leaves its file for the pawn it passes.
    static func captures(_ uci: String, in game: GameModel) -> Bool {
        guard let squares = Notation.squares(of: uci) else { return false }
        if game.piece(at: squares.to) != nil { return true }
        return game.piece(at: squares.from)?.kind == .pawn && uci.first != uci.dropFirst(2).first
    }
}
