import Foundation

/// A little film as whoever runs it needs it. `PuppetFilm` reads the real ones; a test can stand in for it.
protocol PuppetFilming: AnyObject {
    /// The painting is at this picture, or will be soon.
    func want(_ picture: Int)
    /// Whether there is something to show for this picture.
    func has(_ picture: Int) -> Bool
    /// Why nothing can be read of it. Nil while nothing went wrong.
    var failure: String? { get }
    /// He is seen no more.
    func close()
}

/// Runs the films in which the two show what they feel (`PuppetFelt`). The scene says when each of them
/// begins, and reading one takes a moment. So a film is opened as soon as the scene has it, a good second
/// before he is seen in it, and is read a little ahead of what is shown.
///
/// - One that is not there in time begins later: he sits at the table until then. Nobody ever vanishes.
/// - One that can't be read at all is done without: his puppet shows what he feels, as well as it can.
/// - Where he is to be in it at once, because the scene opens on a game that is over, or because nobody
///   moves (Reduce Motion), the painting comes a moment later. If that is not enough he sits at the table too.
/// - One that nobody sees any more is put away.
struct PuppetProjector {
    /// So long he waits for his film before he shows what he feels without it, in the phone's seconds. His puppet can
    /// show but little of it, and nothing else happens once a game is over: better late than hardly at all.
    static let patience = 30.0
    /// So long the painting itself waits.
    static let holdUp = 2.5
    /// A film stays ready for so long after it was last asked for: the chip may still be at the last pictures with it.
    static let lingers = 0.5

    /// What has become of what one of the two feels.
    enum Fate: Equatable {
        /// His moment has not come yet.
        case due
        /// It has, and his film is not there: he sits at the table.
        case late
        /// He is seen in his film, so many of the phone's seconds later than he should have been.
        case shows(late: Double)
        /// He does without it, and why.
        case without(String)
    }

    /// Nil for one who feels nothing special: the game goes on, or nobody has won it.
    private(set) var fates: [PuppetSide: Fate] = [:]
    /// By the name the scene calls them.
    private let films: [String: any PuppetFilming]
    /// When each film that is open was last asked for, on the phone's clock.
    private var asked: [String: Double] = [:]
    /// Since when somebody waits for his film.
    private var late: [PuppetSide: Double] = [:]
    /// When the painting last came by.
    private var cameBy: Double?

    init(_ films: [String: any PuppetFilming]) {
        self.films = films
    }

    /// The painting comes to the scene's time `t`: asked before the scene says what there is to paint.
    /// - Parameters:
    ///   - host: the phone's clock now.
    ///   - opens: nothing is up yet.
    ///   - isCalm: nobody moves (Reduce Motion).
    /// - Returns: whether it can be painted. If not, what is up stays for now.
    mutating func isReady(_ scene: PuppetScene, at t: Double, host: Double, opens: Bool, isCalm: Bool) -> Bool {
        var ready = true
        // Nobody waits while the game is out of sight.
        if let cameBy, host - cameBy > Self.lingers { late = late.mapValues { $0 + host - cameBy } }
        cameBy = host
        for side in PuppetSide.allCases {
            guard let felt = scene.feels[side], t < (felt.until ?? .infinity) + PuppetFelt.goes else {
                late[side] = nil
                // (one who does without his film does so for as long as the game is over)
                if scene.over == nil { fates[side] = nil }
                continue
            }
            let name = felt.film.film, strip = PuppetArt.Film(fps: felt.film.fps, pictures: felt.film.pictures)
            // Where nobody moves he is simply there, as the last picture shows him.
            let picture = isCalm ? strip.pictures - 1 : strip.picture(after: t - felt.from)
            // (one that breaks off in the middle stands still there)
            guard let film = films[name], film.failure == nil || film.has(picture) else {
                doWithout(side, in: scene, from: t, films[name]?.failure ?? "there is no such film")
                continue
            }
            film.want(picture)
            asked[name] = host
            guard t >= felt.from, felt.until == nil else {
                late[side] = nil
                if felt.until == nil { fates[side] = .due }
                continue
            }
            let since = late[side] ?? host, waited = host - since
            if film.has(picture) {
                if isCalm { scene.feelLongSince(side, at: t) }
                if case .shows? = fates[side], late[side] == nil { continue }
                late[side] = nil
                fates[side] = .shows(late: waited)
            } else if waited >= Self.patience {
                doWithout(side, in: scene, from: t, "it was not there after \(Int(waited)) s")
            } else {
                late[side] = since
                fates[side] = .late
                if opens || isCalm, waited < Self.holdUp { ready = false } else { scene.feelLater(side, than: t) }
            }
        }
        for (name, last) in asked where host - last > Self.lingers {
            films[name]?.close()
            asked[name] = nil
        }
        return ready
    }

    /// There is no film for him: his puppet does what it can.
    private mutating func doWithout(_ side: PuppetSide, in scene: PuppetScene, from t: Double, _ why: String) {
        scene.feelNothing(side, from: t)
        late[side] = nil
        fates[side] = .without(why)
    }
}
