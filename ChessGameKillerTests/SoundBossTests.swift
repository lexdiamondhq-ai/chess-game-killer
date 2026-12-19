import ChessKit
import XCTest
@testable import ChessGameKiller

/// Home's strings, standing in for the real ones: what the boss last asked of them.
@MainActor
private final class FakeStrings: HomeBed {
    private(set) var playing = false
    private(set) var hushes = 0
    private(set) var pickUps = 0

    func play(_ wanted: Bool) { playing = wanted }
    func hush() { hushes += 1 }
    func pickUp() { pickUps += 1 }
}

/// A rival's theme, standing in for the real one.
@MainActor
private final class FakeTheme: RivalBed {
    private(set) var playing: SoundFight?
    /// How long each fade to silence took, for the ones that silenced a playing theme.
    private(set) var fades: [TimeInterval] = []
    private(set) var hushes = 0
    private(set) var pickUps = 0
    private(set) var steps: [TimeInterval] = []

    func play(_ fight: SoundFight) { playing = fight }
    func rest(fade: TimeInterval) {
        if playing != nil { fades.append(fade) }
        playing = nil
    }
    func hush() { hushes += 1 }
    func stepBack(after delay: TimeInterval) { steps.append(delay) }
    func pickUp() { pickUps += 1 }
}

/// What music plays under the app is decided in one place (`SoundBoss`): Home's strings, a
/// rival's theme that follows the fight, or nothing while a screen or a voice is over it.
@MainActor
final class SoundBossTests: XCTestCase {
    private let hunter = SoundFight(game: 1, level: .casual, heat: .calm)

    private func stage(home: Bool = false, covers: Set<SoundCover> = [], fight: SoundFight? = nil) -> SoundStage {
        SoundStage(homeUp: home, covers: covers, fight: fight)
    }

    private func tapMove(_ match: MatchController, _ move: String) {
        match.tap(Square(String(move.prefix(2))))
        match.tap(Square(String(move.suffix(2))))
    }

    // MARK: The rule

    func testTheRuleOfWhatPlays() {
        XCTAssertEqual(SoundScore(for: stage()), .quiet, "the game screen with no rival game being played")
        XCTAssertEqual(SoundScore(for: stage(home: true)), .home)
        XCTAssertEqual(SoundScore(for: stage(fight: hunter)), .rival(hunter))
        // A game begins while Home is still sliding away: the rival's theme, not both.
        XCTAssertEqual(SoundScore(for: stage(home: true, fight: hunter)), .rival(hunter))

        // Anything over the music rests it, whoever put it there.
        let covers: [SoundCover] = [.screen, .hall, .introFilm, .voice, .hello]
        for cover in covers {
            XCTAssertEqual(SoundScore(for: stage(home: true, covers: [cover])), .quiet, "\(cover) over Home")
            XCTAssertEqual(SoundScore(for: stage(covers: [cover], fight: hunter)), .quiet, "\(cover) over a rival game")
        }
        XCTAssertEqual(SoundScore(for: stage(home: true, covers: [.screen, .voice], fight: hunter)), .quiet)
    }

    // MARK: The boss at work

