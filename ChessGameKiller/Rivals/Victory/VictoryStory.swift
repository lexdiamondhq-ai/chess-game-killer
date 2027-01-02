import Foundation

/// The little film after each win over a rival (Alex, 2027-01-01: "mini scenes after
/// each rival is defeated ... behind some smoke you see the next rival up. It needs to sound
/// ominous, each one needs to sound different as well, with the last one being the crescendo";
/// then "more of a story", twenty to thirty seconds each, told by a medieval woman's voice).
///
/// Six in all, each more ominous than the last: five roads to the next rival, the Lionheart's the
/// crescendo up to the Ashen King, and one last one when the King himself falls and the throne is
/// yours. Alex turned down the first version, drawn by the app's own code ("These are way bad,
/// lets get Hollywood level here"), and picked "Cut like a real movie": six real shots per film,
/// no magic morphing, the next rival watching you from the dark.
///
/// Each film is one file, `victory-<slug of the beaten rival>.mp4`: the shots (fal: nano-banana
/// stills, Kling v3 film), Beatrice's voice (ElevenLabs, voice "Beatrice", eleven_v4), the next
/// rival's theme slowed and darkened under it, and her words on screen. The lines here are what
/// she says, timed from the start of her voice, which starts `voiceDelay` into the film.
struct VictoryStory: Equatable {
    /// One line of hers, as it shows on the screen, timed from the start of her voice.
    struct Line: Equatable {
        let text: String
        let start: Double
        let end: Double
    }

    /// The rival just beaten.
    let beaten: MatchController.Level
    /// Her lines, in order.
    let lines: [Line]
    /// How long her recording runs.
    let voiceLength: Double

    /// Her voice starts this long after the film opens.
    static let voiceDelay: Double = 1.2
    /// The film holds this long after her last word, on the next rival's name.
    static let tail: Double = 3.4

    /// The rival waiting at the end of this road: nil after the Ashen King, when the road ends at
    /// his empty throne.
    var next: MatchController.Level? { MatchController.Level(rawValue: beaten.rawValue + 1) }

    /// The whole film, from the first picture to the last.
    var length: Double { Self.voiceDelay + voiceLength + Self.tail }

    var filmName: String { "victory-\(beaten.rival.slug)" }
    var filmURL: URL? { Bundle.main.url(forResource: filmName, withExtension: "mp4") }

    /// The line on screen `voice` seconds into her voice, if any.
    func line(at voice: Double) -> Line? {
        lines.last { $0.start - 0.15 <= voice && voice < $0.end + 0.55 }
    }

    /// The story told after `level` is beaten.
    static func after(_ level: MatchController.Level) -> VictoryStory {
        switch level {
        case .novice: return apprentice
        case .beginner: return cub
        case .casual: return hunter
        case .club: return berserker
        case .expert: return lionheart
        case .grandmaster: return king
        }
    }

    static let all: [VictoryStory] = MatchController.Level.allCases.map(VictoryStory.after)

    // MARK: The six stories. Times come from her recording, word by word.

    private static let apprentice = VictoryStory(
        beaten: .novice,
        lines: [
            Line(text: "Down in the cold stone beneath the castle,", start: 0.24, end: 3.64),
            Line(text: "the Apprentice wrote down every move you made.", start: 3.68, end: 7.2),
            Line(text: "He studied. He waited.", start: 7.32, end: 9.84),
            Line(text: "And tonight… he ran out of pages.", start: 9.92, end: 12.56),
            Line(text: "Leave him his candle. He will need it.", start: 13.63, end: 16.48),
            Line(text: "Because the road out of the castle runs into the Black Wood.", start: 16.6, end: 20.32),
            Line(text: "And something young and hungry lives there.", start: 20.44, end: 23.52),
            Line(text: "It has already caught your scent.", start: 23.6, end: 25.76),
            Line(text: "It is only a cub. For now.", start: 25.84, end: 28.32),
        ],
        voiceLength: 28.29)

    private static let cub = VictoryStory(
        beaten: .beginner,
        lines: [
            Line(text: "The Cub fought with everything he had.", start: 0.16, end: 3.32),
            Line(text: "Teeth. Claws.", start: 3.68, end: 5.68),
            Line(text: "Every piece he could reach.", start: 5.76, end: 8.0),
            Line(text: "It was not enough.", start: 8.08, end: 9.68),
            Line(text: "You left him crying in the leaves.", start: 9.76, end: 12.16),
            Line(text: "But cubs do not hunt alone.", start: 13.12, end: 15.52),
            Line(text: "Somewhere deeper in the wood, a horse has stopped.", start: 15.6, end: 18.88),
            Line(text: "A rider lifts his head… and listens.", start: 18.96, end: 22.08),
            Line(text: "He heard the Cub cry out.", start: 22.2, end: 24.16),
            Line(text: "He knows your name now.", start: 24.24, end: 25.76),
            Line(text: "The Hunter does not chase.", start: 26.07, end: 28.0),
            Line(text: "He waits.", start: 28.08, end: 29.2),
            Line(text: "And he never misses twice.", start: 29.28, end: 31.2),
        ],
        voiceLength: 31.16)

