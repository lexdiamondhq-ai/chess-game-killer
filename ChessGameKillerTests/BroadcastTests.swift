import AVFoundation
import ChessKit
import SceneKit
import SwiftUI
import UIKit
import XCTest
@testable import ChessGameKiller

/// The King's hall: the phone on its side against the Ashen King. The script that picks each
/// figure's film, where things sit on a sideways phone, the films in the bundle, and the rival's
/// move waiting for his hand. Its picture is saved to SNAPSHOT_DIR as broadcast-*.png.
@MainActor
final class BroadcastTests: XCTestCase {
    // MARK: The films

    func testEveryFilmTheScriptAsksForIsInTheApp() {
        for clip in BroadcastScript.allClips {
            XCTAssertNotNil(Bundle.main.url(forResource: clip.resource, withExtension: "mp4"), "\(clip.resource).mp4 is missing")
        }
        XCTAssertNotNil(BroadcastStage.plate, "The still plate is missing")
        XCTAssertNotNil(Bundle.main.url(forResource: BroadcastScript.skyFilm, withExtension: "mp4"), "The dragons' film is missing")
        for mask in ["broadcast-knight-mask", "broadcast-knight-strip", "broadcast-knight-strip-wide", "broadcast-sky-mask"] {
            XCTAssertNotNil(Bundle.main.path(forResource: mask, ofType: "png"), "\(mask).png is missing")
        }
    }

    func testEveryFilmTheCubsForestAsksForIsInTheApp() {
        for clip in BroadcastScript.clips(in: .cub) {
            XCTAssertNotNil(Bundle.main.url(forResource: clip.resource, withExtension: "mp4"), "\(clip.resource).mp4 is missing")
            XCTAssertTrue(clip.resource.hasPrefix("broadcast-cub-"), clip.resource)
        }
        XCTAssertNotNil(BroadcastStage.still(for: .cub), "The forest's still is missing")
        for mask in BroadcastHall.cub.masks {
            XCTAssertNotNil(Bundle.main.path(forResource: mask, ofType: "png"), "\(mask).png is missing")
        }
    }

    // MARK: The script

    func testAQuietMoveIsANearOrAFarReach() {
        let near = BroadcastScript.playerMoved(uci: "e2e4", color: .white, captured: nil, endsGame: false)
        XCTAssertEqual(near.reach, .knight("near"))
        XCTAssertNil(near.storm)
        XCTAssertEqual(near.kingWaits, 2.6, "The King waits for the challenger's hand to set the piece down")
        let far = BroadcastScript.playerMoved(uci: "f3g5", color: .white, captured: nil, endsGame: false)
        XCTAssertEqual(far.reach, .knight("far"))
        // Black's own side of the board is the high ranks.
        XCTAssertEqual(BroadcastScript.playerMoved(uci: "e7e5", color: .black, captured: nil, endsGame: false).reach, .knight("near"))
        XCTAssertEqual(BroadcastScript.playerMoved(uci: "d5d4", color: .black, captured: nil, endsGame: false).reach, .knight("far"))
    }

    func testACaptureBringsTheStormThatFitsWhatTheKingLost() {
        let cases: [(Piece.Kind, String)] = [(.pawn, "pawn"), (.knight, "piece"), (.bishop, "piece"), (.rook, "piece"), (.queen, "queen")]
        for (kind, storm) in cases {
            let cue = BroadcastScript.playerMoved(uci: "e4d5", color: .white, captured: kind, endsGame: false)
            XCTAssertEqual(cue.reach, .knight("strike-\(storm)"), "\(kind)")
            XCTAssertEqual(cue.then, .knight("pleased-\(storm)"), "\(kind)")
            XCTAssertEqual(cue.storm, .king("loss-\(storm)"), "\(kind)")
            XCTAssertEqual(cue.kingWaits, BroadcastScript.stormDelay + 3.6, accuracy: 0.001, "The sky is quiet again")
        }
    }

    func testACaptureThatEndsTheGameBringsNoStorm() {
        let cue = BroadcastScript.playerMoved(uci: "h5f7", color: .white, captured: .pawn, endsGame: true)
        XCTAssertEqual(cue.reach, .knight("strike"))
        XCTAssertNil(cue.storm)
        XCTAssertNil(cue.then)
    }

    func testTheKingStrikesWhenHeCapturesAndIsPleasedAfter() {
        let capture = BroadcastScript.kingMoves(uci: "d8d5", color: .black, captures: true)
        XCTAssertEqual(capture.reach, .king("strike"))
        XCTAssertEqual(capture.then, .king("pleased"))
        XCTAssertEqual(BroadcastScript.kingMoves(uci: "g8f6", color: .black, captures: false).reach, .king("near"))
        XCTAssertEqual(BroadcastScript.kingMoves(uci: "f6e4", color: .black, captures: false).reach, .king("far"))
    }

    func testEveryReachSaysWhenTheHandSetsThePieceDown() {
        for clip in BroadcastScript.allClips where ["near", "far", "strike"].contains(where: clip.name.hasPrefix) {
            XCTAssertTrue((2.0...3.0).contains(clip.touch ?? 0), "\(clip.resource)")
        }
        XCTAssertNil(BroadcastClip.king("lean").touch)
        XCTAssertNil(BroadcastClip.knight("pleased-pawn").touch)
    }

