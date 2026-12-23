import ChessKit
import Foundation

/// Something in the game a rival has an opinion about.
enum RivalMoment: Equatable {
    case greeting
    /// The rival took one of the person's pieces.
    case tookPiece(Piece.Kind)
    /// The rival took a piece of the person's that has earned a name: he says the name.
    case tookNamed(String, Piece.Kind)
    /// The person took one of the rival's pieces.
    case lostPiece(Piece.Kind)
    /// The rival gave check.
    case givesCheck
    /// The person gave check.
    case inCheck
    case playerBlunder
    case playerGreatMove
    case rivalResigns
    /// Hopelessly lost, the rival asks to give up.
    case asksToYield
    /// The person said no: play on to the mate.
    case yieldRefused
    /// The person resigned.
    case playerResigned
    case rivalWins
    case playerWins
    case draw
    /// The person offered a draw and the rival said no.
    case drawDeclined

    /// Moments that are always worth a line; the rest wait their turn.
    var isBig: Bool {
        switch self {
        case .greeting, .rivalResigns, .asksToYield, .yieldRefused, .playerResigned, .rivalWins, .playerWins,
             .draw, .drawDeclined, .tookNamed:
            return true
        case .tookPiece(let kind), .lostPiece(let kind): return kind == .queen
        default: return false
        }
    }
}

/// One thing a rival says, written into its line by the board for a few seconds.
struct RivalLine: Equatable, Identifiable {
    let id: Int
    let text: String
    /// The rival's answer to something the player asked (a draw offer), or a question of his own
    /// that wants an answer (he asks to give up). It shows even with Rival banter off: silence
    /// would leave the question hanging.
    var isAnswer = false
}

/// What a rival remembers of the last game against him: how it ended for the player, and how
/// many moves it took.
struct RivalMemory: Equatable {
    enum Ending: Equatable {
        case playerWon, playerLost, draw
    }

    let ending: Ending
    /// The moves the game lasted, each side's counted once.
    let moves: Int

    /// The last finished game against `level` among the saved games, which come newest first.
    /// Nil when there is none: they have never played a game to its end (practice isn't one).
    static func of(_ level: MatchController.Level, in games: [SavedGame]) -> RivalMemory? {
        guard let last = games.first(where: {
            $0.level == level.rawValue && !$0.isImported && !$0.isPractice && $0.result != .unfinished
        }) else { return nil }
        switch last.result {
        case .win: return RivalMemory(ending: .playerWon, moves: last.moveCount)
        case .loss: return RivalMemory(ending: .playerLost, moves: last.moveCount)
        case .draw: return RivalMemory(ending: .draw, moves: last.moveCount)
        case .unfinished: return nil
        }
    }
}

/// What each rival says, in his own voice and nobody else's (Alex picked "Rivals with souls",
/// 2026-11-28: the cheerful "we" of the old crowds is gone). The same five voices as their
/// taunts (`RivalTaunt`): the Cub a small thing in the dark, and the friendliest of them; the
/// Hunter the woods at night; the Berserker the battlefield after; the Lionheart a throne of
/// graves; the Ashen King cold and mocking (Alex, 2026-12-10). Short enough for two rows under his name
/// (46 characters at most, before a piece's name goes in).
enum RivalVoice {
    /// A line for `moment`, or nil if this rival keeps quiet. `pick` in 0..<1 chooses among them.
    static func line(for moment: RivalMoment, level: MatchController.Level, pick: Double) -> String? {
        choose(lines(for: moment, level: level), pick: pick)
    }

    static func choose(_ options: [String], pick: Double) -> String? {
        guard !options.isEmpty else { return nil }
        let index = max(0, min(options.count - 1, Int(pick * Double(options.count))))
        return options[index]
    }

    /// His first line when he has played this person before: about that game.
    static func greeting(for level: MatchController.Level, after memory: RivalMemory, pick: Double) -> String? {
        choose(greetings(for: level, after: memory), pick: pick)
    }

    static func greetings(for level: MatchController.Level, after memory: RivalMemory) -> [String] {
        let moves = SavedGame.movesLabel(memory.moves)
        switch (memory.ending, level) {
        case (.playerLost, .novice): return ["Oh! I won last time. I still don't know how."]
        case (.playerLost, .beginner): return ["I got you in \(moves) last time!", "You again! I won last time. I did."]
        case (.playerLost, .casual): return ["Last time you ran for \(moves). Run on.", "I know your trail now."]
        case (.playerLost, .club): return ["Last time you lasted \(moves). Do better.", "Back for more? Good. I am hungry."]
        case (.playerLost, .expert): return ["You fell in \(moves). Try to last longer.", "You return to the hall that broke you."]
        case (.playerLost, .grandmaster): return ["You fell in \(moves). Back for more?", "Back so soon? Pathetic."]

        case (.playerWon, .novice): return ["You won last time. You were very kind about it."]
        case (.playerWon, .beginner): return ["You beat me. Mother was very cross.", "I have been practicing. Watch."]
        case (.playerWon, .casual): return ["You slipped my trap once. Not twice.", "I have not slept since you won."]
        case (.playerWon, .club): return ["You got lucky. Luck bleeds out.", "You beat me once. Come and try again."]
        case (.playerWon, .expert): return ["You took my crown. I want it back.", "One win does not make you a king."]
        case (.playerWon, .grandmaster): return ["You won once. It will not happen twice.", "I remember you. I have been waiting."]

        case (.draw, .novice): return ["We tied last time. That was nice."]
        case (.draw, .beginner): return ["We tied last time! I am getting bigger."]
        case (.draw, .casual): return ["Last time neither of us ate."]
        case (.draw, .club): return ["A draw last time. I spit on draws."]
        case (.draw, .expert): return ["A draw is beneath us both. Settle it."]
        case (.draw, .grandmaster): return ["You escaped with a draw. Not today."]
        }
    }

