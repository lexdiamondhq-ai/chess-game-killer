import Foundation

/// The little scene after a rival falls for the first time (Alex, 2027-01-01: "mini scenes after
/// each rival is defeated ... strictly within the code ... behind some smoke you see the next
/// rival up. It needs to sound ominous, each one needs to sound different as well, with the last
/// one being the crescendo"). Alex picked "B. Road to the next gate": the beaten rival's coin cracks
/// on the road, the road climbs into mist, and the next rival waits in his gate. Each one is told
/// by Beatrice, a medieval storyteller (Alex's pick of three women's voices), in 25 to 35 seconds
/// ("There needs to be more of a story"). Six in all: five roads to the next gate, the Lionheart's
/// the crescendo up to the Ashen King, and one last one when the King himself falls.
///
/// Everything you see and most of what you hear is made here, by code, from the rivals' own art
/// and themes; only her voice was recorded (ElevenLabs, voice "Beatrice", eleven_v4), once, into
/// `victory-<slug of the beaten rival>.mp3`.
struct VictoryStory: Equatable {
    /// One line of hers, as it shows on the screen, timed from the start of her voice.
    struct Line: Equatable {
        let text: String
        let start: Double
        let end: Double
    }

    /// What hangs in the air of the road, and what the road is lined with.
    enum Weather: Equatable {
        /// The Apprentice's stove: embers rising, pages of his notebook blowing away.
        case embers
        /// The Black Wood: leaves falling between bare trees.
        case leaves
        /// The open plain under the Berserker's storm: rain and lightning.
        case storm
        /// The road up to the Lionheart's hall: the rain stops and torches light one by one.
        case torchesLight
        /// The stairs to the throne: the torches go out one by one, and ash falls.
        case torchesDie
        /// The throne is yours: the ash clears and gold light comes through the last gate.
        case dawn
    }

    /// The rival just beaten for the first time.
    let beaten: MatchController.Level
    /// Her lines, in order.
    let lines: [Line]
    /// Seconds into her voice when the beaten rival's coin cracks in two.
    let crackAt: Double
    /// Seconds into her voice when the next rival starts to show in his gate through the mist.
    let revealAt: Double
    /// Seconds into her voice when his name is carved in gold over the gate.
    let nameAt: Double
    let weather: Weather
    /// The sky from its top down to the horizon, and the light behind the gate.
    let skyTop: UInt32
    let skyLow: UInt32
    let gateLight: UInt32
    /// How long her recording runs.
    let voiceLength: Double
    /// Times into her voice of the storm's lightning, the torches lighting or going out, the
    /// finale's six coins: whatever this road counts out.
    let beats: [Double]

    /// Her voice starts this long after the scene opens, once the road is there.
    static let voiceDelay: Double = 1.2
    /// The scene holds this long after her last word, on the next rival's name.
    static let tail: Double = 3.4

    /// The rival waiting at the end of this road: nil after the Ashen King, when the road ends at
    /// his empty throne.
    var next: MatchController.Level? { MatchController.Level(rawValue: beaten.rawValue + 1) }

    /// 0 for the Apprentice's road up to 5 for the King's own: how loud and how dark it is.
    var step: Int { beaten.place }

    /// The whole scene, from the first picture to the last.
    var length: Double { Self.voiceDelay + voiceLength + Self.tail }

    var voiceName: String { "victory-\(beaten.rival.slug)" }
    var voiceURL: URL? { Bundle.main.url(forResource: voiceName, withExtension: "mp3") }

    /// The line showing `voice` seconds into her voice, if any.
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

    // MARK: The six roads. Times come from her recording, word by word.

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
        crackAt: 11.9, revealAt: 20.4, nameAt: 25.9, weather: .embers,
        skyTop: 0x07080A, skyLow: 0x2A1A0E, gateLight: 0xE0A35A, voiceLength: 28.29,
        beats: [])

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
        crackAt: 8.1, revealAt: 15.6, nameAt: 26.1, weather: .leaves,
        skyTop: 0x05080A, skyLow: 0x18221C, gateLight: 0x9FB7C4, voiceLength: 31.16,
        beats: [])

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
        crackAt: 10.8, revealAt: 18.6, nameAt: 26.9, weather: .storm,
        skyTop: 0x06060B, skyLow: 0x1C1A2A, gateLight: 0xB9C6FF, voiceLength: 29.0,
        // Lightning: as the sky turns black, as the ground shakes, as he laughs, and on his name.
        beats: [15.6, 17.2, 19.4, 24.4, 26.9])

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
        crackAt: 7.3, revealAt: 15.9, nameAt: 26.5, weather: .torchesLight,
        skyTop: 0x07060A, skyLow: 0x2A1C10, gateLight: 0xF2B45C, voiceLength: 30.43,
        // The last roll of thunder, then each pair of torches lighting up the road, nearest last.
        beats: [2.2, 12.9, 13.5, 14.1, 14.7, 15.3, 15.9])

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
        crackAt: 8.6, revealAt: 26.0, nameAt: 34.1, weather: .torchesDie,
        skyTop: 0x060404, skyLow: 0x2A0F0A, gateLight: 0xC8402A, voiceLength: 35.0,
        // Each pair of torches going out: the farthest on "going out", one on "One", one on
        // "By one", then the rest, nearest last, into the dark.
        beats: [11.9, 12.96, 14.3, 15.0, 15.6, 16.2])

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
        // No next rival: "reveal" opens the last gate on gold light, "name" carves the title.
        crackAt: 2.0, revealAt: 16.5, nameAt: 22.06, weather: .dawn,
        skyTop: 0x0A0806, skyLow: 0x3A2A14, gateLight: 0xFFD98A, voiceLength: 24.6,
        // Each of the six coins lights as she names its rival.
        beats: [4.96, 6.4, 7.52, 8.72, 10.0, 11.52])
}

/// Which victory scenes have played: each plays once, the first time its rival falls, and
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

    /// The scene a finished game earns: the rival's, when this game is the player's first win
    /// over him (the same test as the Trophy Hall's coin) and his scene has not played yet.
    static func earned(by game: SavedGame?, among games: [SavedGame], remembered: Set<String>,
                       defaults: UserDefaults = .standard) -> MatchController.Level? {
        guard let game, let coin = RivalCoinWon(by: game, among: games, remembered: remembered),
              !seen(coin.level, defaults: defaults) else { return nil }
        return coin.level
    }
}