    /// The strip of table in the challenger's mask shows his film's table, which the storm's
    /// light doesn't reach: it must be gone before the first flash (28 frames into a storm).
    func testTheTableStripIsGoneBeforeTheStormLightsTheTable() throws {
        for loss in BroadcastLoss.allCases {
            let strip = try XCTUnwrap(loss.strike.strip)
            let gone = try XCTUnwrap(strip.to) + 0.18
            XCTAssertLessThan(gone, BroadcastScript.stormDelay + 28.0 / 24.0, "\(loss)")
        }
        XCTAssertNil(BroadcastClip.knight("think").strip)
        XCTAssertNil(BroadcastClip.king("far").strip, "The King's film is never masked")
        XCTAssertEqual(BroadcastClip.knight("lose").strip, BroadcastClip.Strip(wide: true, from: 0, to: nil))
    }

    func testTheEndings() {
        let won = BroadcastScript.ending(playerWon: true)
        XCTAssertEqual(won?.king, .king("lose"))
        XCTAssertEqual(won?.knight, .knight("win"))
        let lost = BroadcastScript.ending(playerWon: false)
        XCTAssertEqual(lost?.king, .king("win"))
        XCTAssertEqual(lost?.knight, .knight("lose"))
        XCTAssertNil(BroadcastScript.ending(playerWon: nil), "A draw has no ending film")
        XCTAssertTrue(BroadcastClip.king("win").holds)
        XCTAssertFalse(BroadcastClip.king("lean").holds)
    }

    func testIdleFilmsAreOnesTheFigureCanBeCutFrom() {
        var script = BroadcastScript()
        var nods = 0
        var last: BroadcastClip?
        var lastKnight: BroadcastClip?
        var knightFilms = Set<BroadcastClip>()
        for _ in 0..<24 {
            let king = script.idle(.king)
            let knight = script.idle(.knight)
            XCTAssertNotEqual(knight, lastKnight, "The challenger never does the same thing twice running")
            lastKnight = knight
            knightFilms.insert(knight)
            XCTAssertFalse(king.isReach || king.holds)
            XCTAssertFalse(knight.isReach || knight.holds)
            XCTAssertEqual(king.figure, .king)
            XCTAssertEqual(knight.figure, .knight)
            if king.name == "nod" {
                nods += 1
                XCTAssertNotEqual(last?.name, "nod", "The King never nods twice running")
            }
            last = king
        }
        XCTAssertGreaterThan(nods, 0)
        XCTAssertGreaterThanOrEqual(knightFilms.count, 7, "The challenger has plenty to do while he waits")
    }

    func testTheChallengerWincesAtALostPieceInAFilmThatCanBeCut() {
        let wince = BroadcastScript.wince
        XCTAssertEqual(wince.figure, .knight)
        XCTAssertFalse(wince.isReach || wince.holds)
        XCTAssertNil(wince.strip, "He stays inside his own shape")
        XCTAssertTrue(BroadcastScript.allClips.contains(wince))
    }

    func testTheDragonsStandAsideOnlyWhereTheSkyIsTheKings() {
        for name in ["loss-pawn", "loss-piece", "loss-queen", "win", "lose"] {
            XCTAssertTrue(BroadcastClip.king(name).ownsSky, name)
        }
        for name in ["lean", "nod", "near", "far", "strike", "pleased"] {
            XCTAssertFalse(BroadcastClip.king(name).ownsSky, name)
        }
        XCTAssertFalse(BroadcastClip.knight("lose").ownsSky, "The challenger's films never reach the sky")
        XCTAssertEqual(BroadcastScript.skyShare, 352.0 / 1080.0, accuracy: 0.0001)
    }

    func testARivalCaptureIsSeenBeforeItIsPlayed() {
        let game = GameModel()
        for move in ["e2e4", "d7d5"] { XCTAssertTrue(game.playEngineMove(move)) }
        XCTAssertTrue(BroadcastScript.captures(uci: "e4d5", in: game))
        XCTAssertFalse(BroadcastScript.captures(uci: "e4e5", in: game))
        // En passant: the pawn lands on an empty square.
        for move in ["e4e5", "f7f5"] { XCTAssertTrue(game.playEngineMove(move)) }
        XCTAssertTrue(BroadcastScript.captures(uci: "e5f6", in: game))
        XCTAssertFalse(BroadcastScript.captures(uci: "g1f3", in: game))
    }

    // MARK: The Cub's forest

    func testEveryRivalHasHisOwnScene() {
        XCTAssertEqual(BroadcastHall(.grandmaster), .ashenKing)
        XCTAssertEqual(BroadcastHall(.beginner), .cub)
        XCTAssertEqual(BroadcastHall(.novice), .apprentice)
        XCTAssertEqual(BroadcastHall(.casual), .hunter)
        XCTAssertEqual(BroadcastHall(.club), .berserker)
        XCTAssertEqual(BroadcastHall(.expert), .lionheart)
        XCTAssertEqual(Set(MatchController.Level.allCases.compactMap { BroadcastHall($0) }).count, BroadcastHall.allCases.count)
    }

    func testTheCubIsUpsetWhenHeLosesAPiece() {
        let cue = BroadcastScript.playerMoved(uci: "e4d5", color: .white, captured: .queen, endsGame: false, in: .cub)
        XCTAssertEqual(cue.reach, .knight("strike", in: .cub))
        XCTAssertEqual(cue.then, .knight("pleased", in: .cub))
        XCTAssertEqual(cue.storm, .king("upset", in: .cub), "No storm in the forest: the Cub's face answers")
        let touch = try? XCTUnwrap(cue.reach.touch)
        XCTAssertEqual(cue.stormAfter, touch ?? -1, accuracy: 0.001, "He is upset as the piece goes down")
        XCTAssertEqual(cue.kingWaits, (touch ?? 0) + BroadcastClip.king("upset", in: .cub).settles, accuracy: 0.001)
        let quiet = BroadcastScript.playerMoved(uci: "e2e4", color: .white, captured: nil, endsGame: false, in: .cub)
        XCTAssertEqual(quiet.reach, .knight("near", in: .cub))
        XCTAssertNil(quiet.storm)
        XCTAssertEqual(BroadcastScript.kingMoves(uci: "d8d5", color: .black, captures: true, in: .cub).then, .king("pleased", in: .cub))
    }