    /// An evening with the app: Home, a lesson, a rival game with Leo asked along the way, Home
    /// and back, and the game's end. One bed plays at a time, or none.
    func testTheBossMovesTheMusic() {
        let strings = FakeStrings()
        let theme = FakeTheme()
        let boss = SoundBoss(home: strings, rival: theme, listening: { false })
        XCTAssertFalse(strings.playing)
        XCTAssertNil(theme.playing)

        boss.homeIsUp(true)
        XCTAssertTrue(strings.playing, "Home plays its strings")

        boss.cover(.screen, true)
        XCTAssertFalse(strings.playing, "the strings rest under training")
        boss.cover(.screen, false)
        XCTAssertTrue(strings.playing, "and come back with Home")

        // A rival game begins: the game screen comes in front, then Home goes.
        boss.fight(hunter)
        XCTAssertFalse(strings.playing)
        XCTAssertEqual(theme.playing, hunter)
        boss.homeIsUp(false)
        XCTAssertEqual(theme.playing, hunter)
        XCTAssertTrue(theme.fades.isEmpty)

        // The fight turns: the same theme at a new heat.
        var heated = hunter
        heated.heat = .full
        boss.fight(heated)
        XCTAssertEqual(theme.playing, heated)
        XCTAssertTrue(theme.fades.isEmpty, "a turn in the fight never stops the theme")

        // Leo is asked: the theme rests under him (it used to play on) and comes back after.
        boss.cover(.screen, true)
        XCTAssertNil(theme.playing)
        XCTAssertFalse(strings.playing)
        boss.cover(.screen, false)
        XCTAssertEqual(theme.playing, heated)

        // Home, with the game still going: the strings. Back to the board: the theme again.
        boss.fight(nil)
        boss.homeIsUp(true)
        XCTAssertNil(theme.playing)
        XCTAssertTrue(strings.playing)
        boss.fight(heated)
        boss.homeIsUp(false)
        XCTAssertEqual(theme.playing, heated)
        XCTAssertFalse(strings.playing)

        // The game ends: the theme is gone quickly, and nothing else starts on the game screen.
        boss.fight(nil)
        XCTAssertNil(theme.playing)
        XCTAssertFalse(strings.playing)
        XCTAssertEqual(theme.fades.last, SoundBoss.rest)
        XCTAssertEqual(theme.fades.count, 3, "it rested under Leo, for Home, and at the end")
        XCTAssertLessThanOrEqual(SoundBoss.rest, 0.6, "quick, so the king goes over in the quiet")
        XCTAssertEqual(boss.score, .quiet)
    }

    /// Each cover has its own owner. Home's music used to hang on one switch with three hands
    /// on it, so the last to let go let the music out: the strings under a game with a friend.
    func testOneCoverClosingNeverLiftsAnother() {
        let strings = FakeStrings()
        let boss = SoundBoss(home: strings, rival: FakeTheme(), listening: { false })
        boss.homeIsUp(true)
        boss.cover(.hall, true)
        boss.cover(.screen, true)
        boss.cover(.hall, false)
        XCTAssertFalse(strings.playing, "the hall closed, but a friend's game is still up")
        boss.cover(.screen, false)
        XCTAssertTrue(strings.playing)

        // The same cover reported twice is still one cover.
        boss.cover(.introFilm, true)
        boss.cover(.introFilm, true)
        boss.cover(.introFilm, false)
        XCTAssertTrue(strings.playing)
    }

    /// The coach's voice stops the music at once, before the sound changes hands, so a voice
    /// allowed to speak on silent never lets the music out loud with it.
    func testAVoiceHushesTheMusicAtOnce() {
        let strings = FakeStrings()
        let theme = FakeTheme()
        let boss = SoundBoss(home: strings, rival: theme, listening: { false })
        boss.homeIsUp(true)
        boss.voice(true)
        XCTAssertFalse(strings.playing)
        XCTAssertEqual(strings.hushes, 1)
        XCTAssertEqual(theme.hushes, 1)
        boss.voice(false)
        XCTAssertTrue(strings.playing, "the strings come back when the voice is done")
        XCTAssertEqual(strings.hushes, 1, "handing the sound back hushes nothing")

        // The same under a rival's game.
        boss.fight(hunter)
        boss.homeIsUp(false)
        boss.voice(true)
        XCTAssertNil(theme.playing)
        XCTAssertEqual(theme.hushes, 2)
        boss.voice(false)
        XCTAssertEqual(theme.playing, hunter)

        // Under a lesson's screen the voice comes and goes, and the music stays down throughout.
        boss.cover(.screen, true)
        boss.voice(true)
        boss.voice(false)
        XCTAssertNil(theme.playing)
        boss.cover(.screen, false)
        XCTAssertEqual(theme.playing, hunter)
    }