    private static let hunter = VictoryStory(
        beaten: .casual,
        lines: [
            Line(text: "Three nights the Hunter tracked you through the trees.", start: 0.32, end: 3.84),
            Line(text: "Three nights he laid his traps.", start: 4.32, end: 7.04),
            Line(text: "And on the fourth…", start: 7.12, end: 8.64),
            Line(text: "you walked out of the forest with his bow in your hands.", start: 8.72, end: 11.96),
            Line(text: "Beyond the trees, the sky turns black.", start: 13.24, end: 16.4),
            Line(text: "The ground shakes.", start: 16.48, end: 18.32),
            Line(text: "Someone is laughing in the storm.", start: 18.6, end: 21.04),
            Line(text: "He does not hide. He does not wait.", start: 21.12, end: 23.92),
            Line(text: "He has never lost a fight he started.", start: 24.0, end: 26.8),
            Line(text: "And he is starting one with you.", start: 26.88, end: 29.04),
        ],
        voiceLength: 29.0)

    private static let berserker = VictoryStory(
        beaten: .club,
        lines: [
            Line(text: "The Berserker came at you like the storm itself.", start: 0.08, end: 3.64),
            Line(text: "He broke everything in his path.", start: 4.0, end: 6.4),
            Line(text: "Then he broke himself against your walls…", start: 6.88, end: 9.73),
            Line(text: "and the thunder went quiet.", start: 9.79, end: 11.24),
            Line(text: "Now the road climbs to a hall of torches.", start: 12.52, end: 15.6),
            Line(text: "Its lord has watched you since the Apprentice.", start: 15.92, end: 18.8),
            Line(text: "He is patient. He is proud.", start: 19.12, end: 21.64),
            Line(text: "He has never taken a step he did not mean.", start: 21.92, end: 24.96),
            Line(text: "They call him the Lionheart.", start: 25.52, end: 27.64),
            Line(text: "He is the last gate before the throne.", start: 27.92, end: 30.48),
        ],
        voiceLength: 30.43)

    private static let lionheart = VictoryStory(
        beaten: .expert,
        lines: [
            Line(text: "The Lionheart gave you nothing.", start: 0.08, end: 2.8),
            Line(text: "Not a square. Not a breath.", start: 3.12, end: 5.96),
            Line(text: "And still… you took his hall.", start: 6.32, end: 9.32),
            Line(text: "Listen. The torches are going out.", start: 9.92, end: 12.6),
            Line(text: "One.", start: 12.96, end: 13.68),
            Line(text: "By one.", start: 14.27, end: 14.8),
            Line(text: "Every rival you beat was a door.", start: 15.68, end: 18.32),
            Line(text: "And every door led here.", start: 18.44, end: 20.56),
            Line(text: "Past the ash.", start: 20.72, end: 21.84),
            Line(text: "Past the bones of kings who climbed these stairs before you.", start: 21.96, end: 25.92),
            Line(text: "He has waited on that throne longer than anyone remembers.", start: 26.0, end: 29.68),
            Line(text: "He does not learn. He does not forgive.", start: 29.76, end: 32.43),
            Line(text: "The Ashen King is awake.", start: 32.96, end: 34.96),
        ],
        voiceLength: 35.0)

    private static let king = VictoryStory(
        beaten: .grandmaster,
        lines: [
            Line(text: "It is over.", start: 0.08, end: 1.04),
            Line(text: "The crown of bone lies on the stones.", start: 1.84, end: 4.28),
            Line(text: "The Apprentice. The Cub. The Hunter.", start: 4.96, end: 8.32),
            Line(text: "The Berserker. The Lionheart.", start: 8.72, end: 11.12),
            Line(text: "And the King himself.", start: 11.52, end: 12.96),
            Line(text: "Every one of them said you could not.", start: 13.68, end: 15.79),
            Line(text: "Go on. Sit.", start: 16.52, end: 17.76),
            Line(text: "The throne is cold… but it is yours now.", start: 18.24, end: 21.12),
            Line(text: "This… is the Beauty of Chess.", start: 22.06, end: 24.64),
        ],
        voiceLength: 24.6)
}

/// Which victory scenes have played: each plays after every win over its rival, and once seen
/// waits in the Trophy Hall to be watched again.
enum VictoryScenes {
    static let key = "rivals.victoryScenesSeen"

    static func seen(_ level: MatchController.Level, defaults: UserDefaults = .standard) -> Bool {
        // The tap tests beat rivals too, and must not meet a 30 second scene they never asked
        // for (`-victoryScenesSeen YES`, like the army's explainer).
        if defaults.bool(forKey: "victoryScenesSeen") { return true }
        return (defaults.stringArray(forKey: key) ?? []).contains(level.rival.slug)
    }

    static func mark(_ level: MatchController.Level, defaults: UserDefaults = .standard) {
        var all = defaults.stringArray(forKey: key) ?? []
        guard !all.contains(level.rival.slug) else { return }
        all.append(level.rival.slug)
        defaults.set(all, forKey: key)
    }

    /// The scene a finished game earns: the rival's, after every win over him (Alex, 2027-01-02,
    /// "Every win, plus Next rival"; it had been the first win only). A helped win, a practice
    /// game or an imported one earns nothing. `among` and `remembered` are kept for the callers.
    static func earned(by game: SavedGame?, among games: [SavedGame], remembered: Set<String>,
                       defaults: UserDefaults = .standard) -> MatchController.Level? {
        guard let game, game.countsAsBeatingRival, !game.isImported,
              let level = game.level.flatMap(MatchController.Level.init(rawValue:)),
              game.opponent.lowercased() == level.rival.name.lowercased(),
              !defaults.bool(forKey: "victoryScenesSeen") else { return nil }
        return level
    }
}