    func testEveryForestReachSaysWhenTheHandSetsThePieceDown() {
        for clip in BroadcastScript.clips(in: .cub) where ["near", "far", "strike"].contains(clip.name) {
            XCTAssertTrue((2.0...3.0).contains(clip.touch ?? 0), clip.resource)
            XCTAssertNil(clip.strip, "The forest's mask already holds his side of the table")
        }
        XCTAssertFalse(BroadcastClip.king("win", in: .cub).ownsSky, "No dragons in the forest")
    }

    func testTheCubsEndingHoldsBothPlayers() {
        let won = BroadcastScript.ending(playerWon: true, in: .cub)
        XCTAssertEqual(won?.king, .king("lose", in: .cub))
        XCTAssertNil(won?.knight, "The knight's film stands aside")
        XCTAssertEqual(BroadcastScript.ending(playerWon: false, in: .cub)?.king, .king("win", in: .cub))
        XCTAssertNil(BroadcastScript.ending(playerWon: nil, in: .cub))
        XCTAssertEqual(BroadcastHall.cub.result(playerWon: true), "The Cub is beaten")
    }

    func testTheForestsIdlesNeverRepeatAndItsBreathIsTenSeconds() {
        var script = BroadcastScript(hall: .cub)
        var last: [BroadcastClip.Figure: BroadcastClip] = [:]
        for _ in 0..<12 {
            for figure in [BroadcastClip.Figure.king, .knight] {
                let clip = script.idle(figure)
                XCTAssertEqual(clip.hall, .cub)
                XCTAssertNotEqual(clip, last[figure])
                XCTAssertFalse(clip.isReach || clip.holds)
                last[figure] = clip
            }
        }
        XCTAssertEqual(BroadcastClip.king("think", in: .cub).handover, 232.0 / 24.0, accuracy: 0.001)
        XCTAssertEqual(BroadcastClip.king("lean", in: .cub).handover, BroadcastScript.handover, accuracy: 0.001)
        XCTAssertEqual(BroadcastClip.king("think").handover, BroadcastScript.handover, accuracy: 0.001)
    }

    func testTheForestsBoardStaysBetweenTheHeads() {
        for size in Self.phones {
            let layout = BroadcastLayout(size: size, hall: .cub)
            for aspect in [CGFloat(1.01), 1.3] {
                let board = layout.boardFrame(aspect: aspect)
                XCTAssertEqual(board.midX, layout.sceneFrame.minX + 905 * layout.scale, accuracy: 0.5, "In the gap between the heads")
                XCTAssertLessThanOrEqual(board.width, 637 * layout.scale + 0.5)
                XCTAssertLessThanOrEqual(board.maxY, layout.y(aspect < 1.1 ? 660 : 550) + 0.5, "Above the pieces on the stump")
                XCTAssertGreaterThan(board.width / 9, 23, "Squares a finger can find")
            }
        }
    }

    /// A win with help, or from a set-up position, beats nobody: the scene says who won, and no more.
    func testAWinThatBeatsNobodyNamesNobody() {
        for hall in BroadcastHall.allCases {
            XCTAssertEqual(hall.result(playerWon: true, beatsRival: false), "You win", hall.rawValue)
            XCTAssertEqual(hall.result(playerWon: false, beatsRival: false), hall.result(playerWon: false), hall.rawValue)
            XCTAssertEqual(hall.result(playerWon: nil, beatsRival: false), "Drawn", hall.rawValue)
        }
    }

    // MARK: The other rivals' scenes

    private static let painted: [BroadcastHall] = [.apprentice, .hunter, .berserker, .lionheart]

    func testEveryFilmTheOtherRivalsScenesAskForIsInTheApp() {
        for hall in Self.painted {
            for clip in BroadcastScript.clips(in: hall) {
                XCTAssertNotNil(Bundle.main.url(forResource: clip.resource, withExtension: "mp4"), "\(clip.resource).mp4 is missing")
                XCTAssertTrue(clip.resource.hasPrefix("broadcast-\(hall.rawValue)-"), clip.resource)
            }
            XCTAssertNotNil(BroadcastStage.still(for: hall), "\(hall)'s still is missing")
            for mask in hall.masks {
                XCTAssertNotNil(Bundle.main.path(forResource: mask, ofType: "png"), "\(mask).png is missing")
            }
            for name in hall.answers {
                XCTAssertTrue(BroadcastScript.clips(in: hall).contains(.king(name, in: hall)), "\(hall) \(name)")
            }
        }
    }

    func testTheHuntersHorseAnswersEachLostPieceInTurnAndHeIsUpsetAfter() {
        var script = BroadcastScript(hall: .hunter)
        let answers = (0..<4).map { _ in script.answer() }
        XCTAssertEqual(answers, ["horse-shake", "horse-stamp", "horse-stomp", "horse-shake"])
        let cue = BroadcastScript.playerMoved(uci: "e4d5", color: .white, captured: .pawn, endsGame: false,
                                              in: .hunter, answer: "horse-stamp")
        XCTAssertEqual(cue.reach, .knight("strike", in: .hunter))
        XCTAssertEqual(cue.then, .knight("pleased", in: .hunter))
        XCTAssertEqual(cue.storm, .king("horse-stamp", in: .hunter))
        XCTAssertEqual(cue.stormThen, .king("upset", in: .hunter))
        XCTAssertNil(cue.knightStorm)
        XCTAssertEqual(cue.stormAfter, BroadcastClip.knight("strike", in: .hunter).touch ?? -1, accuracy: 0.001)
    }