    /// A coach's hello in Settings rests the music and gives it back. Should the hello's end
    /// never be reported, the music still comes back, and an old hello's safety net never
    /// lifts a newer hello's cover.
    func testAHelloRestsTheMusicAndGivesItBack() async throws {
        let strings = FakeStrings()
        let boss = SoundBoss(home: strings, rival: FakeTheme(), listening: { false })
        boss.homeIsUp(true)

        boss.hello(true)
        XCTAssertFalse(strings.playing)
        XCTAssertEqual(strings.hushes, 1)
        boss.hello(false)
        XCTAssertTrue(strings.playing)

        // Its end is never reported.
        boss.longestHello = 0.05
        boss.hello(true)
        XCTAssertFalse(strings.playing)
        try await Task.sleep(for: .milliseconds(400))
        XCTAssertTrue(strings.playing, "the music came back on its own")

        // A short hello ends, then a long one starts: the short one's net leaves it alone.
        boss.hello(true)
        boss.hello(false)
        boss.longestHello = 60
        boss.hello(true)
        try await Task.sleep(for: .milliseconds(400))
        XCTAssertFalse(strings.playing)
        boss.hello(false)
        XCTAssertTrue(strings.playing)
    }

    /// After the coach spoke or listened, the music that should be playing is started again,
    /// but never while the microphone has the sound: that cut a new listen short.
    func testPickingUpWaitsWhileTheMicrophoneListens() {
        let strings = FakeStrings()
        let theme = FakeTheme()
        var listening = true
        let boss = SoundBoss(home: strings, rival: theme, listening: { listening })
        boss.pickUp()
        XCTAssertEqual(strings.pickUps, 0)
        XCTAssertEqual(theme.pickUps, 0)
        listening = false
        boss.pickUp()
        XCTAssertEqual(strings.pickUps, 1)
        XCTAssertEqual(theme.pickUps, 1)
    }

    /// Under a check's two knocks a rival's theme steps back, and only a theme that is playing.
    func testACheckStepsTheThemeBack() {
        let theme = FakeTheme()
        let boss = SoundBoss(home: FakeStrings(), rival: theme, listening: { false })
        boss.stepBack(after: 0.2)
        XCTAssertTrue(theme.steps.isEmpty, "no rival game, nothing to step back")
        boss.homeIsUp(true)
        boss.stepBack(after: 0.2)
        XCTAssertTrue(theme.steps.isEmpty, "Home's strings are not in a fight")

        boss.fight(hunter)
        boss.stepBack(after: 0.3)
        XCTAssertEqual(theme.steps, [0.3], "it steps back as the knocks land")
        boss.cover(.screen, true)
        boss.stepBack(after: 0.1)
        XCTAssertEqual(theme.steps, [0.3], "a lesson's check is not the rival's")
    }

    // MARK: The fight