    static func lines(for moment: RivalMoment, level: MatchController.Level) -> [String] {
        switch (moment, level) {
        // MARK: Hello
        case (.greeting, .novice): return ["Oh! Hello. I'm new here too.", "Hi. Please don't take all my pieces."]
        case (.greeting, .beginner): return ["A new one! Mother, can I keep it?", "Hello. You look slow. Good."]
        case (.greeting, .casual): return ["I heard you coming a mile off.", "Walk in. These woods are mine."]
        case (.greeting, .club): return ["Good. Fresh meat for the field.", "Come closer. I hit harder up close."]
        case (.greeting, .expert): return ["Approach the throne. Briefly.", "Another challenger. How tiresome."]
        case (.greeting, .grandmaster): return ["Sit. Lose quietly.", "Another fool for my throne room."]

        // MARK: Taking a piece
        case (.tookPiece(let kind), .novice): return ["Oh! I took your \(kind.word). Sorry!"]
        case (.tookPiece(let kind), .beginner): return ["I got your \(kind.word)! I got it!", "Your \(kind.word) tastes funny."]
        case (.tookPiece(let kind), .casual): return ["Your \(kind.word) strayed from the herd.", "One \(kind.word) less to guard you."]
        case (.tookPiece(let kind), .club): return ["Your \(kind.word) breaks like the rest.", "Your \(kind.word) is crow food now."]
        case (.tookPiece(let kind), .expert): return ["Your \(kind.word) kneels to me now.", "A \(kind.word) for my wall."]
        case (.tookPiece(let kind), .grandmaster): return ["Your \(kind.word)? Mine now. Pathetic.", "Did you even want it?"]

        // MARK: Taking a piece that has a name
        case (.tookNamed(let name, _), .novice): return ["Oh no, I took \(name). Sorry!"]
        case (.tookNamed(let name, _), .beginner): return ["I caught \(name)! Mine now."]
        case (.tookNamed(let name, _), .casual): return ["\(name) wandered too far from you."]
        case (.tookNamed(let name, _), .club): return ["\(name) is dead. Who is next?"]
        case (.tookNamed(let name, _), .expert): return ["\(name) bows to me now."]
        case (.tookNamed(let name, _), .grandmaster): return ["\(name) is mine now. Weep."]

        // MARK: Losing a piece
        case (.lostPiece(let kind), .novice): return ["Oh. My \(kind.word) is gone.", "I should have hidden my \(kind.word)."]
        case (.lostPiece(let kind), .beginner): return ["Hey! That was my \(kind.word)!", "My \(kind.word)... Mother will be mad."]
        case (.lostPiece(let kind), .casual): return ["Take the \(kind.word). It was bait.", "A \(kind.word) for your trust. Fair."]
        case (.lostPiece(let kind), .club): return ["A \(kind.word) down. I fight better bleeding.", "Keep the \(kind.word). I want your king."]
        case (.lostPiece(let kind), .expert): return ["My \(kind.word)? You will pay in kind.", "A \(kind.word) falls. The throne stands."]
        case (.lostPiece(let kind), .grandmaster): return ["A \(kind.word). I have plenty more.", "Take it. It changes nothing."]

        // MARK: Check
        case (.givesCheck, .novice): return ["Check? I think that's check."]
        case (.givesCheck, .beginner): return ["Check! I made your king jump!", "Check! Did I scare you?"]
        case (.givesCheck, .casual): return ["Check. Run, little king.", "Check. I have your scent."]
        case (.givesCheck, .club): return ["Check! Bleed!", "Check! Hide behind your men!"]
        case (.givesCheck, .expert): return ["Check. Kneel when I speak.", "Check. Your crown slips."]
        case (.givesCheck, .grandmaster): return ["Check. Run, little king.", "Check. Is this all you have?"]
        case (.inCheck, .novice): return ["Eek! Where do I go?"]
        case (.inCheck, .beginner): return ["Eep! Not my king!", "That is not nice."]
        case (.inCheck, .casual): return ["A scratch. Wolves heal.", "You found me. Briefly."]
        case (.inCheck, .club): return ["Ha! Is that all?", "Hit me again. Harder."]
        case (.inCheck, .expert): return ["You dare touch a king?", "Insolence."]
        case (.inCheck, .grandmaster): return ["Cute. Try again."]

        // MARK: The person's moves
        case (.playerBlunder, .novice): return ["Um, I think you left that one."]
        case (.playerBlunder, .beginner): return ["Oh! You dropped something.", "Was that a present? For me?"]
        case (.playerBlunder, .casual): return ["There. The wrong step.", "You just left the path."]
        case (.playerBlunder, .club): return ["Ha! You fall on your own sword.", "Yes! Stumble! Stumble!"]
        case (.playerBlunder, .expert): return ["A peasant's move.", "And you wished to be king."]
        case (.playerBlunder, .grandmaster): return ["Pathetic move. Why did you do that?", "Is this all you have?", "A child would not play that."]
        case (.playerGreatMove, .novice): return ["Wow. Can you teach me that?"]
        case (.playerGreatMove, .beginner): return ["How did you do that?", "Ooh. Do that again. No, don't."]
        case (.playerGreatMove, .casual): return ["Hm. You can hunt.", "A clean strike. I felt it."]
        case (.playerGreatMove, .club): return ["Good! Finally a fight!", "That one hurt. More!"]
        case (.playerGreatMove, .expert): return ["Hm. That was worthy.", "You may yet earn a grave here."]
        case (.playerGreatMove, .grandmaster): return ["Hm. Almost worthy.", "Finally. Something to crush."]

        // MARK: Giving up
        case (.asksToYield, .novice): return ["Can we stop? I think you won."]
        case (.asksToYield, .beginner): return ["Please. Can we stop now?"]
        case (.asksToYield, .casual): return ["I am run to ground. Let me go."]
        case (.asksToYield, .club): return ["I am beaten. End it, or let me go."]
        case (.asksToYield, .expert): return ["I offer you my sword. Take it."]
        case (.asksToYield, .grandmaster): return ["Enough. Will you end this?"]
        case (.yieldRefused, .novice): return ["Okay. I'll keep trying."]
        case (.yieldRefused, .beginner): return ["You are mean. Fine. Finish it."]
        case (.yieldRefused, .casual): return ["Then finish the hunt."]
        case (.yieldRefused, .club): return ["Good. I die standing!"]
        case (.yieldRefused, .expert): return ["Then strike. A king dies on his feet."]
        case (.yieldRefused, .grandmaster): return ["Then watch a king die standing."]
        case (.rivalResigns, .novice): return ["You win. That was fun, though."]
        case (.rivalResigns, .beginner): return ["Okay. You win. I want to go home."]
        case (.rivalResigns, .casual): return ["The hunt is yours. This time."]
        case (.rivalResigns, .club): return ["Enough. The field is yours. Today."]
        case (.rivalResigns, .expert): return ["I yield the hall. Not the war."]
        case (.rivalResigns, .grandmaster): return ["Take your night. I will be back."]

        // MARK: The end
        case (.playerResigned, .novice): return ["Oh! Did I win? Really?"]
        case (.playerResigned, .beginner): return ["You stopped? I was not done eating."]
        case (.playerResigned, .casual): return ["You lay down. Smart prey."]
        case (.playerResigned, .club): return ["Run, then! The field is mine!"]
        case (.playerResigned, .expert): return ["Wise. Kneel and keep your head."]
        case (.playerResigned, .grandmaster): return ["Kneeling suits you.", "Wise. You were never enough."]
        case (.rivalWins, .novice): return ["I won? I won! Oh my."]
        case (.rivalWins, .beginner): return ["I won! Mother, I won one!"]
        case (.rivalWins, .casual): return ["The hunt ends. It always does."]
        case (.rivalWins, .club): return ["Another king for the crows!"]
        case (.rivalWins, .expert): return ["Bow. The throne stands."]
        case (.rivalWins, .grandmaster): return ["Pathetic. As I knew you would be."]
        case (.playerWins, .novice): return ["You won! You're really good."]
        case (.playerWins, .beginner): return ["You beat me. I am telling Mother."]
        case (.playerWins, .casual): return ["The hunter falls. Remember my eyes."]
        case (.playerWins, .club): return ["You... broke me. Well fought."]
        case (.playerWins, .expert): return ["My crown is yours. Wear it well."]
        case (.playerWins, .grandmaster): return ["Enjoy it. I will not forget."]
        case (.draw, .novice): return ["A tie. Nobody lost. I like that."]
        case (.draw, .beginner): return ["A tie? Nobody gets eaten?"]
        case (.draw, .casual): return ["No kill tonight. We both go hungry."]
        case (.draw, .club): return ["A draw. I hate draws."]
        case (.draw, .expert): return ["Peace, for now. Leave my hall."]
        case (.draw, .grandmaster): return ["A draw. You were lucky."]
        case (.drawDeclined, .novice): return ["Can we keep playing a little?"]
        case (.drawDeclined, .beginner): return ["No! I am winning. Keep playing."]
        case (.drawDeclined, .casual): return ["No. I can taste the end."]
        case (.drawDeclined, .club): return ["A draw? I am not done breaking you."]
        case (.drawDeclined, .expert): return ["Denied. You have not earned peace."]
        case (.drawDeclined, .grandmaster): return ["A draw? No. I want you to lose."]
        }
    }
}