    func testTheBerserkersBullStampsAtEveryLostPiece() {
        var script = BroadcastScript(hall: .berserker)
        XCTAssertEqual((0..<3).map { _ in script.answer() }, ["bull", "bull", "bull"])
    }

    func testTheApprenticeIsSimplyUpset() {
        let cue = BroadcastScript.playerMoved(uci: "e4d5", color: .white, captured: .knight, endsGame: false, in: .apprentice)
        XCTAssertEqual(cue.storm, .king("upset", in: .apprentice))
        XCTAssertNil(cue.stormThen)
    }

    func testTheLionheartsLightningLightsBothSidesOnceTheKnightsHandIsBack() {
        var script = BroadcastScript(hall: .lionheart)
        XCTAssertEqual((0..<4).map { _ in script.answer() }, ["lightning", "upset", "flames", "upset"], "Now and then, not every time")
        let cue = BroadcastScript.playerMoved(uci: "e4d5", color: .white, captured: .rook, endsGame: false,
                                              in: .lionheart, answer: "lightning")
        XCTAssertEqual(cue.storm, .king("lightning", in: .lionheart))
        XCTAssertEqual(cue.knightStorm, .knight("lightning", in: .lionheart))
        XCTAssertNil(cue.then, "The lightning takes the knight's next film")
        let strike = BroadcastClip.knight("strike", in: .lionheart)
        XCTAssertGreaterThan(cue.stormAfter, strike.touch ?? 0, "His hand has set the piece down")
        XCTAssertLessThan(cue.stormAfter, strike.handover, "Before his own film moves on")
        XCTAssertGreaterThan(cue.kingWaits, cue.stormAfter + 3, "The Lionheart lets the lightning fade first")
    }

    func testTheOtherScenesPlayLikeTheForest() {
        for hall in Self.painted {
            XCTAssertTrue(hall.rivalEndingsShowBoth)
            XCTAssertFalse(hall.hasSky)
            XCTAssertNil(BroadcastScript.ending(playerWon: true, in: hall)?.knight)
            XCTAssertEqual(BroadcastClip.king("think", in: hall).frames, 240)
            for clip in BroadcastScript.clips(in: hall) where ["near", "far", "strike"].contains(clip.name) {
                XCTAssertNotNil(clip.touch, clip.resource)
                XCTAssertNil(clip.strip)
            }
            XCTAssertTrue(hall.result(playerWon: true).hasSuffix("is beaten"))
            var script = BroadcastScript(hall: hall)
            var last: [BroadcastClip.Figure: BroadcastClip] = [:]
            for _ in 0..<8 {
                for figure in [BroadcastClip.Figure.king, .knight] {
                    let clip = script.idle(figure)
                    XCTAssertNotEqual(clip, last[figure])
                    XCTAssertFalse(clip.isReach || clip.holds)
                    last[figure] = clip
                }
            }
            for size in Self.phones {
                let layout = BroadcastLayout(size: size, hall: hall)
                for aspect in [CGFloat(1.01), 1.3] {
                    let board = layout.boardFrame(aspect: aspect)
                    XCTAssertEqual(board.midX, layout.sceneFrame.minX + 905 * layout.scale, accuracy: 0.5, "In the gap between the heads")
                    XCTAssertLessThanOrEqual(board.width, 637 * layout.scale + 0.5)
                    XCTAssertGreaterThan(board.width / 9, 23, "Squares a finger can find")
                }
            }
        }
    }

    // MARK: The answers are over before the rival moves

    /// Each film is as long as the script takes it to be, or the next one would come late, over a still picture.
    func testEveryFilmIsAsLongAsTheScriptSays() async throws {
        for hall in BroadcastHall.allCases {
            for clip in BroadcastScript.clips(in: hall) {
                let film = try XCTUnwrap(Bundle.main.url(forResource: clip.resource, withExtension: "mp4"), clip.resource)
                let seconds = try await AVURLAsset(url: film).load(.duration).seconds
                XCTAssertEqual(seconds, Double(clip.frames) / 24, accuracy: 0.06, clip.resource)
            }
        }
    }

    /// The rival's own move fades in over his answer to a lost piece, so by then the answer is over, and he
    /// doesn't keep you waiting for it either. The Berserker's bull used to vanish in the middle of his stamp
    /// (Alex, 2026-12-24).
    func testTheRivalsAnswerIsOverWhenHeMoves() async throws {
        for hall in BroadcastHall.allCases where hall != .ashenKing {
            for name in Set(hall.answers).sorted() {
                let clip = BroadcastClip.king(name, in: hall)
                let cue = BroadcastScript.playerMoved(uci: "e4d5", color: .white, captured: .knight, endsGame: false,
                                                      in: hall, answer: name)
                XCTAssertEqual(cue.storm, clip)
                XCTAssertEqual(cue.kingWaits, cue.stormAfter + clip.settles, accuracy: 0.001, clip.resource)
                XCTAssertLessThanOrEqual(clip.settles, clip.handover, clip.resource)
                XCTAssertLessThanOrEqual(clip.settles, 3.6, "\(clip.resource) keeps you waiting")

                // How much of his side of the picture is not yet as the film leaves it.
                let moves = Int(clip.settles * 24)
                let film = try await Self.pictures(of: clip, at: [clip.frames - 1, moves] + stride(from: 12, to: moves, by: 6))
                let busiest = try XCTUnwrap(film.dropFirst(2).map { Self.changed($0, film[0]) }.max())
                XCTAssertGreaterThan(busiest, 0.005, "\(clip.resource) shows nothing")
                XCTAssertLessThan(Self.changed(film[1], film[0]), busiest * 0.4, "\(clip.resource) is still going when he moves")
            }
        }
    }