    /// Calm when it is calm, full when it matters, a held breath when the rival is all but
    /// beaten: read from the same mood his card shows and from the last few moves.
    func testTheMusicFeelsTheFight() {
        // His entrance: the first two moves each.
        XCTAssertEqual(FightHeat(mood: .even, moves: []), .full)
        XCTAssertEqual(FightHeat(mood: .even, moves: ["e4", "e5", "Nf3"]), .full)
        XCTAssertEqual(FightHeat(mood: .even, moves: ["e4", "e5", "Nf3", "Nc6"]), .calm)

        // Pieces come off: full, for two moves each after the last of it.
        let trade = ["e4", "d5", "exd5", "Qxd5"]
        XCTAssertEqual(FightHeat(mood: .even, moves: Array(trade.prefix(3))), .full)
        XCTAssertEqual(FightHeat(mood: .even, moves: trade), .full)
        XCTAssertEqual(FightHeat(mood: .even, moves: trade + ["Nc3", "Qa5", "d4"]), .full)
        XCTAssertEqual(FightHeat(mood: .even, moves: trade + ["Nc3", "Qa5", "d4", "c6"]), .calm)
        // A king under fire counts as much as a capture.
        XCTAssertEqual(FightHeat(mood: .even, moves: ["e4", "e5", "Nf3", "Nc6", "Bb5", "a6", "Ba4", "b5", "Bb3", "Bb4+"]), .full)
        XCTAssertEqual(FightHeat(mood: .even, moves: ["e4", "e5", "Nf3", "Nc6", "Bb5", "a6", "O-O", "Nf6"]), .calm)

        // You are ahead: calm unless something is happening.
        XCTAssertEqual(FightHeat(mood: .behind, moves: ["a3", "a6", "b3", "b6"]), .calm)
        XCTAssertEqual(FightHeat(mood: .behind, moves: ["a3", "a6", "b3", "b6", "Bxa6"]), .full)
        // He is on top: his theme at its fullest, whatever the last moves were.
        XCTAssertEqual(FightHeat(mood: .ahead, moves: ["a3", "a6", "b3", "b6"]), .full)
        // He is all but beaten: a held breath, even as more comes off.
        XCTAssertEqual(FightHeat(mood: .doomed, moves: ["a3", "a6", "b3", "b6"]), .breath)
        XCTAssertEqual(FightHeat(mood: .doomed, moves: ["a3", "a6", "b3", "b6", "Bxa6+"]), .breath)
        XCTAssertEqual(FightHeat(mood: .doomed, moves: []), .breath)
    }

    /// A rival's film that a Play button opened plays at half, between the quiet Home music and
    /// the quiet theme; the same film chosen in the hall plays at full, as it always has.
    func testARivalFilmFromPlayIsHalfAsLoudAsInTheHall() {
        XCTAssertEqual(RivalWelcome.filmVolume(fromPlay: true), 0.5)
        XCTAssertEqual(RivalWelcome.filmVolume(fromPlay: false), 1)
    }

    /// Nothing got louder: the theme at its fullest is as loud as it has always been, and the
    /// fight only turns it down. Under a check it steps back for half a second.
    func testNothingIsLouderThanBefore() {
        XCTAssertEqual(RivalTheme.volume, 0.26)
        XCTAssertEqual(RivalTheme.loudness(at: .full), RivalTheme.volume)
        XCTAssertLessThan(RivalTheme.loudness(at: .calm), RivalTheme.loudness(at: .full))
        XCTAssertLessThan(RivalTheme.loudness(at: .breath), RivalTheme.loudness(at: .calm))
        XCTAssertGreaterThan(RivalTheme.loudness(at: .breath), 0, "a held breath, not silence")

        XCTAssertGreaterThan(RivalTheme.stepBackTo, 0)
        XCTAssertLessThan(RivalTheme.stepBackTo, 1)
        XCTAssertEqual(RivalTheme.stepDown + RivalTheme.stepHold, 0.5, accuracy: 0.001)
        XCTAssertLessThan(RivalTheme.rise, RivalTheme.fall, "quicker up than down")
    }