    /// A hand that is home again can be cut to the next film. Cut while it is out, it jumps.
    func testTheHandIsHomeWhenTheScriptSays() async throws {
        for hall in BroadcastHall.allCases where hall != .ashenKing {
            for clip in BroadcastScript.clips(in: hall) where clip.isReach {
                let touch = try XCTUnwrap(clip.touch), home = try XCTUnwrap(clip.home)
                let film = try await Self.pictures(of: clip, at: [clip.frames - 1, Int(touch * 24), Int((home * 24).rounded(.up))])
                let out = Self.changed(film[1], film[0], by: clip.figure)
                XCTAssertGreaterThan(out, 0.005, "\(clip.resource) never puts a hand out")
                XCTAssertLessThan(Self.changed(film[2], film[0], by: clip.figure), out * 0.4, "\(clip.resource) still has a hand out")
            }
        }
    }

    // MARK: Taking a move back

    /// Played straight on, your next move always finds your challenger's hand home and the rival free,
    /// so every move gets a reach of its own. Only a move taken back can come sooner.
    func testPlayedStraightOnNobodyIsStillBusy() throws {
        for hall in BroadcastHall.allCases {
            let reaches = BroadcastScript.clips(in: hall).filter(\.isReach)
            let soonest = try XCTUnwrap(reaches.filter { $0.figure == .king }.compactMap(\.touch).min())
            for clip in reaches {
                let home = try XCTUnwrap(clip.home), touch = try XCTUnwrap(clip.touch)
                XCTAssertLessThan(home, clip.handover, clip.resource)
                // His move lands once your piece is down and his own hand has reached his.
                if clip.figure == .knight { XCTAssertLessThan(home, touch + soonest, clip.resource) }
            }
        }
        let quiet = BroadcastScript.playerMoved(uci: "e2e4", color: .white, captured: nil, endsGame: false, in: .berserker)
        XCTAssertEqual(quiet.after(busy: -3), quiet)
    }

    /// Undo, and a new move at once: his hand, or his bull, is still on its way for the move that was
    /// taken back. It is over before he answers the new one.
    func testWhatATakenBackMoveSetGoingIsOverFirst() {
        let quiet = BroadcastScript.playerMoved(uci: "e2e4", color: .white, captured: nil, endsGame: false, in: .berserker)
        XCTAssertEqual(quiet.after(busy: 4).kingWaits, 4)

        let taken = BroadcastScript.playerMoved(uci: "e4d5", color: .white, captured: .knight, endsGame: false,
                                                in: .berserker, answer: "bull")
        XCTAssertEqual(taken.after(busy: 1), taken, "By the time the piece is down the bull stands still anyway")
        let late = taken.after(busy: taken.stormAfter + 1.5)
        XCTAssertEqual(late.stormAfter, taken.stormAfter + 1.5, accuracy: 0.001)
        XCTAssertEqual(late.kingWaits, taken.kingWaits + 1.5, accuracy: 0.001, "He still gets his whole stamp")
        XCTAssertEqual(late.reach, taken.reach)
    }

    private static let small = (width: 192, height: 108)

    /// Small grey pictures of a film at these frames.
    private static func pictures(of clip: BroadcastClip, at frames: [Int]) async throws -> [[UInt8]] {
        let url = try XCTUnwrap(Bundle.main.url(forResource: clip.resource, withExtension: "mp4"), clip.resource)
        let film = AVAssetImageGenerator(asset: AVURLAsset(url: url))
        film.requestedTimeToleranceBefore = .zero
        film.requestedTimeToleranceAfter = .zero
        film.maximumSize = CGSize(width: small.width, height: small.height)
        var pictures: [[UInt8]] = []
        for frame in frames {
            let image = try await film.image(at: CMTime(value: CMTimeValue(frame), timescale: 24)).image
            var grey = [UInt8](repeating: 0, count: small.width * small.height)
            grey.withUnsafeMutableBytes { bytes in
                let context = CGContext(data: bytes.baseAddress, width: small.width, height: small.height, bitsPerComponent: 8,
                                        bytesPerRow: small.width, space: CGColorSpaceCreateDeviceGray(),
                                        bitmapInfo: CGImageAlphaInfo.none.rawValue)
                context?.draw(image, in: CGRect(x: 0, y: 0, width: small.width, height: small.height))
            }
            pictures.append(grey)
        }
        return pictures
    }

    /// The share of a player's half of the picture that plainly differs between two pictures.
    private static func changed(_ one: [UInt8], _ other: [UInt8], by figure: BroadcastClip.Figure = .king) -> Double {
        let half = one.indices.filter { ($0 % small.width >= small.width / 2) == (figure == .king) }
        return Double(half.filter { abs(Int(one[$0]) - Int(other[$0])) > 24 }.count) / Double(half.count)
    }

    // MARK: The layout

    /// An iPhone 17 Pro, a Pro Max and an iPhone SE on their sides.
    private static let phones = [CGSize(width: 874, height: 402), CGSize(width: 956, height: 440), CGSize(width: 667, height: 375)]