    /// The fight the boss is told about, read from a real game: only a rival game being played
    /// on the game screen has one, and its heat follows the moves and the pieces.
    func testTheFightIsReadFromTheGame() throws {
        let match = MatchController(engine: nil, sounds: nil)
        XCTAssertNil(SoundFight(match, atBoard: true), "no game yet")

        match.startTapping()
        let opening = try XCTUnwrap(SoundFight(match, atBoard: true))
        XCTAssertEqual(opening.level, match.setup.level)
        XCTAssertEqual(opening.game, match.gameNumber)
        XCTAssertEqual(opening.heat, .full, "his entrance")
        XCTAssertNil(SoundFight(match, atBoard: false), "Home is in front")

        for move in ["e2e4", "e7e5", "g1f3"] { tapMove(match, move) }
        XCTAssertEqual(SoundFight(match, atBoard: true)?.heat, .full, "still his entrance")
        tapMove(match, "b8c6")
        XCTAssertEqual(SoundFight(match, atBoard: true)?.heat, .calm, "the game settles")
        tapMove(match, "f3e5")
        XCTAssertEqual(match.game.moves.last, "Nxe5")
        XCTAssertEqual(SoundFight(match, atBoard: true)?.heat, .full, "a pawn came off")
        for move in ["c6e5", "d2d4", "e5c6", "b1c3"] { tapMove(match, move) }
        XCTAssertEqual(SoundFight(match, atBoard: true)?.heat, .full)
        tapMove(match, "d7d6")
        XCTAssertEqual(match.rivalMood, .even, "a knight for a pawn is not yet a won game")
        XCTAssertEqual(SoundFight(match, atBoard: true)?.heat, .calm, "two quiet moves each")
        XCTAssertEqual(SoundFight(match, atBoard: true)?.game, opening.game, "still the same game")

        match.resign()
        XCTAssertNil(SoundFight(match, atBoard: true), "the game is over")

        // A new game is a new fight, so its theme starts from the top.
        match.startTapping()
        XCTAssertNotEqual(SoundFight(match, atBoard: true)?.game, opening.game)

        // The rival (Black) is a queen down: all but beaten, as his card says.
        match.startTapping(from: try XCTUnwrap(Position(fen: "4k3/8/8/8/8/8/8/3QK3 w - - 0 1")))
        XCTAssertEqual(match.rivalMood, .doomed)
        XCTAssertEqual(SoundFight(match, atBoard: true)?.heat, .breath)

        // The rival is a rook up: on top, and his theme is at its fullest through quiet moves.
        match.startTapping(from: try XCTUnwrap(Position(fen: "3rk3/8/8/8/8/8/8/4K3 w - - 0 1")))
        XCTAssertEqual(match.rivalMood, .ahead)
        for move in ["e1f2", "e8e7", "f2f3", "e7e6"] { tapMove(match, move) }
        XCTAssertEqual(match.game.moves.count, 4)
        XCTAssertEqual(SoundFight(match, atBoard: true)?.heat, .full)
    }

    func testAudioClaimsFollowPriorityAndSkipWhileListening() {
        var isListening = false
        var applied: [(SoundAudioMode, Bool)] = []
        let boss = SoundBoss(home: FakeStrings(), rival: FakeTheme(), listening: { isListening }) { mode, deactivate in
            applied.append((mode, deactivate))
        }

        boss.claimAudio(.introFilm, mode: .playback)
        XCTAssertEqual(boss.activeAudioMode, .playback)
        XCTAssertEqual(applied.last?.0, .playback)

        // Higher-priority spoken mode takes over while film still holds its claim.
        boss.claimAudio(.lessonVoice, mode: .spoken(speaksOnSilent: true))
        XCTAssertEqual(boss.activeAudioMode, .spoken(speaksOnSilent: true))
        XCTAssertEqual(applied.last?.0, .spoken(speaksOnSilent: true))

        // Releasing the lesson returns cleanly to playback (still held by introFilm).
        boss.releaseAudio(.lessonVoice, notifyOthers: true)
        XCTAssertEqual(boss.activeAudioMode, .playback)
        XCTAssertEqual(applied.last?.0, .playback)

        // Releasing while microphone is active does not stomp `.playAndRecord`.
        isListening = true
        let countBeforeRelease = applied.count
        boss.releaseAudio(.introFilm, notifyOthers: true)
        XCTAssertEqual(boss.activeAudioMode, .ambient)
        XCTAssertEqual(applied.count, countBeforeRelease)

        // Reconciling once mic ends restores `.ambient`.
        isListening = false
        boss.reconcileAudioSession(deactivateIfAmbient: true)
        XCTAssertEqual(applied.last?.0, .ambient)
        XCTAssertEqual(applied.last?.1, true)
    }
}