    /// The two faces in each scene's still, in the film's pixels.
    private static let faces: [BroadcastHall: (knight: CGRect, rival: CGRect)] = [
        .ashenKing: (CGRect(x: 400, y: 395, width: 116, height: 160), CGRect(x: 1345, y: 300, width: 135, height: 150)),
        .cub: (CGRect(x: 390, y: 300, width: 137, height: 205), CGRect(x: 1238, y: 480, width: 102, height: 95)),
        .apprentice: (CGRect(x: 390, y: 300, width: 137, height: 215), CGRect(x: 1262, y: 465, width: 83, height: 95)),
        .hunter: (CGRect(x: 390, y: 300, width: 137, height: 210), CGRect(x: 1250, y: 490, width: 80, height: 85)),
        .berserker: (CGRect(x: 390, y: 300, width: 137, height: 210), CGRect(x: 1238, y: 505, width: 92, height: 85)),
        .lionheart: (CGRect(x: 390, y: 300, width: 137, height: 210), CGRect(x: 1232, y: 280, width: 108, height: 160))
    ]

    /// The board is a third bigger than it was (Alex, 2026-12-22), and in every scene, standing
    /// or flat, its squares still reach neither face.
    func testTheBiggerBoardLeavesBothFacesInSight() throws {
        for hall in BroadcastHall.allCases {
            let faces = try XCTUnwrap(Self.faces[hall])
            for size in Self.phones {
                let layout = BroadcastLayout(size: size, hall: hall)
                for framing in [SculptedCamera.Framing.standing, .seated] {
                    let board = layout.boardFrame(aspect: framing.aspect)
                    let camera = SculptedCamera.fitted(aspect: Float(framing.aspect), flipped: false, framing: framing)
                    for (face, side) in [(faces.knight, Float(-4)), (faces.rival, Float(4))] {
                        // The board's edge on that side, leaning in toward the far rank.
                        let near: CGPoint = camera.screenPoint(SIMD3<Float>(side, 0, 4), in: board.size)
                        let far: CGPoint = camera.screenPoint(SIMD3<Float>(side, 0, -4), in: board.size)
                        for sceneY in stride(from: face.minY, through: face.maxY, by: 5) {
                            let y: CGFloat = layout.y(sceneY) - board.minY
                            guard y >= far.y, y <= near.y else { continue }
                            let along: CGFloat = (y - far.y) / max(near.y - far.y, 1)
                            let edge: CGFloat = board.minX + far.x + (near.x - far.x) * along
                            let sceneX: CGFloat = (edge - layout.sceneFrame.minX) / layout.scale
                            if side < 0 {
                                XCTAssertGreaterThan(sceneX, face.maxX, "\(hall), \(framing): the knight's face")
                            } else {
                                XCTAssertLessThan(sceneX, face.minX, "\(hall), \(framing): the rival's face")
                            }
                        }
                    }
                }
            }
        }
    }

    func testThePictureFillsASidewaysPhoneAndKeepsItsSides() {
        for size in Self.phones {
            let layout = BroadcastLayout(size: size)
            let scene = layout.sceneFrame
            XCTAssertEqual(scene.width / scene.height, 16.0 / 9.0, accuracy: 0.001)
            XCTAssertEqual(scene.minX, 0, accuracy: 0.5, "The dragons at the sides stay in the picture")
            XCTAssertEqual(scene.width, size.width, accuracy: 0.5)
            XCTAssertLessThanOrEqual(scene.minY, 0.5)
            XCTAssertGreaterThanOrEqual(scene.maxY, size.height - 0.5)
        }
    }

    func testTheBoardSitsBetweenTheTwoHeadsAboveTheTable() {
        for size in Self.phones {
            let layout = BroadcastLayout(size: size)
            for aspect in [CGFloat(1.01), 1.3] {
                let board = layout.boardFrame(aspect: aspect)
                XCTAssertEqual(board.midX, size.width / 2, accuracy: 0.5)
                XCTAssertGreaterThanOrEqual(board.minY, aspect < 1.1 ? 8 : 4)
                XCTAssertEqual(board.width / board.height, aspect, accuracy: 0.01)
                // Above the pieces on the table.
                XCTAssertLessThanOrEqual(board.width, 813 * layout.scale + 0.5)
                XCTAssertLessThanOrEqual(board.maxY, layout.y(aspect < 1.1 ? 733 : 690) + 0.5)
                XCTAssertGreaterThan(board.width / 9, 26, "Squares a finger can find, even on the smallest phone")
            }
        }
    }

    // MARK: The rival's move waits for his hand

    func testTheRivalsMoveLandsWhenTheStageSaysSo() async throws {
        let match = MatchController(engine: FakeEngine(), sounds: nil)
        var asked: [String] = []
        var release = false
        match.rivalStage = { uci in
            asked.append(uci)
            while !release, !Task.isCancelled { try? await Task.sleep(for: .milliseconds(10)) }
        }
        match.start(.init(opponent: .computer, playerColor: .white, level: .grandmaster))
        match.tap(.e2)
        match.tap(.e4)
        try await Task.sleep(for: .milliseconds(700))
        XCTAssertEqual(asked.count, 1, "The stage is handed the move the rival chose")
        XCTAssertEqual(match.game.plyCount, 1, "The move waits for the King's hand")
        release = true
        let deadline = ContinuousClock.now + .seconds(5)
        while match.game.plyCount < 2, ContinuousClock.now < deadline { try? await Task.sleep(for: .milliseconds(20)) }
        XCTAssertEqual(match.game.plyCount, 2)
        XCTAssertEqual(match.game.lastPlayed?.uci, asked.first)
    }

    /// You look at the Control Center while his hand is on a piece. Back in the game he moves that very piece:
    /// the engine, asked again, might well choose another.
    func testAfterAGlanceAwayHeGoesOnWithTheMoveHeWasMaking() async throws {
        let engine = FakeEngine()
        let match = MatchController(engine: engine, sounds: nil)
        var asked: [String] = []
        var release = false
        match.rivalStage = { uci in
            asked.append(uci)
            while !release, !Task.isCancelled { try? await Task.sleep(for: .milliseconds(10)) }
        }
        func wait(_ what: String, until done: () -> Bool) async {
            let deadline = ContinuousClock.now + .seconds(10)
            while !done(), ContinuousClock.now < deadline { try? await Task.sleep(for: .milliseconds(20)) }
            XCTAssertTrue(done(), what)
        }
        match.start(.init(opponent: .computer, playerColor: .white, level: .grandmaster))
        match.tap(.e2)
        match.tap(.e4)
        await wait("his hand sets out") { asked.count == 1 }
        let thought = await engine.moveRequests
        match.suspend()
        try await Task.sleep(for: .milliseconds(100))
        XCTAssertEqual(match.game.plyCount, 1, "Nothing lands while nobody looks")
        match.resume()
        await wait("his hand goes on") { asked.count == 2 }
        release = true
        await wait("the move lands") { match.game.plyCount == 2 }
        XCTAssertEqual(match.game.lastPlayed?.uci, asked.first)
        XCTAssertEqual(Set(asked).count, 1)
        let thoughtInAll = await engine.moveRequests
        XCTAssertEqual(thoughtInAll, thought, "He doesn't think again")
    }

    /// A pawn on the last rank has moved once you have picked what it becomes: no hand sets out for it
    /// before, and one that steps back never moved.
    func testAPawnHasMovedOnceYouHavePickedWhatItBecomes() throws {
        let match = MatchController(engine: nil, sounds: nil)
        let position = try XCTUnwrap(Position(fen: "7k/P7/8/8/8/8/8/K7 w - - 0 1"))
        match.start(.init(opponent: .computer, playerColor: .white, level: .beginner), from: position)
        let before = BroadcastStage.Beat(match)
        for picks in [false, true] {
            match.tap(.a7)
            match.tap(.a8)
            XCTAssertNotNil(match.game.pendingPromotion)
            XCTAssertEqual(BroadcastStage.Beat(match), before, "You are still picking")
            if picks { match.promote(to: .queen) } else { match.cancelPromotion() }
            XCTAssertNil(match.game.pendingPromotion)
            XCTAssertEqual(BroadcastStage.Beat(match).ply, before.ply + (picks ? 1 : 0))
        }
        XCTAssertEqual(match.game.lastPlayed?.uci, "a7a8q")
    }

    func testANewGameDropsAMoveStillBeingActedOut() async throws {
        let match = MatchController(engine: FakeEngine(), sounds: nil)
        var release = false
        match.rivalStage = { _ in
            while !release, !Task.isCancelled { try? await Task.sleep(for: .milliseconds(10)) }
        }
        match.start(.init(opponent: .computer, playerColor: .white, level: .grandmaster))
        match.tap(.e2)
        match.tap(.e4)
        try await Task.sleep(for: .milliseconds(600))
        match.rivalStage = nil
        match.start(.init(opponent: .computer, playerColor: .white, level: .grandmaster))
        release = true
        try await Task.sleep(for: .milliseconds(300))
        XCTAssertEqual(match.game.plyCount, 0, "The old game's move never lands in the new one")
    }

    // MARK: The films on the screen

    /// No film follows an ending, so it has one chance to come up. When a busy Mac made it miss that,
    /// your challenger stepped aside for a film that wasn't there, and the sky was drawn over his head.
    func testAnEndingComesUpAndHolds() throws {
        let (view, window) = try filmView()
        defer {
            view.stop()
            window.isHidden = true
        }
        let ending = BroadcastClip.king("lose", in: .berserker)
        var came = 0
        view.show(try url(of: ending), clip: ending, fade: 0.1, handover: nil) { came += 1 }
        XCTAssertTrue(view.shown.isEmpty, "Nothing is on show before it plays")
        wait(until: { came > 0 }, "The ending never came up")
        XCTAssertEqual(view.shown.map(\.clip), [ending])
        // One that is called off before it plays says nothing.
        view.show(try url(of: ending), clip: ending, fade: 0.1, handover: nil) { came += 1 }
        view.setAside(true, over: 0)
        RunLoop.main.run(until: Date().addingTimeInterval(1))
        XCTAssertEqual(came, 1)
    }

    /// His other films are black where the strip of table is, so it opens by the clock of the film
    /// that has his arm out, however late that one comes up.
    func testTheTableStripFollowsTheFilmsOwnClock() throws {
        let (view, window) = try filmView(masks: [UIImage(), UIImage(), UIImage()])
        defer {
            view.stop()
            window.isHidden = true
        }
        let reach = BroadcastClip.knight("near")
        let strip = try XCTUnwrap(reach.strip)
        view.show(try url(of: reach), clip: reach, fade: 0.1, handover: nil)
        XCTAssertEqual(view.openStrips, [])
        wait(until: {
            let seconds = view.shown.last?.seconds ?? 0
            if seconds < strip.from - 0.1 { XCTAssertEqual(view.openStrips, [], "At \(seconds)") }
            return seconds > strip.from + 0.3
        }, "The film never played")
        XCTAssertEqual(view.openStrips, [0])
    }

    private func filmView(masks: [UIImage] = []) throws -> (BroadcastFilmView, UIWindow) {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 384, height: 216)
        let view = BroadcastFilmView(masks: masks)
        view.frame = window.bounds
        window.addSubview(view)
        window.isHidden = false
        return (view, window)
    }

    private func url(of clip: BroadcastClip) throws -> URL {
        try XCTUnwrap(Bundle.main.url(forResource: clip.resource, withExtension: "mp4"), clip.resource)
    }

    private func wait(until done: () -> Bool, _ trouble: String, file: StaticString = #filePath, line: UInt = #line) {
        let deadline = Date().addingTimeInterval(30)
        while !done() {
            guard Date() < deadline else { return XCTFail(trouble, file: file, line: line) }
            RunLoop.main.run(until: Date().addingTimeInterval(0.02))
        }
    }

    // MARK: Turning the phone

    func testAScreenOverTheGameKeepsThePhoneUpright() {
        // Review game, opened on a finished game against the Ashen King: turning the phone
        // swapped the game for the hall beneath and closed the review with it.
        AppOrientation.allowLandscape(true)
        XCTAssertTrue(AppOrientation.allowsLandscape)
        AppOrientation.cover("review", up: true)
        XCTAssertFalse(AppOrientation.allowsLandscape, "The phone stays upright while Review game is up")
        AppOrientation.cover("review", up: true)
        AppOrientation.cover("review", up: false)
        XCTAssertTrue(AppOrientation.allowsLandscape, "Closed, the hall is a turn away again")
        AppOrientation.cover("think", up: true)
        AppOrientation.allowLandscape(false)
        AppOrientation.cover("think", up: false)
        XCTAssertFalse(AppOrientation.allowsLandscape, "Away from the Ashen King nothing turns")
    }

    // MARK: The picture

    /// The hall on a sideways iPhone, Tilted and Flat, over the still plate (the films don't
    /// play under test), with clocks running. Every rival but the King lets you ask for a hint: it
    /// glows on the board, and its words hang under it.
    func testPictureOfTheHall() throws {
        let defaults = UserDefaults.standard
        let keys = ["boardTheme", "sculpted3D", "matchRival", BoardTilt.storageKey, "showBestMoves", "hintsHidden"]
        let saved = keys.map { defaults.object(forKey: $0) }
        defer {
            for (key, value) in zip(keys, saved) {
                if let value { defaults.set(value, forKey: key) } else { defaults.removeObject(forKey: key) }
            }
        }
        defaults.set(BoardTheme.ID.gilded.rawValue, forKey: "boardTheme")
        defaults.set(true, forKey: "sculpted3D")
        defaults.set(false, forKey: "matchRival")
        defaults.set(true, forKey: "showBestMoves")
        defaults.set(false, forKey: "hintsHidden")
        for tilt in [BoardTilt.tilted, .flat] {
            defaults.set(tilt.rawValue, forKey: BoardTilt.storageKey)
            for level in MatchController.Level.allCases {
                let hall = try XCTUnwrap(BroadcastHall(level))
                let match = try halfwayIn(level)
                let name = hall == .ashenKing ? "broadcast-\(tilt.rawValue)" : "broadcast-\(hall.rawValue)-\(tilt.rawValue)"
                try picture(BroadcastView(match: match, theme: .named(.gilded)), name)
                XCTAssertEqual(match.canUndo, level.allowsHelp)
                XCTAssertEqual(match.bestHint.map { HintWords.phrase(for: $0, in: match.game) },
                               level.allowsHelp ? "Knight takes the pawn" : nil)
            }
        }
        // The smallest phone, where the words come closest to the table.
        try picture(BroadcastView(match: halfwayIn(.club), theme: .named(.gilded)), "broadcast-berserker-small", on: Self.phones[2])
    }

    /// Five moves in, with yours to make. The coach would take the pawn.
    private func halfwayIn(_ level: MatchController.Level) throws -> MatchController {
        let moves = Showcase.moves.prefix(10)
        let ahead = GameModel()
        for move in moves { XCTAssertTrue(ahead.playEngineMove(move)) }
        let engine = FakeEngine(scripted: [ahead.fen: [EngineLine(moves: ["g5f7"], evaluation: .centipawns(80)),
                                                       EngineLine(moves: ["d2d4"], evaluation: .centipawns(30))]])
        let match = MatchController(engine: engine, sounds: nil)
        match.start(MatchController.Setup(level: level, timeControl: .blitz5))
        for move in moves { _ = match.game.playEngineMove(move) }
        return match
    }

    private func picture(_ view: some View, _ name: String, on phone: CGSize = BroadcastTests.phones[0]) throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(origin: .zero, size: phone)
        window.rootViewController = UIHostingController(rootView: view)
        window.makeKeyAndVisible()
        RunLoop.main.run(until: Date().addingTimeInterval(3))
        window.layoutIfNeeded()
        // SceneKit draws with Metal, which drawHierarchy leaves out: the 3D board is covered
        // with a picture of itself first.
        let covers = Self.sceneViews(in: window).map { view in
            let cover = UIImageView(image: view.snapshot())
            cover.frame = view.bounds
            view.addSubview(cover)
            return cover
        }
        let image = UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        covers.forEach { $0.removeFromSuperview() }
        if let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"], let data = image.pngData() {
            try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
            try data.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
        }
        window.isHidden = true
    }

    private static func sceneViews(in view: UIView) -> [SCNView] {
        ((view as? SCNView).map { [$0] } ?? []) + view.subviews.flatMap { sceneViews(in: $0) }
    }
}
